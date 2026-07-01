import Foundation
import SwiftUI

/// Three user-facing compression presets that internally configure all tool parameters.
enum CompressionPreset: String, CaseIterable {
    case lossless   // Fast, no quality loss
    case balanced   // Recommended — moderate lossy + lossless
    case maximum    // Best compression, slower, more aggressive lossy
}

/// Persistent preferences backed by @AppStorage.
class UserPreferences: ObservableObject {
    static let shared = UserPreferences()

    // MARK: - General

    @AppStorage("operationMode") var operationModeRaw: String = "exportToFolder" {
        didSet { objectWillChange.send() }
    }

    var operationMode: Configuration.OperationMode {
        get { operationModeRaw == "optimizeOriginals" ? .optimizeOriginals : .exportToFolder }
        set {
            operationModeRaw = newValue == .optimizeOriginals ? "optimizeOriginals" : "exportToFolder"
        }
    }

    @AppStorage("exportPath") var exportPath: String = "" {
        didSet { objectWillChange.send() }
    }

    @AppStorage("warnBeforeReplacing") var warnBeforeReplacing: Bool = true {
        didSet { objectWillChange.send() }
    }

    // MARK: - Compression Preset

    @AppStorage("compressionPreset") var compressionPresetRaw: String = "balanced" {
        didSet { objectWillChange.send() }
    }

    var compressionPreset: CompressionPreset {
        get { CompressionPreset(rawValue: compressionPresetRaw) ?? .balanced }
        set { compressionPresetRaw = newValue.rawValue }
    }

    // MARK: - Derived Settings (from preset)

    /// Internal optimization level mapped from preset.
    var optimizationLevel: Int {
        switch compressionPreset {
        case .lossless: return 2
        case .balanced: return 3
        case .maximum: return 5
        }
    }

    /// Whether lossy compression is enabled.
    var lossyEnabled: Bool {
        compressionPreset != .lossless
    }

    /// PNG quality (0-100).
    var pngQuality: Double {
        switch compressionPreset {
        case .lossless: return 100
        case .balanced: return 75
        case .maximum: return 60
        }
    }

    /// JPEG quality (0-100).
    var jpegQuality: Double {
        switch compressionPreset {
        case .lossless: return 100
        case .balanced: return 80
        case .maximum: return 70
        }
    }

    /// GIF quality (0-100).
    var gifQuality: Double {
        switch compressionPreset {
        case .lossless: return 100
        case .balanced: return 80
        case .maximum: return 65
        }
    }

    /// WebP quality (0-100).
    var webpQuality: Double {
        switch compressionPreset {
        case .lossless: return 100
        case .balanced: return 80
        case .maximum: return 70
        }
    }

    /// HEIC quality (0-100).
    var heicQuality: Double {
        switch compressionPreset {
        case .lossless: return 100
        case .balanced: return 80
        case .maximum: return 70
        }
    }

    // MARK: - Tools (always enabled, driven by preset)

    var stripMetadata: Bool { compressionPreset == .maximum }
    var pngquantEnabled: Bool { true }
    var oxipngEnabled: Bool { true }
    var jpegoptimEnabled: Bool { true }
    var jpegtranEnabled: Bool { true }
    var gifsicleEnabled: Bool { true }
    var svgcleanerEnabled: Bool { true }
    var dnglabEnabled: Bool { true }

    // MARK: - Performance (auto, no user control)

    var lowPriorityMode: Bool { false }
    var concurrentJobs: Int { 0 } // Always auto

    var effectiveConcurrentJobs: Int {
        ProcessInfo.processInfo.processorCount
    }

    // MARK: - File Type Preferences

    var preservePermissions: Bool { true }
    var preserveDates: Bool { false }

    // MARK: - Helpers

    /// Generate a settings hash for cache invalidation.
    var settingsHash: Int {
        var hasher = Hasher()
        hasher.combine(compressionPresetRaw)
        return hasher.finalize()
    }
}
