import Foundation
import SwiftUI

@MainActor
class OptimizationJob: ObservableObject, Identifiable {
    let id = UUID()
    let fileURL: URL
    let fileName: String
    let originalSize: Int64

    @Published var status: JobStatus = .pending
    @Published var progress: Double = 0.0
    @Published var optimizedSize: Int64?
    @Published var currentTool: String?
    @Published var bestTool: String?
    @Published var error: OptimizationError?
    @Published var tempFileURL: URL?

    /// Tracks each worker's result size for "best tool" display
    var workerResults: [String: Int64] = [:]

    /// URL of the original file in Trash for revert support (Stage 5)
    var revertURL: URL?

    /// Whether this job was skipped due to a cache hit (Stage 5)
    var isSkippedByCache: Bool = false

    // Computed properties for UI
    var compressionRatio: Double {
        guard let optimizedSize = optimizedSize, originalSize > 0 else { return 0.0 }
        return max(0.0, 1.0 - (Double(optimizedSize) / Double(originalSize)))
    }

    var savedBytes: Int64 {
        guard let optimizedSize = optimizedSize else { return 0 }
        return max(0, originalSize - optimizedSize)
    }

    var compressionText: String {
        guard let optimizedSize = optimizedSize, optimizedSize > 0 else {
            return "Processing..."
        }

        let ratio = compressionRatio * 100
        let savedBytesValue = savedBytes

        guard savedBytesValue >= 0 else {
            return "Processing..."
        }

        let formattedBytes = ByteCountFormatter.string(fromByteCount: savedBytesValue, countStyle: .file)
        return String(format: "%.1f%% (-%@)", ratio, formattedBytes)
    }

    /// Human-readable original size
    var originalSizeText: String {
        ByteCountFormatter.string(fromByteCount: originalSize, countStyle: .file)
    }

    /// Human-readable optimized size
    var optimizedSizeText: String {
        guard let optimizedSize = optimizedSize else { return "--" }
        return ByteCountFormatter.string(fromByteCount: optimizedSize, countStyle: .file)
    }

    /// Savings percentage text for table display
    var savingsText: String {
        guard optimizedSize != nil else { return "--" }
        let ratio = compressionRatio * 100
        if ratio <= 0 { return "0%" }
        return String(format: "%.1f%%", ratio)
    }

    var canRevert: Bool {
        revertURL != nil
    }

    var statusIcon: String {
        switch status {
        case .pending:
            return "clock"
        case .processing:
            return "gear"
        case .completed:
            if isSkippedByCache {
                return "arrow.triangle.2.circlepath"
            }
            return compressionRatio > 0 ? "checkmark.circle.fill" : "minus.circle"
        case .failed:
            return "xmark.circle.fill"
        case .cancelled:
            return "stop.circle"
        }
    }

    var statusColor: Color {
        switch status {
        case .pending:
            return .gray
        case .processing:
            return .blue
        case .completed:
            if isSkippedByCache { return .secondary }
            return compressionRatio > 0 ? .green : .orange
        case .failed:
            return .red
        case .cancelled:
            return .gray
        }
    }

    init(fileURL: URL) throws {
        self.fileURL = fileURL
        self.fileName = fileURL.lastPathComponent

        let resourceValues = try fileURL.resourceValues(forKeys: [.fileSizeKey])
        guard let fileSize = resourceValues.fileSize else {
            throw OptimizationError.fileAccessError("Could not read file size")
        }
        self.originalSize = Int64(fileSize)
    }

    func updateProgress(_ progress: Double, tool: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.progress = progress
            self.currentTool = tool
            if self.status != .processing {
                self.status = .processing
            }
        }
    }

    func setCompleted(optimizedSize: Int64, bestTool: String, tempFileURL: URL?) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.optimizedSize = optimizedSize
            self.bestTool = bestTool
            self.tempFileURL = tempFileURL
            self.status = .completed
            self.progress = 1.0
        }
    }

    func setFailed(error: OptimizationError) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.error = error
            self.status = .failed
            self.progress = 0.0
        }
    }

    func setCancelled() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.status = .cancelled
            self.progress = 0.0
        }
    }

    /// Record a worker's result for tool tracking
    func recordWorkerResult(toolName: String, fileSize: Int64) {
        workerResults[toolName] = fileSize
    }
}

enum JobStatus: String {
    case pending
    case processing
    case completed
    case failed
    case cancelled
}

enum OptimizationError: Error, LocalizedError {
    case fileAccessError(String)
    case unsupportedFileType(String)
    case toolExecutionError(String, String) // tool name, error message
    case tempFileError(String)
    case noOptimizationPossible

    var errorDescription: String? {
        switch self {
        case .fileAccessError(let message):
            return "File access error: \(message)"
        case .unsupportedFileType(let type):
            return "Unsupported file type: \(type)"
        case .toolExecutionError(let tool, let message):
            return "\(tool) failed: \(message)"
        case .tempFileError(let message):
            return "Temporary file error: \(message)"
        case .noOptimizationPossible:
            return "No optimization was possible for this file"
        }
    }
}
