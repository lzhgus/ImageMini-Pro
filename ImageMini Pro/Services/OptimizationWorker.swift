import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// MARK: - File Type Detection (ImageOptim approach)

enum IOFileType: Int {
    case png = 1
    case jpeg = 2
    case gif = 3
    case svg = 4
    case webp = 5
    case heic = 6
    case dng = 7

    var displayName: String {
        switch self {
        case .png: return "PNG"
        case .jpeg: return "JPEG"
        case .gif: return "GIF"
        case .svg: return "SVG"
        case .webp: return "WebP"
        case .heic: return "HEIC"
        case .dng: return "DNG"
        }
    }

    static func detect(from data: Data) -> IOFileType? {
        guard data.count >= 8 else { return nil }

        let bytes = data.withUnsafeBytes { $0.bindMemory(to: UInt8.self) }

        // PNG: 89 50 4E 47 0D 0A 1A 0A
        if bytes.count >= 8 &&
           bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47 &&
           bytes[4] == 0x0D && bytes[5] == 0x0A && bytes[6] == 0x1A && bytes[7] == 0x0A {
            return .png
        }

        // JPEG: FF D8 FF
        if bytes.count >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF {
            return .jpeg
        }

        // GIF: GIF87a or GIF89a
        if bytes.count >= 6 &&
           bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 &&
           bytes[3] == 0x38 && (bytes[4] == 0x37 || bytes[4] == 0x39) && bytes[5] == 0x61 {
            return .gif
        }

        // WebP: RIFF at 0-3, WEBP at 8-11
        if bytes.count >= 12 &&
           bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46 &&
           bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50 {
            return .webp
        }

        // HEIC: ftyp at 4-7, brand heic/heix/mif1 at 8-11
        if bytes.count >= 12 &&
           bytes[4] == 0x66 && bytes[5] == 0x74 && bytes[6] == 0x79 && bytes[7] == 0x70 {
            let brand = String(bytes: bytes[8..<12], encoding: .ascii) ?? ""
            if brand == "heic" || brand == "heix" || brand == "mif1" {
                return .heic
            }
        }

        // SVG: Basic detection for <?xml or <svg
        let string = String(data: data.prefix(200), encoding: .utf8) ?? ""
        if string.lowercased().contains("<svg") || (string.contains("<?xml") && string.lowercased().contains("svg")) {
            return .svg
        }

        return nil
    }

    /// Detect file type from file extension as a fallback
    static func detect(fromExtension ext: String) -> IOFileType? {
        switch ext.lowercased() {
        case "png": return .png
        case "jpg", "jpeg": return .jpeg
        case "gif": return .gif
        case "svg": return .svg
        case "webp": return .webp
        case "heic", "heif": return .heic
        case "dng": return .dng
        default: return nil
        }
    }

    /// Detect file type using magic bytes first, falling back to file extension.
    /// Needed for formats like DNG that share magic bytes with TIFF.
    static func detect(from data: Data, extension ext: String) -> IOFileType? {
        if let detected = detect(from: data) {
            return detected
        }
        return detect(fromExtension: ext)
    }

    /// All supported file extensions
    static var supportedExtensions: [String] {
        ["png", "jpg", "jpeg", "gif", "svg", "webp", "heic", "heif", "dng"]
    }
}

// MARK: - Worker Protocol (ImageOptim approach)

protocol OptimizationWorker: AnyObject {
    var job: OptimizationJob? { get set }
    var name: String { get }
    var settingsIdentifier: Int { get }
    var isIdempotent: Bool { get }
    var makesNonOptimizingModifications: Bool { get }
    
    func canOptimize(_ fileType: IOFileType) -> Bool
    func run() async throws
}

protocol CommandWorker: OptimizationWorker {
    func optimizeFile(_ inputFile: IOFile, to tempPath: URL) async throws -> Bool
    func executablePath(for bundleName: String) -> String?
}

// MARK: - File and TempFile (ImageOptim approach)

class IOFile {
    let path: URL
    let fileType: IOFileType
    private(set) var byteSize: Int64
    
    init?(data: Data, path: URL) {
        guard let detectedType = IOFileType.detect(from: data, extension: path.pathExtension) else { return nil }

        self.path = path
        self.fileType = detectedType
        self.byteSize = Int64(data.count)
    }

    init?(path: URL) {
        guard let data = try? Data(contentsOf: path),
              let detectedType = IOFileType.detect(from: data, extension: path.pathExtension) else { return nil }
        
        self.path = path
        self.fileType = detectedType
        self.byteSize = Int64(data.count)
    }
    
    func updateByteSize() {
        do {
            let resources = try path.resourceValues(forKeys: [.fileSizeKey])
            self.byteSize = Int64(resources.fileSize ?? 0)
        } catch {
            print("Failed to update byte size: \(error)")
        }
    }
    
