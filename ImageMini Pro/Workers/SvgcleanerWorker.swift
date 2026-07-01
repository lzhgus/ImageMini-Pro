import Foundation

/// Svgcleaner-based SVG optimizer (Rust-based, no Node.js dependency).
class SvgcleanerWorker: BaseCommandWorker {
    init(job: OptimizationJob?) {
        super.init(name: "svgcleaner", job: job)
    }

    override func canOptimize(_ fileType: IOFileType) -> Bool {
        return fileType == .svg
    }

    override func optimizeFile(_ inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        guard let executablePath = executablePath(for: "svgcleaner") else {
            print("svgcleaner not found, skipping SVG optimization")
            return false
        }

        let arguments = [
            inputFile.path.path,
            tempPath.path,
            "--multipass"
        ]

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
