import AppKit

/// Manages dock badge to show optimization progress.
enum DockBadgeManager {
    /// Update dock badge with processing count. Pass 0 to clear.
    @MainActor
    static func update(processingCount: Int) {
        if processingCount > 0 {
            NSApp.dockTile.badgeLabel = "\(processingCount)"
        } else {
            NSApp.dockTile.badgeLabel = nil
        }
    }

    /// Show a brief summary on completion, then clear.
    @MainActor
    static func showCompletion(savedText: String) {
        NSApp.dockTile.badgeLabel = savedText
        // Clear after 3 seconds
        Task {
            try? await Task.sleep(for: .seconds(3))
            NSApp.dockTile.badgeLabel = nil
        }
    }

    /// Clear the dock badge.
    @MainActor
    static func clear() {
        NSApp.dockTile.badgeLabel = nil
    }
}