    func tempCopy(to tempPath: URL) throws -> IOTempFile {
        try FileManager.default.copyItem(at: path, to: tempPath)
        guard let tempFile = IOTempFile(path: tempPath, fileType: fileType, originalSize: byteSize) else {
            throw OptimizationError.tempFileError("Could not create temp file")
        }
        return tempFile
    }
    
    var isLarge: Bool { byteSize > 10 * 1024 * 1024 } // 10MB
    var isSmall: Bool { byteSize < 32 * 1024 } // 32KB
}

class IOTempFile: IOFile {
    private let originalSize: Int64
    
    init?(path: URL, fileType: IOFileType, originalSize: Int64) {
        self.originalSize = originalSize
        super.init(path: path)
        guard self.fileType == fileType else { return nil }
    }
    
    override init?(path: URL) {
        self.originalSize = 0
        super.init(path: path)
    }
}

// MARK: - Tool Statistics (ImageOptim approach)

class ToolStats {
    let name: String
    let fileSize: Int64
    let ratio: Double
    
    init(name: String, oldSize: Int64, newSize: Int64) {
        self.name = name
        self.fileSize = newSize
        self.ratio = oldSize > 0 ? Double(oldSize) / Double(newSize) : 1.0
    }
}

// MARK: - Base Worker Implementation (ImageOptim approach)

class BaseWorker: OptimizationWorker {
    weak var job: OptimizationJob?
    let name: String
    
    var settingsIdentifier: Int { 0 }
    var isIdempotent: Bool { true }
    var makesNonOptimizingModifications: Bool { false }
    
    init(name: String, job: OptimizationJob?) {
        self.name = name
        self.job = job
    }
    
    func canOptimize(_ fileType: IOFileType) -> Bool {
        fatalError("Must be implemented by subclass")
    }
    
    func run() async throws {
        fatalError("Must be implemented by subclass")
    }
    
    func canSkip() -> Bool {
        // ImageOptim's worker skipping logic
        guard isIdempotent else { return false }
        // TODO: Implement previous results caching
        return false
    }
}

// MARK: - Command Worker Base (ImageOptim approach)

class BaseCommandWorker: BaseWorker, CommandWorker {
    private var process: Process?
    
    override func run() async throws {
        guard let job = job else {
            throw OptimizationError.fileAccessError("No job available")
        }
        
        // Get the current working file (could be original or output from previous worker)
        guard let wipInput = await job.getCurrentWorkingFile() else {
            throw OptimizationError.fileAccessError("No input file available")
        }
        
        let tempPath = createTempPath()
        
        do {
            let optimized = try await optimizeFile(wipInput, to: tempPath)
            if optimized && FileManager.default.fileExists(atPath: tempPath.path) {
                // Update job with optimized file
                let optimizedFile = IOFile(path: tempPath)
                if let file = optimizedFile {
                    // Always update job with the result, even if not smaller (some tools may improve quality)
                    await job.setFileOptimized(file, toolName: name)
                } else {
                    // Clean up if file creation failed
                    try? FileManager.default.removeItem(at: tempPath)
                }
            } else {
                // Clean up if optimization failed
                try? FileManager.default.removeItem(at: tempPath)
            }
        } catch {
            try? FileManager.default.removeItem(at: tempPath)
            throw error
        }
    }
    
    func optimizeFile(_ inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        fatalError("Must be implemented by subclass")
    }
    
    func executablePath(for bundleName: String) -> String? {
        // Prioritize bundled tools for production reliability
        if let resourcePath = Bundle.main.resourcePath {
            // Check in BundledTools/bin directory (new structure to avoid linking issues)
            let bundledToolPath = "\(resourcePath)/BundledTools/bin/\(bundleName)"
            if FileManager.default.fileExists(atPath: bundledToolPath) {
                print("✅ Found \(bundleName) in app bundle BundledTools/bin/: \(bundledToolPath)")
                return bundledToolPath
            }
            
            // Fallback to bin directory (old structure)
            let binDirPath = "\(resourcePath)/bin/\(bundleName)"
            if FileManager.default.fileExists(atPath: binDirPath) {
                print("✅ Found \(bundleName) in app bundle bin/: \(binDirPath)")
                return binDirPath
            }
            
            // Fallback to direct resource path (legacy)
            let directPath = "\(resourcePath)/\(bundleName)"
            if FileManager.default.fileExists(atPath: directPath) {
                print("✅ Found \(bundleName) in app bundle: \(directPath)")
                return directPath
            }
        }
        
        // Fallback to system paths (development/debugging)
        let systemPaths = [
            "/opt/homebrew/bin/\(bundleName)",
            "/usr/local/bin/\(bundleName)",
            "/usr/bin/\(bundleName)"
        ]
        
        for path in systemPaths {
            if FileManager.default.fileExists(atPath: path) {
                print("✅ Found \(bundleName) in system: \(path)")
                return path
            }
        }
        
        print("❌ \(bundleName) not found in bundle or system")
        return nil
    }
    
    private func createTempPath() -> URL {
        let tempDir = FileManager.default.temporaryDirectory
        let filename = "ImageMini.\(name).\(UUID().uuidString).temp"
        return tempDir.appendingPathComponent(filename)
    }
    
