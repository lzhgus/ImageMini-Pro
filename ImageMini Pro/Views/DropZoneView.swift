import SwiftUI

/// Drop zone with animated icon, format badges, and inviting browse button.
struct DropZoneView: View {
    var onBrowse: () -> Void
    var isTargeted: Bool = false

    @State private var appeared = false
    @State private var iconFloat = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 28) {
                // Animated drop icon
                dropIcon

                // Text + browse
                VStack(spacing: 16) {
                    VStack(spacing: 6) {
                        Text("Drop images here")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(isTargeted ? .primary : .secondary)

                        Text("or browse to select files and folders")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.tertiaryLabel)
                    }

                    Button(action: onBrowse) {
                        HStack(spacing: 6) {
                            Image(systemName: "folder")
                                .font(.system(size: 12, weight: .medium))
                            Text("Browse")
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.cardSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.subtleBorder, lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("o")
                }

                // Format badges
                formatBadges
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 12)

            Spacer()

            // Keyboard hint
            Text("\u{2318}O to browse")
                .font(.system(size: 11))
                .foregroundStyle(Color.quaternaryLabel)
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(dropBorder)
        .onAppear {
            withAnimation(.easeOut(duration: 0.5).delay(0.1)) {
                appeared = true
            }
            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) {
                iconFloat = true
            }
        }
    }

    // MARK: - Drop Icon

    private var dropIcon: some View {
        ZStack {
            // Outer glow ring
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.green.opacity(isTargeted ? 0.12 : 0.04),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 20,
                        endRadius: 55
                    )
                )
                .frame(width: 110, height: 110)
                .scaleEffect(isTargeted ? 1.15 : 1.0)

            // Icon circle
            Circle()
                .fill(Color.cardSurface)
                .overlay(
                    Circle()
                        .strokeBorder(
                            isTargeted ? Color.secondary : Color.subtleBorder,
                            lineWidth: 1
                        )
                )
                .frame(width: 68, height: 68)

            Image(systemName: isTargeted ? "arrow.down.circle.fill" : "photo.on.rectangle.angled")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(isTargeted ? .green : Color.tertiaryLabel)
                .symbolEffect(.bounce, value: isTargeted)
        }
        .offset(y: iconFloat ? -4 : 4)
        .animation(.easeInOut(duration: 0.25), value: isTargeted)
    }

    // MARK: - Drop Border

    private var dropBorder: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(
                isTargeted
                    ? Color.green.opacity(0.4)
                    : Color.subtleBorder,
                style: StrokeStyle(
                    lineWidth: isTargeted ? 2 : 1,
                    dash: isTargeted ? [] : [6, 4]
                )
            )
            .padding(16)
            .animation(.easeOut(duration: 0.2), value: isTargeted)
    }

    // MARK: - Format Badges

    private var formatBadges: some View {
        HStack(spacing: 4) {
            ForEach(["JPEG", "PNG", "GIF", "WebP", "SVG", "HEIC", "DNG"], id: \.self) { format in
                Text(format)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.tertiaryLabel)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.cardSurface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(Color.subtleBorder, lineWidth: 0.5)
                            )
                    )
            }
        }
    }
}
