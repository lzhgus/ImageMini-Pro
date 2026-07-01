import Foundation

/// Recursively enumerates supported image files from directories.
enum DirScanner {
    /// Recursively scan URLs, expanding directories into supported image files.
    static func scan(_ urls: [URL]) -> [URL] {
        var result: [URL] = []
        let fm = FileManager.default

        for url in urls {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                if let enumerator = fm.enumerator(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                ) {
                    while let fileURL = enumerator.nextObject() as? URL {
                        if isSupportedImage(fileURL) {
                            result.append(fileURL)
                        }
                    }
                }
            } else if isSupportedImage(url) {
                result.append(url)
            }
        }

        return result
    }

    /// Async version using structured concurrency.
    static func scanAsync(_ urls: [URL]) async -> [URL] {
        // For large directories, run on a background thread to avoid blocking
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = scan(urls)
                continuation.resume(returning: result)
            }
        }
    }

    private static func isSupportedImage(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return IOFileType.supportedExtensions.contains(ext)
    }
}
