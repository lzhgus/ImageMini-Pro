import Foundation
import SwiftUI

@MainActor
class JobQueue: ObservableObject {
    @Published private(set) var jobs: [OptimizationJob] = []
    @Published private(set) var isProcessing: Bool = false
    @Published private(set) var totalBytesSaved: Int64 = 0
    @Published private(set) var totalFilesProcessed: Int = 0
    @Published private(set) var totalFilesOptimized: Int = 0

    let configuration: Configuration
    private let maxConcurrentJobs: Int
    private var processingTask: Task<Void, Never>?
    private let scheduler = WorkerScheduler()
    private var batchStartTime: Date?

    // Statistics
    var completedJobs: [OptimizationJob] {
        jobs.filter { $0.status == .completed }
    }

    var failedJobs: [OptimizationJob] {
        jobs.filter { $0.status == .failed }
    }

    var processingJobs: [OptimizationJob] {
        jobs.filter { $0.status == .processing }
    }

    var pendingJobs: [OptimizationJob] {
        jobs.filter { $0.status == .pending }
    }

    var averageCompressionRatio: Double {
        let optimizedJobs = completedJobs.filter { $0.compressionRatio > 0 }
        guard !optimizedJobs.isEmpty else { return 0.0 }
        return optimizedJobs.map { $0.compressionRatio }.reduce(0, +) / Double(optimizedJobs.count)
    }

    init(configuration: Configuration, maxConcurrentJobs: Int? = nil) {
        self.configuration = configuration
        // Adaptive concurrency: use processor count instead of hardcoded 4
        self.maxConcurrentJobs = maxConcurrentJobs ?? ProcessInfo.processInfo.processorCount
    }

    // MARK: - Public Interface

    func addJob(for fileURL: URL) async {
        let newJob: OptimizationJob

        do {
            let data = try Data(contentsOf: fileURL)
            guard IOFileType.detect(from: data, extension: fileURL.pathExtension) != nil else {
                throw OptimizationError.unsupportedFileType("Unsupported file type")
            }

            newJob = try OptimizationJob(fileURL: fileURL)
        } catch {
            newJob = try! OptimizationJob(fileURL: fileURL)
            newJob.setFailed(error: error as? OptimizationError ?? OptimizationError.fileAccessError(error.localizedDescription))
        }

        jobs.append(newJob)

        if !isProcessing {
            await startProcessing()
        }
    }

    func addJobs(for fileURLs: [URL]) async {
        for fileURL in fileURLs {
            await addJob(for: fileURL)
        }
    }

    func removeJob(_ job: OptimizationJob) {
        if let index = jobs.firstIndex(where: { $0.id == job.id }) {
            jobs.remove(at: index)
        }
    }

    func removeAllJobs() {
        processingTask?.cancel()
        jobs.removeAll()
        resetStatistics()
    }

    func removeCompletedJobs() {
        jobs.removeAll { $0.status == .completed || $0.status == .failed }
    }

    func pauseProcessing() {
        processingTask?.cancel()
        isProcessing = false
    }

    func resumeProcessing() async {
        if !pendingJobs.isEmpty && !isProcessing {
            await startProcessing()
        }
    }

    // MARK: - Processing Logic

    private func startProcessing() async {
        guard !isProcessing else { return }

        isProcessing = true
        batchStartTime = Date()

        processingTask = Task {
            await withTaskGroup(of: Void.self) { group in
                var activeJobs = 0
                var jobIndex = 0

                while jobIndex < jobs.count && !Task.isCancelled {
                    while activeJobs < maxConcurrentJobs && jobIndex < jobs.count {
                        let job = jobs[jobIndex]
                        if job.status == .pending {
                            group.addTask {
                                await self.processJob(job)
                            }
                            activeJobs += 1
                        }
                        jobIndex += 1
                    }

                    if activeJobs > 0 {
                        await group.next()
                        activeJobs -= 1
                    }

                    if jobIndex >= jobs.count {
                        jobIndex = 0
                        let hasPendingJobs = jobs.contains { $0.status == .pending }
                        if !hasPendingJobs {
                            break
                        }
                    }
                }
            }

            await MainActor.run {
                self.isProcessing = false
                self.updateStatistics()
                self.recordSessionIfNeeded()
            }
        }
    }