    // Helper method to find system tools
    func findSystemTool(_ toolName: String) -> String? {
        let systemPaths = [
            "/opt/homebrew/bin/\(toolName)",
            "/usr/local/bin/\(toolName)",
            "/usr/bin/\(toolName)"
        ]
        
        for path in systemPaths {
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        return nil
    }
    
    // MARK: - Process Execution (ImageOptim approach)
    
    func executeProcess(executable: String, arguments: [String], 
                       inputFile: IOFile? = nil,
                       outputFile: URL? = nil) async throws -> ProcessResult {
        return try await withCheckedThrowingContinuation { continuation in
            print("🔧 Executing: \(executable) \(arguments.joined(separator: " "))")
            
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            
            // Set up environment for bundled tools (ImageOptim approach)
            var environment = ProcessInfo.processInfo.environment
            environment["NSUnbufferedIO"] = "YES"
            
            // For bundled tools, set proper library paths
            if executable.contains("/Contents/Resources/") {
                // Library paths are embedded in the binaries, avoid using DYLD_* variables which are disallowed under Hardened Runtime
                // (Setting them causes the process to be killed with signal 9.)
                // print("📚 DYLD_* variables not set; relying on @loader_path embedded install names")
                
                if let resourcePath = Bundle.main.resourcePath {
                    // For tools in BundledTools/bin directory
                    if executable.contains("/BundledTools/bin/") {
                        let bundledBinPath = "\(resourcePath)/BundledTools/bin"
                        process.currentDirectoryURL = URL(fileURLWithPath: bundledBinPath)
                        print("📁 Setting working directory to BundledTools/bin/: \(bundledBinPath)")
                    }
                    // For tools in bin directory (old structure)
                    else if executable.contains("/bin/") {
                        let binPath = "\(resourcePath)/bin"
                        process.currentDirectoryURL = URL(fileURLWithPath: binPath)
                        print("📁 Setting working directory to bin/: \(binPath)")
                    } else {
                        // For tools in Resources root (old structure)
                        process.currentDirectoryURL = URL(fileURLWithPath: resourcePath)
                        print("📁 Setting working directory to: \(resourcePath)")
                    }
                } else {
                    print("⚠️ Could not determine resource path for bundled tool")
                }
            } else {
                // For system tools, use default directory
                let bundlePath = Bundle.main.bundlePath
                let macosPath = bundlePath + "/Contents/MacOS"
                process.currentDirectoryURL = URL(fileURLWithPath: macosPath)
                print("📁 Setting working directory to: \(macosPath)")
            }
            
            process.environment = environment
            
            // Set up pipes
            let outputPipe = Pipe()
            let errorPipe = Pipe()
            
            if let inputFile = inputFile {
                do {
                    let inputHandle = try FileHandle(forReadingFrom: inputFile.path)
                    process.standardInput = inputHandle
                } catch {
                    continuation.resume(throwing: OptimizationError.toolExecutionError(name, "Could not read input file"))
                    return
                }
            }
            
            if let outputFile = outputFile {
                do {
                    // Create empty output file
                    FileManager.default.createFile(atPath: outputFile.path, contents: Data(), attributes: nil)
                    let outputHandle = try FileHandle(forWritingTo: outputFile)
                    process.standardOutput = outputHandle
                } catch {
                    continuation.resume(throwing: OptimizationError.toolExecutionError(name, "Could not create output file"))
                    return
                }
            } else {
                process.standardOutput = outputPipe
            }
            
            process.standardError = errorPipe
            
            self.process = process
            
            do {
                try process.run()
                
                // Set process priority (ImageOptim approach)
                let pid = process.processIdentifier
                if pid > 1 {
                    setpriority(PRIO_PROCESS, id_t(pid), PRIO_MAX / 2)
                }
                
                process.waitUntilExit()
                
                let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
                let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                
                let result = ProcessResult(
                    exitCode: process.terminationStatus,
                    output: String(data: outputData, encoding: .utf8) ?? "",
                    error: String(data: errorData, encoding: .utf8) ?? ""
                )
                
                continuation.resume(returning: result)
                
            } catch {
                continuation.resume(throwing: OptimizationError.toolExecutionError(name, error.localizedDescription))
            }
        }
    }
}

// MARK: - Process Result

struct ProcessResult {
    let exitCode: Int32
    let output: String
    let error: String
    
    var isSuccess: Bool {
        return exitCode == 0
    }
}

// MARK: - Specific Workers (ImageOptim approach)

// MARK: - PngquantWorker (ImageOptim port)

class PngquantWorker: BaseCommandWorker {
    private let minQuality: Int
    private let speed: Int
    
    init(level: Int, minQuality: Int, job: OptimizationJob?) {
        self.minQuality = minQuality
        self.speed = min(3, 7 - level)
        super.init(name: "pngquant", job: job)
    }
    
