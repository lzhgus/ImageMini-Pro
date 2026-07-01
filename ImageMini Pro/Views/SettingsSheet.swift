import SwiftUI
import AppKit

/// Simplified settings sheet — mirrors the sidebar Optimization Settings page.
/// Accessible via the gear icon at the bottom of the sidebar.
struct SettingsSheet: View {
    @ObservedObject var configuration: Configuration
    @ObservedObject var preferences: UserPreferences
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Settings")
                    .font(.title2.weight(.semibold))
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()

            Divider()

            // Content
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    operationModeSection
                    presetSection
                }
                .padding()
            }
        }
        .frame(width: 480, height: 420)
    }

    // MARK: - Operation Mode

    private var operationModeSection: some View {
        sectionCard("Operation Mode") {
            Picker("Mode", selection: $configuration.operationMode) {
                Text("Optimize originals").tag(Configuration.OperationMode.optimizeOriginals)
                Text("Export to folder").tag(Configuration.OperationMode.exportToFolder)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: configuration.operationMode) { _, newValue in
                preferences.operationMode = newValue
            }

            if configuration.operationMode == .optimizeOriginals {
                Toggle("Warn before replacing originals", isOn: $preferences.warnBeforeReplacing)
            }

            if configuration.operationMode == .exportToFolder {
                HStack {
                    Text("Export path:")
                        .foregroundStyle(.secondary)
                    Text(preferences.exportPath.isEmpty ? "Not set" : preferences.exportPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Choose...") { chooseExportPath() }
                }
            }
        }
    }

    // MARK: - Preset

    private var presetSection: some View {
        sectionCard("Compression") {
            Picker("Preset", selection: $preferences.compressionPresetRaw) {
                Text("Lossless").tag("lossless")
                Text("Balanced").tag("balanced")
                Text("Maximum").tag("maximum")
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(presetDescription)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var presetDescription: String {
        switch preferences.compressionPreset {
        case .lossless:
            return "Fast, no quality loss. Removes redundant data only."
        case .balanced:
            return "Recommended. Good compression with minimal visible quality loss."
        case .maximum:
            return "Smallest files. Slower, more aggressive compression."
        }
    }

    // MARK: - Helpers

    private func sectionCard<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
            content()
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(8)
    }

    private func chooseExportPath() {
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
}