    /// Record session to persistent statistics when a batch finishes.
    private func recordSessionIfNeeded() {
        let completed = completedJobs
        let failed = failedJobs
        let totalCount = completed.count + failed.count
        guard totalCount > 0 else { return }

        let runtime = batchStartTime.map { Date().timeIntervalSince($0) } ?? 0
        let totalOriginal = completed.reduce(Int64(0)) { $0 + $1.originalSize }
        let totalSaved = completed.reduce(Int64(0)) { $0 + $1.savedBytes }
        let optimizedCount = completed.filter { $0.compressionRatio > 0 }.count
        let skippedCount = completed.filter { $0.isSkippedByCache }.count

        StatisticsTracker.shared.recordSession(
            imageCount: totalCount,
            optimizedCount: optimizedCount,
            failedCount: failed.count,
            skippedCount: skippedCount,
            totalOriginalBytes: totalOriginal,
            totalSavedBytes: totalSaved,
            runtimeSeconds: runtime
        )

        batchStartTime = nil
    }

    private func processJob(_ job: OptimizationJob) async {
        guard !Task.isCancelled else {
            job.setCancelled()
            return
        }

        guard let inputFile = IOFile(path: job.fileURL) else {
            job.setFailed(error: OptimizationError.fileAccessError("Could not read file"))
            return
        }

        // Check results cache — only skip re-optimization in optimizeOriginals mode
        // where the file is already replaced in-place. In exportToFolder mode, we must
        // always run optimization to produce the exported file.
        let prefs = UserPreferences.shared
        if configuration.operationMode == .optimizeOriginals,
           let cached = await ResultsCache.shared.lookup(fileURL: job.fileURL, settingsHash: prefs.settingsHash) {
            job.isSkippedByCache = true
            job.setCompleted(
                optimizedSize: cached.optimizedSize,
                bestTool: cached.bestTool + " (cached)",
                tempFileURL: nil
            )
            return
        }

        // Set initial input
        await job.setNewFileInitial(inputFile)

        // Create workers for this file type
        let level = prefs.optimizationLevel
        let workers = WorkerFactory.createWorkers(for: inputFile.fileType, level: level, job: job)

        guard !workers.isEmpty else {
            job.setFailed(error: OptimizationError.unsupportedFileType("No optimization tools available for this format"))
            return
        }

        await job.updateStatus(.processing)

        // Use WorkerScheduler for two-phase execution
        let result = await scheduler.execute(
            workers: workers,
            job: job,
            originalFile: inputFile
        )

        // Save result and update status
        await saveResultAndUpdateStatus(job, schedulerResult: result)

        // Cache the result
        if job.status == .completed, let optimizedSize = job.optimizedSize {
            await ResultsCache.shared.store(
                fileURL: job.fileURL,
                settingsHash: prefs.settingsHash,
                originalSize: job.originalSize,
                optimizedSize: optimizedSize,
                bestTool: job.bestTool ?? "Unknown"
            )
        }
    }

    private func saveResultAndUpdateStatus(_ job: OptimizationJob, schedulerResult: WorkerScheduler.WorkerResult?) async {
        // If scheduler returned a result, use it directly
        if let result = schedulerResult, result.fileSize < job.originalSize {
            do {
                let optimizedFile = IOFile(path: result.fileURL) ?? IOFile(path: job.fileURL)!
                try await applyOptimizationResult(job: job, optimizedFile: optimizedFile)

                job.setCompleted(
                    optimizedSize: result.fileSize,
                    bestTool: result.toolName,
                    tempFileURL: result.fileURL
                )

                let savedBytes = job.originalSize - result.fileSize
                let ratio = (Double(savedBytes) / Double(job.originalSize)) * 100
                print("Optimized \(job.fileName) with \(result.toolName): saved \(savedBytes) bytes (\(String(format: "%.1f", ratio))%)")
            } catch {
                job.setFailed(error: OptimizationError.fileAccessError("Could not save optimized file"))
            }
        } else {
            // Fall back to checking the working file (for sequential worker chain)
            guard let currentWorkingFile = await job.getCurrentWorkingFile() else {
                job.setFailed(error: OptimizationError.fileAccessError("No optimized file available"))
                job.resetWorkingFile()
                return
            }

            let optimizedSize = currentWorkingFile.byteSize
            let isOptimized = optimizedSize < job.originalSize

            if isOptimized {
                do {
                    try await applyOptimizationResult(job: job, optimizedFile: currentWorkingFile)

                    let bestTool = job.bestTool ?? "ImageMini"
                    job.setCompleted(
                        optimizedSize: optimizedSize,
                        bestTool: bestTool,
                        tempFileURL: currentWorkingFile.path
                    )
                } catch {
                    job.setFailed(error: OptimizationError.fileAccessError("Could not save optimized file"))
                }
            } else {
                // In exportToFolder mode, still copy the original file to export directory
                if configuration.operationMode == .exportToFolder {
                    do {
                        try exportOriginalFile(job: job)
                    } catch {
                        print("Warning: Could not export unoptimized file \(job.fileName): \(error)")
                    }
                }
                job.setCompleted(
                    optimizedSize: job.originalSize,
                    bestTool: "No optimization",
                    tempFileURL: nil
                )
            }
        }

        job.resetWorkingFile()
    }