    override var settingsIdentifier: Int {
        return minQuality
    }
    
    override var makesNonOptimizingModifications: Bool {
        return minQuality < 100
    }
    
    override func canOptimize(_ fileType: IOFileType) -> Bool {
        return fileType == .png
    }
    
    override func optimizeFile(_ inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        guard let executablePath = executablePath(for: "pngquant") else {
            // Fallback to Core Graphics optimization when tool not available
            print("⚠️ pngquant not found, using Core Graphics fallback")
            return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
        }
        
        let maxQuality = min(100, minQuality + 20)
        let arguments = [
            "256",
            "--skip-if-larger",
            "-s\(speed)",
            "--quality", "\(minQuality)-\(maxQuality)",
            "--output", tempPath.path,
            inputFile.path.path
        ]
        
        let result = try await executeProcess(
            executable: executablePath,
            arguments: arguments
        )
        
        // pngquant specific exit codes (ImageOptim approach)
        if result.exitCode == 99 {
            print("pngquant skipped image due to low quality")
            return false
        } else if result.exitCode == 98 {
            print("pngquant skipped image due to poor compression")
            return false
        } else if result.exitCode != 0 {
            throw OptimizationError.toolExecutionError(name, "Exit code: \(result.exitCode)")
        }
        
        return true
    }
    
    // Core Graphics fallback when pngquant not available (lossy PNG)
    private func optimizeWithCoreGraphics(inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        print("🎨 Core Graphics PNG optimization (pngquant fallback) starting for file size: \(inputFile.byteSize) bytes")
        
        // Skip very large files to avoid IOSurface issues
        if inputFile.byteSize > 50 * 1024 * 1024 { // 50MB limit
            print("⚠️ File too large for Core Graphics optimization: \(inputFile.byteSize) bytes")
            throw OptimizationError.toolExecutionError("Core Graphics", "File too large (>50MB)")
        }
        
        // Create image source with limited memory usage
        let sourceOptions = [kCGImageSourceShouldCacheImmediately: false] as CFDictionary
        guard let imageSource = CGImageSourceCreateWithURL(inputFile.path as CFURL, sourceOptions),
              let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            print("❌ Core Graphics failed to read PNG image")
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not read PNG image")
        }
        
        print("✅ Core Graphics successfully read PNG image")
        
        guard let destination = CGImageDestinationCreateWithURL(tempPath as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not create PNG output")
        }
        
        // PNG is lossless in Core Graphics, so we can't exactly replicate pngquant's lossy compression
        // But we can still optimize by removing metadata and recompressing
        let destinationOptions: [CFString: Any] = [:]
        
        CGImageDestinationAddImage(destination, image, destinationOptions as CFDictionary)
        
        guard CGImageDestinationFinalize(destination) else {
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not save optimized PNG")
        }
        
        // Check if optimization was successful
        let optimizedSize = try tempPath.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        let wasOptimized = optimizedSize < inputFile.byteSize && optimizedSize > 0
        
        print("📊 Original: \(inputFile.byteSize) bytes, Optimized: \(optimizedSize) bytes")
        print("⚠️ Note: Core Graphics cannot replicate pngquant's lossy compression, using lossless PNG optimization")
        print("✅ Core Graphics PNG optimization (pngquant fallback) completed: \(wasOptimized ? "OPTIMIZED" : "NO_CHANGE")")
        
        return wasOptimized
    }
}

// MARK: - OxiPngWorker (ImageOptim port)

class OxiPngWorker: BaseCommandWorker {
    private let optLevel: Int
    private let stripMetadata: Bool
    
    init(level: Int, stripMetadata: Bool, job: OptimizationJob?) {
        self.optLevel = max(2, min(level, 6))
        self.stripMetadata = stripMetadata
        super.init(name: "oxipng", job: job)
    }
    
    override var settingsIdentifier: Int {
        return 2 * (optLevel * 2 + (stripMetadata ? 1 : 0))
    }
    
    override func canOptimize(_ fileType: IOFileType) -> Bool {
        return fileType == .png
    }
    
    override func optimizeFile(_ inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        guard let executablePath = executablePath(for: "oxipng") else {
            // Fallback to Core Graphics optimization when tool not available
            print("⚠️ oxipng not found, using Core Graphics fallback")
            return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
        }
        
        var arguments = [
            "-o\(optLevel > 0 ? optLevel : 6)",
            "-i0", "-a",
            "--out", tempPath.path,
            "--", inputFile.path.path
        ]
        
        if stripMetadata {
            arguments.insert("--strip=safe", at: 0)
        }
        
        let result = try await executeProcess(
            executable: executablePath,
            arguments: arguments
        )
        
        guard result.isSuccess else {
            throw OptimizationError.toolExecutionError(name, result.error)
        }
        
        return true
    }
    
