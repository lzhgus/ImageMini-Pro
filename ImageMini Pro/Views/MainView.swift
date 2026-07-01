import Sparkle
import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct MainView: View {
    var updater: SPUUpdater
    @StateObject private var configuration = Configuration()
    @StateObject private var preferences = UserPreferences.shared
    @StateObject private var jobQueue: JobQueue
    @State private var selectedTab: SidebarTab = .files
    @State private var isDropTargeted = false

    init(updater: SPUUpdater) {
        self.updater = updater
        let config = Configuration()
        self._configuration = StateObject(wrappedValue: config)
        self._jobQueue = StateObject(wrappedValue: JobQueue(configuration: config))
    }

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(selectedTab: $selectedTab)

            ZStack {
                Color.appBackground.ignoresSafeArea()
                canvasContent
                    .animation(.spring(response: 0.3, dampingFraction: 0.9), value: selectedTab)

                // Add-more overlay when dragging onto existing jobs on files tab
                if isDropTargeted && !jobQueue.jobs.isEmpty && selectedTab == .files {
                    addMoreOverlay
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                selectedTab = .files
                handleDrop(providers: providers)
                return true
            }

            if selectedTab == .files {
                StatsPanelView(jobQueue: jobQueue, statistics: StatisticsTracker.shared)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.9), value: selectedTab)
        .frame(minWidth: 900, minHeight: 650)
        .background(Color.appBackground)
        .background {
            // Global Cmd+O keyboard shortcut for browsing images
            Button("") { browseImages() }
                .keyboardShortcut("o")
                .hidden()
        }
    }

    // MARK: - Canvas Content

    @ViewBuilder
    private var canvasContent: some View {
        switch selectedTab {
        case .files:
            if jobQueue.jobs.isEmpty {
                DropZoneView(onBrowse: browseImages, isTargeted: isDropTargeted)
                    .transition(.opacity)
            } else {
                PhotoStackView(jobQueue: jobQueue)
                    .transition(.opacity)
            }
        case .statistics:
            StatisticsDashboardView(statistics: StatisticsTracker.shared)
                .transition(.opacity)
        case .optimizationSettings:
            OptimizationSettingsView(configuration: configuration, preferences: preferences, updater: updater)
                .transition(.opacity)
        }
    }

    // MARK: - Add More Overlay

    private var addMoreOverlay: some View {
        ZStack {
            Color.black.opacity(0.15)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(.green)
                    .symbolEffect(.bounce, value: isDropTargeted)

                Text("Add more images")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
            }
            .padding(28)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .transition(.opacity)
        .animation(.easeOut(duration: 0.15), value: isDropTargeted)
    }

    // MARK: - File Actions

    private func browseImages() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.allowedContentTypes = supportedContentTypes

        if panel.runModal() == .OK {
            let urls = expandDirectories(panel.urls)
            startProcessing(urls)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) {
        for provider in providers {
            provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, _ in
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    DispatchQueue.main.async { [self] in
                        let urls = expandDirectories([url])
                        startProcessing(urls)
                    }
                }
            }
        }
    }

    /// Ensure export folder is selected and sandbox-accessible before processing.
    /// Shows a warning alert when replacing originals if the preference is enabled.
    private func startProcessing(_ urls: [URL]) {
        // Warn before replacing originals (if enabled)
        if configuration.operationMode == .optimizeOriginals && preferences.warnBeforeReplacing {
            let fileCount = urls.count
            let alert = NSAlert()
            alert.messageText = "Replace original files?"
            alert.informativeText = "\(fileCount) image\(fileCount == 1 ? "" : "s") will be optimized in place. Originals are moved to Trash so you can undo if needed."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Optimize")
            alert.addButton(withTitle: "Cancel")
            let response = alert.runModal()
            if response != .alertFirstButtonReturn {
                return // User cancelled
            }
        }

        if configuration.operationMode == .exportToFolder {
            // Try restoring bookmark-based sandbox access for stored path
            let hasAccess = restoreBookmarkAccess()

            if !hasAccess {
                // No valid bookmark — must prompt user for folder selection
                // This handles both empty path AND stale/missing bookmarks
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true
                panel.canChooseFiles = false
                panel.canCreateDirectories = true
                panel.message = "Choose where to save optimized images"
                panel.prompt = "Select Export Folder"

                if panel.runModal() == .OK, let url = panel.url {
                    preferences.exportPath = url.path
                    configuration.exportPath = url.path
                    saveBookmark(for: url)
                } else {
                    return // User cancelled — don't process
                }
            }
        }

        Task {
            await jobQueue.addJobs(for: urls)
        }
    }

    // MARK: - Security-Scoped Bookmarks (Sandbox)

    private func saveBookmark(for url: URL) {
        do {
            let bookmark = try url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(bookmark, forKey: "exportFolderBookmark")
        } catch {
            print("Failed to save bookmark: \(error)")
        }
    }

    /// Attempt to restore sandbox access from saved bookmark.
    /// Returns true if access was successfully restored, false otherwise.
    @discardableResult
    private func restoreBookmarkAccess() -> Bool {
        guard let bookmarkData = UserDefaults.standard.data(forKey: "exportFolderBookmark") else {
            return false
        }
        do {
            var isStale = false
            let url = try URL(
                resolvingBookmarkData: bookmarkData,
                options: .withSecurityScope,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            if isStale {
                saveBookmark(for: url)
            }
            let accessed = url.startAccessingSecurityScopedResource()
            if accessed {
                // Sync the resolved path back in case it changed
                preferences.exportPath = url.path
                configuration.exportPath = url.path
            }
            return accessed
        } catch {
            print("Failed to restore bookmark: \(error)")
            return false
        }
    }

    private func expandDirectories(_ urls: [URL]) -> [URL] {
        DirScanner.scan(urls)
    }

    private var supportedContentTypes: [UTType] {
        var types: [UTType] = [.png, .jpeg, .gif, .svg, .webP, .heic]
        if let dngType = UTType("com.adobe.raw-image") {
            types.append(dngType)
        }
        return types
    }
}
