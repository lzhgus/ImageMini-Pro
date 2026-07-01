import Foundation

/// Gifsicle-based GIF optimizer supporting lossy and lossless modes.
class GifsicleWorker: BaseCommandWorker {
    private let lossyLevel: Int
    private let lossless: Bool

    /// - Parameters:
    ///   - lossyLevel: 0 = lossless only, 1-200 = lossy compression level
    ///   - job: The optimization job
    init(lossyLevel: Int = 0, job: OptimizationJob?) {
        self.lossyLevel = lossyLevel
        self.lossless = lossyLevel == 0
        super.init(name: "gifsicle", job: job)
    }

    override var makesNonOptimizingModifications: Bool {
        return !lossless
    }

    override func canOptimize(_ fileType: IOFileType) -> Bool {
        return fileType == .gif
    }

    override func optimizeFile(_ inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        guard let executablePath = executablePath(for: "gifsicle") else {
            print("gifsicle not found, skipping GIF optimization")
            return false
        }

        var arguments: [String] = [
            "-O3",
            "--output", tempPath.path,
            inputFile.path.path
        ]

        if !lossless && lossyLevel > 0 {
            arguments.insert("--lossy=\(lossyLevel)", at: 0)
        }

        let result = try await executeProcess(
            executable: executablePath,
            arguments: arguments
        )

        guard result.isSuccess else {
            throw OptimizationError.toolExecutionError(name, "Exit code: \(result.exitCode)")
        }

        return true
    }
}