    // Core Graphics fallback when oxipng not available
    private func optimizeWithCoreGraphics(inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        print("🎨 Core Graphics PNG optimization starting for file size: \(inputFile.byteSize) bytes")
        
        // Skip very large files to avoid IOSurface issues
        if inputFile.byteSize > 50 * 1024 * 1024 { // 50MB limit
            print("⚠️ File too large for Core Graphics optimization: \(inputFile.byteSize) bytes")
            throw OptimizationError.toolExecutionError("Core Graphics", "File too large (>50MB)")
        }
        
        // Create image source with limited memory usage
        let sourceOptions = [kCGImageSourceShouldCacheImmediately: false] as CFDictionary
        guard let imageSource = CGImageSourceCreateWithURL(inputFile.path as CFURL, sourceOptions),
              let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            print("❌ Core Graphics failed to read PNG image")
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not read PNG image")
        }
        
        print("✅ Core Graphics successfully read PNG image")
        
        guard let destination = CGImageDestinationCreateWithURL(tempPath as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not create PNG output")
        }
        
        // Optimize PNG settings - PNG is lossless, focus on compression
        let destinationOptions: [CFString: Any] = [:]
        
        CGImageDestinationAddImage(destination, image, destinationOptions as CFDictionary)
        
        guard CGImageDestinationFinalize(destination) else {
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not save optimized PNG")
        }
        
        // Check if optimization was successful
        let optimizedSize = try tempPath.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        let wasOptimized = optimizedSize < inputFile.byteSize && optimizedSize > 0
        
        print("📊 Original: \(inputFile.byteSize) bytes, Optimized: \(optimizedSize) bytes")
        print("✅ Core Graphics PNG optimization completed: \(wasOptimized ? "OPTIMIZED" : "NO_CHANGE")")
        
        return wasOptimized
    }
}

// MARK: - JpegoptimWorker (ImageOptim port)

class JpegoptimWorker: BaseCommandWorker {
    private let maxQuality: Int
    private let stripMetadata: Bool
    
    init(maxQuality: Int, stripMetadata: Bool, job: OptimizationJob?) {
        self.maxQuality = maxQuality
        self.stripMetadata = stripMetadata
        super.init(name: "jpegoptim", job: job)
    }
    
    override var settingsIdentifier: Int {
        return maxQuality * 2 + (stripMetadata ? 1 : 0)
    }
    
    override func canOptimize(_ fileType: IOFileType) -> Bool {
        return fileType == .jpeg
    }
    
    override func optimizeFile(_ inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        guard let executablePath = executablePath(for: "jpegoptim") else {
            // Fallback to Core Graphics optimization when tool not available
            print("⚠️ jpegoptim not found, using Core Graphics fallback")
            return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
        }
        
        // Test if the bundled tool can run at all - use help command as it's more reliable
        do {
            let testResult = try await executeProcess(
                executable: executablePath,
                arguments: ["--help"]
            )
            // For jpegoptim, --help exits with code 1 but still means it works
            if testResult.exitCode != 0 && testResult.exitCode != 1 {
                print("⚠️ jpegoptim bundled tool test failed (exit \(testResult.exitCode)), trying system tools")
                
                // Try system tools as fallback before Core Graphics
                if let systemPath = findSystemTool("jpegoptim") {
                    print("✅ Found system jpegoptim at: \(systemPath)")
                    return try await optimizeWithSystemTool(systemPath, inputFile: inputFile, to: tempPath)
                } else {
                    print("⚠️ No system jpegoptim found, using Core Graphics fallback")
                    return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
                }
            }
        } catch {
            print("⚠️ jpegoptim bundled tool cannot execute: \(error)")
            // Try system tools first
            if let systemPath = findSystemTool("jpegoptim") {
                print("✅ Found system jpegoptim at: \(systemPath)")
                return try await optimizeWithSystemTool(systemPath, inputFile: inputFile, to: tempPath)
            } else {
                print("⚠️ No system jpegoptim found, using Core Graphics fallback")
                return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
            }
        }
        
        // Create a temp copy to work on since jpegoptim modifies in place
        let workingPath = tempPath.appendingPathExtension("working")
        try FileManager.default.copyItem(at: inputFile.path, to: workingPath)
        
        var arguments = [
            "-m\(maxQuality)",
            workingPath.path
        ]
        
        if stripMetadata {
            arguments.insert("--strip-all", at: 0)
        }
        
        let result = try await executeProcess(
            executable: executablePath,
            arguments: arguments
        )
        
        guard result.isSuccess else {
            // Clean up working file
            try? FileManager.default.removeItem(at: workingPath)
            print("⚠️ jpegoptim optimization failed (exit \(result.exitCode)): \(result.error)")
            
            // Try system tools before Core Graphics
            if let systemPath = findSystemTool("jpegoptim") {
                print("🔄 Trying system jpegoptim as final fallback")
                return try await optimizeWithSystemTool(systemPath, inputFile: inputFile, to: tempPath)
            } else {
                print("🎨 Falling back to Core Graphics JPEG optimization")
                return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
            }
        }
        
        // Move the optimized file to final temp path
        try FileManager.default.moveItem(at: workingPath, to: tempPath)
        
        return true
    }
    