    private func applyOptimizationResult(job: OptimizationJob, optimizedFile: IOFile) async throws {
        switch configuration.operationMode {
        case .optimizeOriginals:
            try replaceOriginalFile(originalURL: job.fileURL, optimizedURL: optimizedFile.path, job: job)

        case .exportToFolder:
            let exportDirectory: URL

            // Use Configuration export path, fallback to UserPreferences
            let pathToUse: String
            if !configuration.exportPath.isEmpty {
                pathToUse = configuration.exportPath
            } else if !UserPreferences.shared.exportPath.isEmpty {
                pathToUse = UserPreferences.shared.exportPath
            } else {
                // No export path set — this shouldn't happen (MainView prompts first)
                throw OptimizationError.fileAccessError("No export folder selected. Please choose an export folder in settings.")
            }
            exportDirectory = URL(fileURLWithPath: pathToUse)

            try FileManager.default.createDirectory(at: exportDirectory, withIntermediateDirectories: true)

            let exportURL = exportDirectory.appendingPathComponent(job.fileName)
            let finalExportURL = try createUniqueFileURL(baseURL: exportURL)
            try FileManager.default.copyItem(at: optimizedFile.path, to: finalExportURL)
        }
    }

    /// Copy the original (unoptimized) file to the export directory.
    private func exportOriginalFile(job: OptimizationJob) throws {
        let pathToUse: String
        if !configuration.exportPath.isEmpty {
            pathToUse = configuration.exportPath
        } else if !UserPreferences.shared.exportPath.isEmpty {
            pathToUse = UserPreferences.shared.exportPath
        } else {
            throw OptimizationError.fileAccessError("No export folder selected.")
        }
        let exportDirectory = URL(fileURLWithPath: pathToUse)
        try FileManager.default.createDirectory(at: exportDirectory, withIntermediateDirectories: true)
        let exportURL = exportDirectory.appendingPathComponent(job.fileName)
        let finalExportURL = try createUniqueFileURL(baseURL: exportURL)
        try FileManager.default.copyItem(at: job.fileURL, to: finalExportURL)
    }

    private func createUniqueFileURL(baseURL: URL) throws -> URL {
        var finalURL = baseURL
        var counter = 1

        while FileManager.default.fileExists(atPath: finalURL.path) {
            let fileName = baseURL.deletingPathExtension().lastPathComponent
            let fileExtension = baseURL.pathExtension
            let directory = baseURL.deletingLastPathComponent()

            let uniqueName = "\(fileName) (\(counter))"
            finalURL = directory
                .appendingPathComponent(uniqueName)
                .appendingPathExtension(fileExtension)

            counter += 1
        }

        return finalURL
    }

    /// Replace original file with optimized version. Moves original to Trash for revert support.
    private func replaceOriginalFile(originalURL: URL, optimizedURL: URL, job: OptimizationJob? = nil) throws {
        let fileManager = FileManager.default

        // Move original to Trash for revert support
        var trashURL: NSURL?
        try fileManager.trashItem(at: originalURL, resultingItemURL: &trashURL)

        do {
            try fileManager.copyItem(at: optimizedURL, to: originalURL)

            // Store trash URL for revert
            if let trashURL = trashURL as URL? {
                job?.revertURL = trashURL
            }
        } catch {
            // Attempt to restore from trash on failure
            if let trashURL = trashURL as URL? {
                try? fileManager.moveItem(at: trashURL, to: originalURL)
            }
            throw error
        }
    }

