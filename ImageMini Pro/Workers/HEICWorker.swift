import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// HEIC optimizer using Apple's ImageIO framework (no external tool needed).
class HEICWorker: BaseWorker {
    private let quality: Double

    init(quality: Double, job: OptimizationJob?) {
        self.quality = quality
        super.init(name: "HEIC (ImageIO)", job: job)
    }

    override var makesNonOptimizingModifications: Bool {
        return quality < 100
    }

    override func canOptimize(_ fileType: IOFileType) -> Bool {
        return fileType == .heic
    }

    override func run() async throws {
        guard let job = job else {
            throw OptimizationError.fileAccessError("No job available")
        }

        guard let wipInput = await job.getCurrentWorkingFile() else {
            throw OptimizationError.fileAccessError("No input file available")
        }

        let tempPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("ImageMini.heic.\(UUID().uuidString).temp")

        let optimized = try await optimizeHEIC(inputFile: wipInput, to: tempPath)

        if optimized, FileManager.default.fileExists(atPath: tempPath.path) {
            if let file = IOFile(path: tempPath) {
                await job.setFileOptimized(file, toolName: name)
            } else {
                try? FileManager.default.removeItem(at: tempPath)
            }
        } else {
            try? FileManager.default.removeItem(at: tempPath)
        }
    }

    private func optimizeHEIC(inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        if inputFile.byteSize > 50 * 1024 * 1024 {
            throw OptimizationError.toolExecutionError("HEIC", "File too large (>50MB)")
        }

        let sourceOptions = [kCGImageSourceShouldCacheImmediately: false] as CFDictionary
        guard let imageSource = CGImageSourceCreateWithURL(inputFile.path as CFURL, sourceOptions),
              let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            throw OptimizationError.toolExecutionError("HEIC", "Could not read HEIC image")
        }

        guard let destination = CGImageDestinationCreateWithURL(
            tempPath as CFURL,
            UTType.heic.identifier as CFString,
            1,
            nil
        ) else {
            throw OptimizationError.toolExecutionError("HEIC", "Could not create HEIC output")
        }

        let destinationOptions: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality / 100.0
        ]

        CGImageDestinationAddImage(destination, image, destinationOptions as CFDictionary)

        guard CGImageDestinationFinalize(destination) else {
            throw OptimizationError.toolExecutionError("HEIC", "Could not save optimized HEIC")
        }

        let optimizedSize = try tempPath.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        return optimizedSize < inputFile.byteSize && optimizedSize > 0
    }
}
