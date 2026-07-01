import SwiftUI
import AppKit

/// Semantic color tokens that adapt to light and dark mode.
/// Replaces all hardcoded `Color(white: ...)` values throughout the app.
extension Color {
    // MARK: - Backgrounds

    /// Main window background
    static let appBackground = Color(nsColor: .windowBackgroundColor)

    /// Slightly elevated surface (cards, panels)
    static let cardSurface = Color(nsColor: .controlBackgroundColor)

    // MARK: - Borders & Dividers

    /// Subtle border/separator
    static let subtleBorder = Color(nsColor: .separatorColor)

    // MARK: - Text (beyond .primary / .secondary)

    /// Tertiary text — dim labels, hints
    static let tertiaryLabel = Color(nsColor: .tertiaryLabelColor)

    /// Quaternary text — very dim hints, keyboard shortcuts
    static let quaternaryLabel = Color(nsColor: .quaternaryLabelColor)
}