    /// Revert an optimized file back to its original from Trash.
    func revertJob(_ job: OptimizationJob) throws {
        guard let revertURL = job.revertURL else {
            throw OptimizationError.fileAccessError("No original file available for revert")
        }

        let fileManager = FileManager.default

        // Remove the optimized version
        if fileManager.fileExists(atPath: job.fileURL.path) {
            try fileManager.removeItem(at: job.fileURL)
        }

        // Move original back from Trash
        try fileManager.moveItem(at: revertURL, to: job.fileURL)
        job.revertURL = nil
        job.optimizedSize = nil
        job.bestTool = nil
        job.status = .pending
    }

    // MARK: - Statistics

    func updateStatistics() {
        let prevProcessed = totalFilesProcessed
        totalFilesProcessed = completedJobs.count + failedJobs.count
        totalFilesOptimized = completedJobs.filter { $0.compressionRatio > 0 }.count
        totalBytesSaved = completedJobs.reduce(0) { $0 + $1.savedBytes }

        // Record new completions to persistent statistics
        let newCount = max(0, totalFilesProcessed - prevProcessed)
        let newlyProcessed = completedJobs.suffix(newCount)
        for job in newlyProcessed {
            StatisticsTracker.shared.recordCompletion(
                savedBytes: job.savedBytes,
                wasOptimized: job.compressionRatio > 0
            )
        }

        // Update dock badge
        let processing = processingJobs.count
        if processing > 0 {
            DockBadgeManager.update(processingCount: processing)
        } else if totalBytesSaved > 0 {
            let savedText = ByteCountFormatter.string(fromByteCount: totalBytesSaved, countStyle: .file)
            DockBadgeManager.showCompletion(savedText: savedText)
        } else {
            DockBadgeManager.clear()
        }
    }

    private func resetStatistics() {
        totalBytesSaved = 0
        totalFilesProcessed = 0
        totalFilesOptimized = 0
    }

    // MARK: - Job Management

    func retryFailedJobs() async {
        let failedJobs = jobs.filter { $0.status == .failed }
        for job in failedJobs {
            job.status = .pending
            job.error = nil
            job.progress = 0.0
        }

        if !isProcessing {
            await startProcessing()
        }
    }

    func retryJob(_ job: OptimizationJob) async {
        job.status = .pending
        job.error = nil
        job.progress = 0.0
        job.optimizedSize = nil
        job.bestTool = nil
        job.workerResults = [:]

        if !isProcessing {
            await startProcessing()
        }
    }

    func getJobsGroupedByStatus() -> [JobStatus: [OptimizationJob]] {
        return Dictionary(grouping: jobs) { $0.status }
    }

    // MARK: - Export Results

    func exportResultsToCSV() -> String {
        var csv = "File Name,Original Size,Optimized Size,Savings,Compression Ratio,Status,Tool Used\n"

        for job in jobs {
            let originalSize = ByteCountFormatter.string(fromByteCount: job.originalSize, countStyle: .file)
            let optimizedSize = job.optimizedSize != nil ? ByteCountFormatter.string(fromByteCount: job.optimizedSize!, countStyle: .file) : "N/A"
            let savings = ByteCountFormatter.string(fromByteCount: job.savedBytes, countStyle: .file)
            let compressionRatio = String(format: "%.1f%%", job.compressionRatio * 100)
            let status = job.status.rawValue
            let tool = job.bestTool ?? "N/A"

            csv += "\"\(job.fileName)\",\(originalSize),\(optimizedSize),\(savings),\(compressionRatio),\(status),\(tool)\n"
        }

        return csv
    }
}

// MARK: - OptimizationJob Extensions

extension OptimizationJob {
    func setNewFileInitial(_ file: IOFile) async {
        await MainActor.run { [weak self] in
            guard self != nil else { return }
            // Initial file state setup
        }
    }

    func updateStatus(_ newStatus: JobStatus) async {
        await MainActor.run { [weak self] in
            guard let self = self else { return }
            self.status = newStatus
        }
    }
}
