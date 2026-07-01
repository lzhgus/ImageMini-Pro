import Foundation
import UniformTypeIdentifiers

// MARK: - Legacy FileProcessor (minimal compatibility layer)

struct FileProcessor {
    
    // MARK: - File Type Detection (redirected to ImageOptim approach)
    
    @available(*, deprecated, message: "Use IOFileType.detect(from:) instead")
    enum ImageFileType: String, CaseIterable {
        case jpeg = "image/jpeg"
        case png = "image/png"
        case gif = "image/gif"
        case webp = "image/webp"
        case heic = "image/heic"
        case svg = "image/svg+xml"
        
        var extensions: [String] {
            switch self {
            case .jpeg:
                return ["jpg", "jpeg"]
            case .png:
                return ["png"]
            case .gif:
                return ["gif"]
            case .webp:
                return ["webp"]
            case .heic:
                return ["heic", "heif"]
            case .svg:
                return ["svg"]
            }
        }
        
        // Convert to IOFileType
        var ioFileType: IOFileType? {
            switch self {
            case .png:
                return .png
            case .jpeg:
                return .jpeg
            case .gif:
                return .gif
            case .svg:
                return .svg
            default:
                return nil // webp, heic not supported by ImageOptim workers yet
            }
        }
    }
    
    @available(*, deprecated, message: "Use IOFileType.detect(from:) instead")
    static func detectFileType(at url: URL) -> ImageFileType? {
        guard let data = try? Data(contentsOf: url),
              let ioFileType = IOFileType.detect(from: data) else {
            return nil
        }
        
        // Convert IOFileType back to legacy ImageFileType
        switch ioFileType {
        case .png:
            return .png
        case .jpeg:
            return .jpeg
        case .gif:
            return .gif
        case .svg:
            return .svg
        case .webp:
            return .webp
        case .heic:
            return .heic
        case .dng:
            return nil // No legacy ImageFileType equivalent
        }
    }
    
    // MARK: - File Validation (using ImageOptim approach)
    
    static func validateImageFile(_ url: URL) throws {
        // Check file exists
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw OptimizationError.fileAccessError("File does not exist")
        }
        
        // Check file is readable
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw OptimizationError.fileAccessError("File is not readable")
        }
        
        // Check file type using ImageOptim approach
        guard let data = try? Data(contentsOf: url),
              IOFileType.detect(from: data) != nil else {
            throw OptimizationError.unsupportedFileType("Unknown or unsupported image format")
        }
        
        // Check minimum file size (avoid empty or corrupted files)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0 else {
            throw OptimizationError.fileAccessError("File is empty or size cannot be determined")
        }
        
        // Check maximum file size (avoid extremely large files that might cause issues)
        let maxSize: Int64 = 100 * 1024 * 1024 // 100MB
        if Int64(size) > maxSize {
            throw OptimizationError.fileAccessError("File is too large (maximum 100MB)")
        }
    }
    
    // MARK: - Legacy Support
    
    static func isSupportedImageFile(_ url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url) else { return false }
        return IOFileType.detect(from: data) != nil
    }
    
    static func getSupportedExtensions() -> [String] {
        return IOFileType.supportedExtensions
    }
}

// MARK: - Legacy TempFile (removed - use IOFile/IOTempFile instead)

@available(*, deprecated, message: "Use IOFile and IOTempFile instead")
class TempFile {
    let url: URL
    private let fileManager = FileManager.default
    
    init(originalURL: URL, fileType: FileProcessor.ImageFileType) throws {
        let tempDir = fileManager.temporaryDirectory
        let tempFileName = "\(UUID().uuidString).\(fileType.extensions.first!)"
        self.url = tempDir.appendingPathComponent(tempFileName)
        
        // Copy original file to temp location
        try fileManager.copyItem(at: originalURL, to: url)
    }
    
    deinit {
        // Automatic cleanup
        try? fileManager.removeItem(at: url)
    }
    
    func size() throws -> Int64 {
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        return attributes[.size] as? Int64 ?? 0
    }
}