    // System tool fallback when bundled jpegoptim fails
    private func optimizeWithSystemTool(_ executablePath: String, inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        print("🔧 Using system jpegoptim: \(executablePath)")
        
        // Create a temp copy to work on since jpegoptim modifies in place  
        let workingPath = tempPath.appendingPathExtension("working")
        try FileManager.default.copyItem(at: inputFile.path, to: workingPath)
        
        var arguments = [
            "-m\(maxQuality)",
            workingPath.path
        ]
        
        if stripMetadata {
            arguments.insert("--strip-all", at: 0)
        }
        
        let result = try await executeProcess(
            executable: executablePath,
            arguments: arguments
        )
        
        guard result.isSuccess else {
            // Clean up working file
            try? FileManager.default.removeItem(at: workingPath)
            print("⚠️ System jpegoptim also failed (exit \(result.exitCode)): \(result.error)")
            print("🎨 Falling back to Core Graphics JPEG optimization")
            return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
        }
        
        // Move the optimized file to final temp path
        try FileManager.default.moveItem(at: workingPath, to: tempPath)
        
        return true
    }
    
    // Core Graphics fallback when jpegoptim not available
    private func optimizeWithCoreGraphics(inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        print("🎨 Core Graphics JPEG optimization starting for file size: \(inputFile.byteSize) bytes")
        
        // Skip very large files to avoid IOSurface issues
        if inputFile.byteSize > 50 * 1024 * 1024 { // 50MB limit
            print("⚠️ File too large for Core Graphics optimization: \(inputFile.byteSize) bytes")
            throw OptimizationError.toolExecutionError("Core Graphics", "File too large (>50MB)")
        }
        
        // Create image source with limited memory usage
        let sourceOptions = [kCGImageSourceShouldCacheImmediately: false] as CFDictionary
        guard let imageSource = CGImageSourceCreateWithURL(inputFile.path as CFURL, sourceOptions),
              let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            print("❌ Core Graphics failed to read JPEG image")
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not read JPEG image")
        }
        
        print("✅ Core Graphics successfully read JPEG image")
        
        guard let destination = CGImageDestinationCreateWithURL(tempPath as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not create JPEG output")
        }
        
        // Optimize JPEG settings - be more aggressive about compression to ensure size reduction
        // Use a lower quality to actually achieve compression
        let qualityValue = min(0.75, Double(maxQuality) / 100.0) // More aggressive compression
        let destinationOptions: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: qualityValue,
            kCGImagePropertyOrientation: 1, // Reset orientation
            kCGImageDestinationOptimizeColorForSharing: true,
            // Remove metadata for smaller file size
            kCGImagePropertyExifDictionary: [:],  // Remove EXIF
            kCGImagePropertyIPTCDictionary: [:],  // Remove IPTC  
            kCGImagePropertyTIFFDictionary: [:],  // Remove TIFF metadata
        ]
        
        CGImageDestinationAddImage(destination, image, destinationOptions as CFDictionary)
        
        guard CGImageDestinationFinalize(destination) else {
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not save optimized JPEG")
        }
        
        // Check if optimization was successful
        let optimizedSize = try tempPath.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        let wasOptimized = optimizedSize < inputFile.byteSize && optimizedSize > 0
        
        print("📊 Original: \(inputFile.byteSize) bytes, Optimized: \(optimizedSize) bytes")
        print("✅ Core Graphics JPEG optimization completed: \(wasOptimized ? "OPTIMIZED" : "NO_CHANGE")")
        
        return wasOptimized
    }
}

// MARK: - JpegtranWorker (ImageOptim port)

class JpegtranWorker: BaseCommandWorker {
    private let progressive: Bool
    private let stripMetadata: Bool
    
    init(progressive: Bool, stripMetadata: Bool, job: OptimizationJob?) {
        self.progressive = progressive
        self.stripMetadata = stripMetadata
        super.init(name: "jpegtran", job: job)
    }
    
    override var settingsIdentifier: Int {
        return (progressive ? 2 : 0) + (stripMetadata ? 1 : 0)
    }
    
    override func canOptimize(_ fileType: IOFileType) -> Bool {
        return fileType == .jpeg
    }
    
