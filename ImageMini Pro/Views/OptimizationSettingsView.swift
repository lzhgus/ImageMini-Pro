import AppKit
import Sparkle
import SwiftUI

/// Configuration page — two clear decisions: where files go + compression level.
/// All supported formats are always enabled. No unnecessary toggles.
struct OptimizationSettingsView: View {
    @ObservedObject var configuration: Configuration
    @ObservedObject var preferences: UserPreferences
    var updater: SPUUpdater

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                operationModeSection
                compressionPresetSection
                updatesSection
                supportedFormatsFooter
            }
            .padding(36)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.appBackground)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Configuration")
                .font(.system(size: 26, weight: .bold, design: .default))
                .foregroundStyle(.primary)

            Text("Choose where optimized files go and how hard to compress.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Operation Mode

    private var operationModeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Output")

            operationCard(
                icon: "arrow.triangle.2.circlepath",
                title: "Optimize originals",
                description: "Replace files in place. Originals moved to Trash for undo.",
                isSelected: configuration.operationMode == .optimizeOriginals
            ) {
                configuration.operationMode = .optimizeOriginals
                preferences.operationMode = .optimizeOriginals
            }

            if configuration.operationMode == .optimizeOriginals {
                Toggle("Warn me before replacing files", isOn: $preferences.warnBeforeReplacing)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 20)
                    .padding(.top, 2)
            }

            operationCard(
                icon: "folder.badge.plus",
                title: "Export to folder",
                description: "Save optimized copies to a separate folder.",
                isSelected: configuration.operationMode == .exportToFolder
            ) {
                configuration.operationMode = .exportToFolder
                preferences.operationMode = .exportToFolder
            }

            if configuration.operationMode == .exportToFolder {
                HStack(spacing: 8) {
                    Image(systemName: "folder")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.tertiaryLabel)
                    Text(displayExportPath)
                        .font(.system(size: 12))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Change") {
                        chooseExportFolder()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.leading, 20)
                .padding(.top, 2)
            }
        }
    }

    // MARK: - Compression Preset

    private var compressionPresetSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Compression")

            HStack(spacing: 10) {
                presetCard(
                    preset: .lossless,
                    icon: "hare",
                    title: "Lossless",
                    description: "Fast, no quality loss. Removes redundant data only."
                )

                presetCard(
                    preset: .balanced,
                    icon: "scalemass",
                    title: "Balanced",
                    description: "Recommended. Good compression with minimal visible quality loss."
                )

                presetCard(
                    preset: .maximum,
                    icon: "arrow.down.right.and.arrow.up.left",
                    title: "Maximum",
                    description: "Smallest files. Slower, more aggressive compression."
                )
            }
        }
    }

    // MARK: - Supported Formats Footer

    // MARK: - Updates

    private var updatesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Updates")

            VStack(alignment: .leading, spacing: 12) {
                Toggle("Automatically check for updates", isOn: Binding(
                    get: { updater.automaticallyChecksForUpdates },
                    set: { updater.automaticallyChecksForUpdates = $0 }
                ))
                .font(.system(size: 13))

                HStack {
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0")")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("Check for Updates...") {
                        updater.checkForUpdates()
                    }
                    .controlSize(.small)
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.cardSurface)
            )
        }
    }

    private var supportedFormatsFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle()
                .fill(Color.subtleBorder)
                .frame(height: 0.5)

            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.tertiaryLabel)

                Text("Supported formats:")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.tertiaryLabel)

                formatBadges
            }
        }
        .padding(.top, 4)
    }

    private var formatBadges: some View {
        HStack(spacing: 4) {
            ForEach(["JPEG", "PNG", "GIF", "WebP", "SVG", "HEIC", "DNG"], id: \.self) { format in
                Text(format)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.cardSurface)
                    )
            }
        }
    }

    // MARK: - Helpers

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .tracking(0.5)
    }

    private var displayExportPath: String {
        if preferences.exportPath.isEmpty {
            return "Not set — will prompt on first export"
        }
        return preferences.exportPath
    }

    private func chooseExportFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url {
            preferences.exportPath = url.path
            configuration.exportPath = url.path
            if let bookmark = try? url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ) {
                UserDefaults.standard.set(bookmark, forKey: "exportFolderBookmark")
            }
        }
    }

    // MARK: - Card Components

    private func operationCard(
        icon: String,
        title: String,
        description: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(isSelected ? Color.blue.opacity(0.15) : Color.cardSurface)
                        .frame(width: 32, height: 32)
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isSelected ? .blue : Color.tertiaryLabel)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.primary)
                    Text(description)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected ? .blue : Color.quaternaryLabel)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? Color.blue.opacity(0.06) : Color.cardSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        isSelected ? Color.blue.opacity(0.35) : Color.subtleBorder,
                        lineWidth: isSelected ? 1.5 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func presetCard(
        preset: CompressionPreset,
        icon: String,
        title: String,
        description: String
    ) -> some View {
        let isSelected = preferences.compressionPreset == preset

        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                preferences.compressionPreset = preset
            }
        } label: {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(isSelected ? .green : Color.tertiaryLabel)

                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)

                Text(description)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.green.opacity(0.06) : Color.cardSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        isSelected ? Color.green.opacity(0.45) : Color.subtleBorder,
                        lineWidth: isSelected ? 1.5 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
