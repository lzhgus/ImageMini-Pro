import Foundation

/// Schedules optimization workers for a job using ImageOptim's two-phase approach:
/// Phase 1 (runFirst): Lossy/modifying workers run serially — each reads the previous result
/// Phase 2 (runLater): Lossless workers run in parallel, competing — smallest result wins
actor WorkerScheduler {

    struct WorkerResult {
        let toolName: String
        let fileURL: URL
        let fileSize: Int64
    }

    /// Execute all workers for a job using the two-phase strategy.
    /// Returns the best result URL and tool name, or nil if no improvement.
    func execute(
        workers: [OptimizationWorker],
        job: OptimizationJob,
        originalFile: IOFile
    ) async -> WorkerResult? {
        let runFirstWorkers = workers.filter { $0.makesNonOptimizingModifications }
        let runLaterWorkers = workers.filter { !$0.makesNonOptimizingModifications }

        let totalWorkerCount = workers.count
        var completedWorkerCount = 0

        // Phase 1: Run lossy/modifying workers serially
        var bestResult: WorkerResult?
        var currentBestSize = originalFile.byteSize
        var phaseOneToolNames: [String] = []

        for worker in runFirstWorkers {
            guard !Task.isCancelled else { return bestResult }

            // Report progress at start of this worker
            let progress = Double(completedWorkerCount) / Double(totalWorkerCount)
            await job.updateProgress(progress, tool: worker.name)

            do {
                try await worker.run()

                if let workingFile = await job.getCurrentWorkingFile() {
                    let newSize = workingFile.byteSize
                    if newSize < currentBestSize {
                        currentBestSize = newSize
                        bestResult = WorkerResult(
                            toolName: worker.name,
                            fileURL: workingFile.path,
                            fileSize: newSize
                        )
                        phaseOneToolNames.append(worker.name)
                    }
                }
            } catch {
                print("Phase 1 worker \(worker.name) failed: \(error.localizedDescription)")
            }

            // Increment after worker completes (regardless of result)
            completedWorkerCount += 1
            let updatedProgress = Double(completedWorkerCount) / Double(totalWorkerCount)
            await job.updateProgress(updatedProgress, tool: worker.name)
        }

        // Phase 2: Run lossless workers in parallel, competing for smallest result
        guard !runLaterWorkers.isEmpty else { return bestResult }

        let baselineFile = await job.getCurrentWorkingFile() ?? originalFile
        let baselineSize = baselineFile.byteSize
        let phase1CompletedCount = completedWorkerCount

        let competingResults = await withTaskGroup(of: WorkerResult?.self) { group in
            for worker in runLaterWorkers {
                group.addTask {
                    guard !Task.isCancelled else { return nil }

                    do {
                        let tempDir = FileManager.default.temporaryDirectory
                        // Preserve original file extension so IOFile can detect formats
                        // that rely on extension-based detection (e.g., DNG shares TIFF magic bytes)
                        let originalExt = baselineFile.path.pathExtension
                        let tempExt = originalExt.isEmpty ? "temp" : originalExt
                        let competingTempPath = tempDir.appendingPathComponent(
                            "ImageMini.compete.\(worker.name).\(UUID().uuidString).\(tempExt)"
                        )
                        try FileManager.default.copyItem(at: baselineFile.path, to: competingTempPath)

                        guard let competingInput = IOFile(path: competingTempPath) else {
                            try? FileManager.default.removeItem(at: competingTempPath)
                            return nil
                        }

                        let outputPath = tempDir.appendingPathComponent(
                            "ImageMini.output.\(worker.name).\(UUID().uuidString).\(tempExt)"
                        )

                        if let cmdWorker = worker as? BaseCommandWorker {
                            let optimized = try await cmdWorker.optimizeFile(competingInput, to: outputPath)
                            try? FileManager.default.removeItem(at: competingTempPath)

                            if optimized, FileManager.default.fileExists(atPath: outputPath.path) {
                                let attrs = try FileManager.default.attributesOfItem(atPath: outputPath.path)
                                let size = (attrs[.size] as? Int64) ?? 0
                                if size > 0 && size < baselineSize {
                                    return WorkerResult(
                                        toolName: worker.name,
                                        fileURL: outputPath,
                                        fileSize: size
                                    )
                                }
                            }
                            try? FileManager.default.removeItem(at: outputPath)
                        } else {
                            try await worker.run()
                            try? FileManager.default.removeItem(at: competingTempPath)

                            if let workingFile = await job.getCurrentWorkingFile() {
                                let size = workingFile.byteSize
                                if size < baselineSize {
                                    return WorkerResult(
                                        toolName: worker.name,
                                        fileURL: workingFile.path,
                                        fileSize: size
                                    )
                                }
                            }
                        }

                        return nil
                    } catch {
                        print("Phase 2 worker \(worker.name) failed: \(error.localizedDescription)")
                        return nil
                    }
                }
            }

            // Collect results and update progress as each parallel worker completes
            var results: [WorkerResult] = []
            var phase2Completed = 0
            for await result in group {
                phase2Completed += 1
                let totalCompleted = phase1CompletedCount + phase2Completed
                let progress = Double(totalCompleted) / Double(totalWorkerCount)
                await job.updateProgress(progress, tool: "Comparing results")

                if let result = result {
                    results.append(result)
                }
            }
            return results
        }

        // Find the smallest competing result
        if let smallestCompeting = competingResults.min(by: { $0.fileSize < $1.fileSize }) {
            if smallestCompeting.fileSize < currentBestSize {
                for result in competingResults where result.fileURL != smallestCompeting.fileURL {
                    try? FileManager.default.removeItem(at: result.fileURL)
                }

                let allTools = phaseOneToolNames + [smallestCompeting.toolName]
                let combinedToolName = allTools.joined(separator: "+")

                await job.setFileOptimized(
                    IOFile(path: smallestCompeting.fileURL)!,
                    toolName: combinedToolName
                )

                return WorkerResult(
                    toolName: combinedToolName,
                    fileURL: smallestCompeting.fileURL,
                    fileSize: smallestCompeting.fileSize
                )
            } else {
                for result in competingResults {
                    try? FileManager.default.removeItem(at: result.fileURL)
                }
            }
        }

        return bestResult
    }
}