    override func optimizeFile(_ inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        guard let executablePath = executablePath(for: "jpegtran") else {
            // Fallback to Core Graphics optimization when tool not available
            print("⚠️ jpegtran not found, using Core Graphics fallback")
            return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
        }
        
        // Test if the bundled tool can run at all
        do {
            let testResult = try await executeProcess(
                executable: executablePath,
                arguments: ["-version"]
            )
            // jpegtran -version actually exits with code 1 but prints version info
            if testResult.exitCode != 0 && testResult.exitCode != 1 {
                print("⚠️ jpegtran bundled tool test failed (exit \(testResult.exitCode)), trying system tools")
                
                // Try system tools as fallback before Core Graphics
                if let systemPath = findSystemTool("jpegtran") {
                    print("✅ Found system jpegtran at: \(systemPath)")
                    return try await optimizeWithSystemJpegtran(systemPath, inputFile: inputFile, to: tempPath)
                } else {
                    print("⚠️ No system jpegtran found, using Core Graphics fallback")
                    return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
                }
            }
        } catch {
            print("⚠️ jpegtran bundled tool cannot execute: \(error)")
            // Try system tools first
            if let systemPath = findSystemTool("jpegtran") {
                print("✅ Found system jpegtran at: \(systemPath)")
                return try await optimizeWithSystemJpegtran(systemPath, inputFile: inputFile, to: tempPath)
            } else {
                print("⚠️ No system jpegtran found, using Core Graphics fallback")
                return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
            }
        }
        
        var arguments = [
            "-optimize",
            "-outfile", tempPath.path,
            inputFile.path.path
        ]
        
        if progressive {
            arguments.insert("-progressive", at: 1)
        }
        
        if stripMetadata {
            arguments.insert("-copy", at: 1)
            arguments.insert("none", at: 2)
        }
        
        let result = try await executeProcess(
            executable: executablePath,
            arguments: arguments
        )
        
        guard result.isSuccess else {
            print("⚠️ jpegtran optimization failed (exit \(result.exitCode)): \(result.error)")
            
            // Try system tools before Core Graphics
            if let systemPath = findSystemTool("jpegtran") {
                print("🔄 Trying system jpegtran as final fallback")
                return try await optimizeWithSystemJpegtran(systemPath, inputFile: inputFile, to: tempPath)
            } else {
                print("🎨 Falling back to Core Graphics JPEG optimization")
                return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
            }
        }
        
        return true
    }
    
    // System tool fallback when bundled jpegtran fails
    private func optimizeWithSystemJpegtran(_ executablePath: String, inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        print("🔧 Using system jpegtran: \(executablePath)")
        
        var arguments = [
            "-optimize",
            "-outfile", tempPath.path,
            inputFile.path.path
        ]
        
        if progressive {
            arguments.insert("-progressive", at: 1)
        }
        
        if stripMetadata {
            arguments.insert("-copy", at: 1)
            arguments.insert("none", at: 2)
        }
        
        let result = try await executeProcess(
            executable: executablePath,
            arguments: arguments
        )
        
        guard result.isSuccess else {
            print("⚠️ System jpegtran also failed (exit \(result.exitCode)): \(result.error)")
            print("🎨 Falling back to Core Graphics JPEG optimization")
            return try await optimizeWithCoreGraphics(inputFile: inputFile, to: tempPath)
        }
        
        return true
    }
    
    // Core Graphics fallback when jpegtran not available
    private func optimizeWithCoreGraphics(inputFile: IOFile, to tempPath: URL) async throws -> Bool {
        print("🎨 Core Graphics JPEG optimization (jpegtran fallback) starting for file size: \(inputFile.byteSize) bytes")
        
        // Skip very large files to avoid IOSurface issues
        if inputFile.byteSize > 50 * 1024 * 1024 { // 50MB limit
            print("⚠️ File too large for Core Graphics optimization: \(inputFile.byteSize) bytes")
            throw OptimizationError.toolExecutionError("Core Graphics", "File too large (>50MB)")
        }
        
        // Create image source with limited memory usage
        let sourceOptions = [kCGImageSourceShouldCacheImmediately: false] as CFDictionary
        guard let imageSource = CGImageSourceCreateWithURL(inputFile.path as CFURL, sourceOptions),
              let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            print("❌ Core Graphics failed to read JPEG image")
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not read JPEG image")
        }
        
        print("✅ Core Graphics successfully read JPEG image")
        
        guard let destination = CGImageDestinationCreateWithURL(tempPath as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not create JPEG output")
        }
        
        // Optimize JPEG settings - be more aggressive about compression to ensure size reduction
        var destinationOptions: [CFString: Any] = [
            kCGImagePropertyOrientation: 1, // Reset orientation like jpegtran
            kCGImageDestinationOptimizeColorForSharing: true,
            // Remove metadata for smaller file size (like jpegtran -copy none)
            kCGImagePropertyExifDictionary: [:],  // Remove EXIF
            kCGImagePropertyIPTCDictionary: [:],  // Remove IPTC  
            kCGImagePropertyTIFFDictionary: [:],  // Remove TIFF metadata
        ]
        
        // Use more aggressive compression to actually reduce file size
        if progressive {
            destinationOptions[kCGImageDestinationLossyCompressionQuality] = 0.70 // More aggressive for progressive
        } else {
            destinationOptions[kCGImageDestinationLossyCompressionQuality] = 0.75 // More aggressive compression
        }
        
        CGImageDestinationAddImage(destination, image, destinationOptions as CFDictionary)
        
        guard CGImageDestinationFinalize(destination) else {
            throw OptimizationError.toolExecutionError("Core Graphics", "Could not save optimized JPEG")
        }
        
