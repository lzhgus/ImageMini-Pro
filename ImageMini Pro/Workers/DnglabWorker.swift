import Foundation

/// DNG optimizer using the bundled dnglab CLI tool.
/// Uses lossless LJPEG-92 compression (~2:1 ratio).
class DnglabWorker: BaseCommandWorker {
    private let stripMetadata: Bool

    init(stripMetadata: Bool, job: OptimizationJob?) {
        self.stripMetadata = stripMetadata
        super.init(name: "dnglab", job: job)
    }

    override func canOptimize(_ fileType: IOFileType) -> Bool {
        return fileType == .dng
    }

    override func run() async throws {
        guard let job = job else {
            throw OptimizationError.fileAccessError("No job available")
        }

        guard let wipInput = await job.getCurrentWorkingFile() else {
            throw OptimizationError.fileAccessError("No input file available")
        }

        NSLog("[DnglabWorker] run() started, input=%@ fileType=%d size=%lld", wipInput.path.path, wipInput.fileType.rawValue, wipInput.byteSize)

        // Use .dng extension so dnglab writes correct output and IOFile can detect it
        let tempPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("ImageMini.dnglab.\(UUID().uuidString).dng")

        do {
            let optimized = try await optimizeFile(wipInput, to: tempPath)
            NSLog("[DnglabWorker] optimizeFile returned %@", optimized ? "true" : "false")

            if optimized, FileManager.default.fileExists(atPath: tempPath.path) {
                if let file = IOFile(path: tempPath) {
                    NSLog("[DnglabWorker] IOFile created, size=%lld (original=%lld)", file.byteSize, wipInput.byteSize)
                    await job.setFileOptimized(file, toolName: name)
                } else {
                    NSLog("[DnglabWorker] IOFile(path:) returned nil for %@", tempPath.path)
                    try? FileManager.default.removeItem(at: tempPath)
                }
            } else {
                NSLog("[DnglabWorker] not optimized or file missing, optimized=%@, exists=%@", optimized ? "true" : "false", FileManager.default.fileExists(atPath: tempPath.path) ? "true" : "false")
                try? FileManager.default.removeItem(at: tempPath)
            }
        } catch {
            NSLog("[DnglabWorker] error: %@", error.localizedDescription)
            try? FileManager.default.removeItem(at: tempPath)
            throw error
        }
    }

    override func optimizeFile(_ inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        guard let executablePath = executablePath(for: "dnglab") else {
            NSLog("[DnglabWorker] dnglab not found")
            return false
        }

        NSLog("[DnglabWorker] executable=%@", executablePath)

        var arguments = [
            "convert",
            "--compression", "lossless",
            "--embed-raw", "false"
        ]

        if stripMetadata {
            arguments.append(contentsOf: ["--dng-preview", "false", "--dng-thumbnail", "false"])
        }

        // Force overwrite and specify input/output
        arguments.append(contentsOf: ["-f", inputFile.path.path, tempPath.path])

        NSLog("[DnglabWorker] args: %@", arguments.joined(separator: " "))

        let result = try await executeProcess(
            executable: executablePath,
            arguments: arguments
        )

        NSLog("[DnglabWorker] exit=%d stdout=[%@] stderr=[%@]", result.exitCode, result.output, result.error)

        if result.isSuccess {
            if let attrs = try? FileManager.default.attributesOfItem(atPath: tempPath.path),
               let size = attrs[.size] as? Int64 {
                NSLog("[DnglabWorker] output size=%lld (input was %lld)", size, inputFile.byteSize)
            }
        }

        return result.isSuccess
    }
}