        // Check if optimization was successful
        let optimizedSize = try tempPath.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        let wasOptimized = optimizedSize < inputFile.byteSize && optimizedSize > 0
        
        print("📊 Original: \(inputFile.byteSize) bytes, Optimized: \(optimizedSize) bytes")
        print("✅ Core Graphics JPEG optimization (jpegtran fallback) completed: \(wasOptimized ? "OPTIMIZED" : "NO_CHANGE")")
        
        return wasOptimized
    }
}

// MARK: - Worker Factory (ImageOptim approach)

class WorkerFactory {
    /// Create workers for a file type, reading configuration from UserPreferences.
    static func createWorkers(for fileType: IOFileType, level: Int, job: OptimizationJob) -> [OptimizationWorker] {
        let prefs = UserPreferences.shared
        var workers: [OptimizationWorker] = []
        let stripMeta = prefs.stripMetadata

        switch fileType {
        case .png:
            if prefs.pngquantEnabled && prefs.lossyEnabled && level > 1 {
                let minQuality = Int(prefs.pngQuality)
                workers.append(PngquantWorker(level: level, minQuality: minQuality, job: job))
            }
            if prefs.oxipngEnabled {
                workers.append(OxiPngWorker(level: level, stripMetadata: stripMeta, job: job))
            }

        case .jpeg:
            if prefs.jpegoptimEnabled {
                let maxQuality = Int(prefs.jpegQuality)
                workers.append(JpegoptimWorker(maxQuality: maxQuality, stripMetadata: stripMeta, job: job))
            }
            if prefs.jpegtranEnabled {
                workers.append(JpegtranWorker(progressive: true, stripMetadata: stripMeta, job: job))
            }
            
        case .gif:
            if prefs.gifsicleEnabled {
                if prefs.lossyEnabled {
                    let lossyLevel = Int((100 - prefs.gifQuality) * 2) // Map 0-100 quality to 0-200 lossy
                    workers.append(GifsicleWorker(lossyLevel: lossyLevel, job: job))
                }
                workers.append(GifsicleWorker(lossyLevel: 0, job: job)) // Lossless pass
            }

        case .svg:
            if prefs.svgcleanerEnabled {
                workers.append(SvgcleanerWorker(job: job))
            }

        case .webp:
            let quality = prefs.lossyEnabled ? prefs.webpQuality : 100
            workers.append(WebPWorker(quality: quality, job: job))

        case .heic:
            let quality = prefs.lossyEnabled ? prefs.heicQuality : 100
            workers.append(HEICWorker(quality: quality, job: job))

        case .dng:
            if prefs.dnglabEnabled {
                workers.append(DnglabWorker(stripMetadata: stripMeta, job: job))
            }
        }

        return workers
    }
}

// Add c function import for setpriority
import Darwin

// Extend OptimizationJob to match ImageOptim's Job interface
// Global working files manager to avoid actor isolation issues
private actor WorkingFilesManager {
    private var workingFiles: [String: URL] = [:]
    
    func getWorkingFile(for key: String) -> URL? {
        return workingFiles[key]
    }
    
    func setWorkingFile(for key: String, url: URL) {
        workingFiles[key] = url
    }
    
    func removeWorkingFile(for key: String) {
        workingFiles.removeValue(forKey: key)
    }
}

private let workingFilesManager = WorkingFilesManager()

extension OptimizationJob {
    nonisolated var wipInput: IOFile? {
        // Since we can't await in a computed property, fall back to original file.
        // The actual working file will be accessed properly in the worker run method.
        return IOFile(path: fileURL)
    }
    
    @MainActor
    func setFileOptimized(_ file: IOFile, toolName: String) {
        let newSize = file.byteSize
        let oldSize = originalSize // Use original size for comparison
        
        if newSize < oldSize {
            optimizedSize = newSize
            bestTool = toolName
            
            // Update the working file for the next worker
            let key = fileURL.path
            Task {
                await workingFilesManager.setWorkingFile(for: key, url: file.path)
            }
            
            // Update best tool statistics (ImageOptim approach)
            let stats = ToolStats(name: toolName, oldSize: oldSize, newSize: newSize)
            updateBestToolName(stats)
        }
    }
    
    @MainActor
    func resetWorkingFile() {
        let key = fileURL.path
        Task {
            await workingFilesManager.removeWorkingFile(for: key)
        }
    }
    
    // Add async method to get current working file
    func getCurrentWorkingFile() async -> IOFile? {
        let key = fileURL.path
        if let workingPath = await workingFilesManager.getWorkingFile(for: key) {
            return IOFile(path: workingPath)
        }
        return IOFile(path: fileURL)
    }
    
    private func updateBestToolName(_ newTool: ToolStats) {
        // Track this worker's result for best tool display
        recordWorkerResult(toolName: newTool.name, fileSize: newTool.fileSize)

        // Build combined tool name from all workers that contributed improvements
        let sortedResults = workerResults.sorted { $0.value < $1.value }
        if let best = sortedResults.first {
            bestTool = best.key
        }
    }
}