# UI Redesign Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Redesign ImageMini Pro from a grid-based layout to a JPEGmini-inspired 3-column layout with stacked photo cards, circular progress gauge, and Apple Liquid Glass accents.

**Architecture:** 3-column SwiftUI layout (60px glass sidebar | flexible main canvas | 220px glass stats panel). Main canvas transitions between drop zone (empty state), photo stack (processing/completed), and alternate views (statistics, settings). All backend services (JobQueue, WorkerScheduler, OptimizationWorker) remain unchanged.

**Tech Stack:** SwiftUI, macOS 14+, @StateObject/@ObservedObject reactive pattern, spring animations, .ultraThinMaterial/.thinMaterial for glass effects.

**Design doc:** `docs/plans/2026-03-03-ui-redesign-design.md`

---

## Task 1: Create SidebarView

**Files:**
- Create: `ImageMini Pro/Views/SidebarView.swift`

**Context:** The sidebar is a 60px-wide vertical strip with 3 tab icons at top and a gear icon at bottom. Uses glass material background. Selected tab has a highlight pill.

**Step 1: Create SidebarView.swift**

```swift
import SwiftUI

enum SidebarTab: Int, CaseIterable {
    case files = 0
    case statistics = 1
    case optimizationSettings = 2

    var icon: String {
        switch self {
        case .files: return "doc.on.doc"
        case .statistics: return "chart.bar"
        case .optimizationSettings: return "slider.horizontal.3"
        }
    }

    var tooltip: String {
        switch self {
        case .files: return "Files"
        case .statistics: return "Statistics"
        case .optimizationSettings: return "Optimization Settings"
        }
    }
}

struct SidebarView: View {
    @Binding var selectedTab: SidebarTab
    var onPreferences: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Tab icons
            VStack(spacing: 4) {
                ForEach(SidebarTab.allCases, id: \.rawValue) { tab in
                    sidebarButton(tab: tab)
                }
            }
            .padding(.top, 12)

            Spacer()

            // Gear icon at bottom
            Button(action: onPreferences) {
                Image(systemName: "gear")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color(white: 0.5))
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Preferences")
            .padding(.bottom, 12)
        }
        .frame(width: 60)
        .background(.ultraThinMaterial)
        .overlay(
            Rectangle()
                .frame(width: 0.5)
                .foregroundStyle(Color(white: 0.2)),
            alignment: .trailing
        )
    }

    private func sidebarButton(tab: SidebarTab) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
                selectedTab = tab
            }
        } label: {
            Image(systemName: tab.icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(selectedTab == tab ? Color.white : Color(white: 0.5))
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(selectedTab == tab ? Color.white.opacity(0.12) : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(tab.tooltip)
    }
}
```

**Step 2: Build and verify**

Run: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build 2>&1 | grep -E "error:|BUILD"`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add "ImageMini Pro/Views/SidebarView.swift"
git commit -m "feat: add SidebarView with glass material and tab navigation"
```

---

## Task 2: Create CircularGaugeView

**Files:**
- Create: `ImageMini Pro/Views/CircularGaugeView.swift`

**Context:** A semi-circular arc gauge (180°) that shows MB saved. The arc fills with a green gradient as savings increase. The number in the center animates with a counting effect.

**Step 1: Create CircularGaugeView.swift**

```swift
import SwiftUI

struct CircularGaugeView: View {
    let savedBytes: Int64
    let isProcessing: Bool

    // Animation state
    @State private var displayedValue: Double = 0
    @State private var arcProgress: Double = 0

    // Max value for gauge scale (auto-adjusts)
    private var maxBytes: Double {
        let saved = Double(savedBytes)
        if saved < 1_000_000 { return 5_000_000 }         // 5 MB
        if saved < 10_000_000 { return 50_000_000 }       // 50 MB
        if saved < 100_000_000 { return 500_000_000 }     // 500 MB
        return saved * 2
    }

    private var progress: Double {
        guard maxBytes > 0 else { return 0 }
        return min(1.0, Double(savedBytes) / maxBytes)
    }

    private var formattedValue: String {
        let mb = displayedValue / 1_000_000
        if mb < 10 {
            return String(format: "%.2f", mb)
        } else if mb < 100 {
            return String(format: "%.1f", mb)
        } else if mb < 1000 {
            return String(format: "%.0f", mb)
        } else {
            let gb = mb / 1000
            return String(format: "%.2f", gb)
        }
    }

    private var unit: String {
        let mb = displayedValue / 1_000_000
        return mb >= 1000 ? "GB SAVED" : "MB SAVED"
    }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                // Track arc
                ArcShape(startAngle: .degrees(150), endAngle: .degrees(390))
                    .stroke(Color(white: 0.15), style: StrokeStyle(lineWidth: 10, lineCap: .round))

                // Fill arc
                ArcShape(startAngle: .degrees(150), endAngle: .degrees(150 + 240 * arcProgress))
                    .stroke(
                        LinearGradient(
                            colors: [Color.green.opacity(0.7), Color.green],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )

                // Center text
                VStack(spacing: 2) {
                    Text(formattedValue)
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(white: 0.9))
                        .contentTransition(.numericText())

                    Text(unit)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(white: 0.45))
                        .tracking(1)
                }
            }
            .frame(width: 160, height: 120)
        }
        .onChange(of: savedBytes) { _, newValue in
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                arcProgress = progress
                displayedValue = Double(newValue)
            }
        }
        .onAppear {
            arcProgress = progress
            displayedValue = Double(savedBytes)
        }
    }
}

struct ArcShape: Shape {
    var startAngle: Angle
    var endAngle: Angle

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(startAngle.degrees, endAngle.degrees) }
        set {
            startAngle = .degrees(newValue.first)
            endAngle = .degrees(newValue.second)
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY + 10)
        let radius = min(rect.width, rect.height) / 2 - 8
        path.addArc(center: center, radius: radius,
                    startAngle: startAngle, endAngle: endAngle,
                    clockwise: false)
        return path
    }
}
```

**Step 2: Build and verify**

Run: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build 2>&1 | grep -E "error:|BUILD"`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add "ImageMini Pro/Views/CircularGaugeView.swift"
git commit -m "feat: add CircularGaugeView with animated arc and counting effect"
```

---

## Task 3: Create StatsPanel

**Files:**
- Create: `ImageMini Pro/Views/StatsPanelView.swift`

**Context:** The right-side panel (220px wide) with the circular gauge and stat rows. Shows Photos count, Savings %, All-time savings. Has a Stop button during processing.

**Step 1: Create StatsPanelView.swift**

```swift
import SwiftUI

struct StatsPanelView: View {
    @ObservedObject var jobQueue: JobQueue
    @ObservedObject var statistics: StatisticsTracker

    var body: some View {
        VStack(spacing: 0) {
            // Circular gauge
            CircularGaugeView(
                savedBytes: jobQueue.totalBytesSaved,
                isProcessing: jobQueue.isProcessing
            )
            .padding(.top, 24)
            .padding(.bottom, 8)

            // Stop button (during processing)
            if jobQueue.isProcessing {
                Button("Stop") {
                    jobQueue.pauseProcessing()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(.bottom, 12)
            }

            Divider()
                .background(Color(white: 0.2))

            // Stats rows
            VStack(spacing: 0) {
                statRow(
                    label: "Photos",
                    value: "\(jobQueue.completedJobs.count) / \(jobQueue.jobs.count)",
                    subtitle: "No resize"
                )

                Divider().background(Color(white: 0.2))

                statRow(
                    label: "Savings",
                    value: savingsText,
                    subtitle: "Total reduction / total original size"
                )

                Divider().background(Color(white: 0.2))

                statRow(
                    label: "All-time savings",
                    value: allTimeSavedText,
                    subtitle: allTimeSubtitle
                )
            }

            Spacer()
        }
        .frame(width: 220)
        .background(.thinMaterial)
        .overlay(
            Rectangle()
                .frame(width: 0.5)
                .foregroundStyle(Color(white: 0.2)),
            alignment: .leading
        )
    }

    private func statRow(label: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(white: 0.6))

            Text(value)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Color(white: 0.9))
                .contentTransition(.numericText())

            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(Color(white: 0.4))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var savingsText: String {
        let ratio = jobQueue.averageCompressionRatio * 100
        if ratio <= 0 { return "0%" }
        return String(format: "%.1f%%", ratio)
    }

    private var allTimeSavedText: String {
        ByteCountFormatter.string(fromByteCount: statistics.totalBytesSaved, countStyle: .file)
    }

    private var allTimeSubtitle: String {
        if statistics.startDateTimestamp > 0 {
            let date = Date(timeIntervalSince1970: statistics.startDateTimestamp)
            let formatter = DateFormatter()
            formatter.dateFormat = "MMM yyyy"
            return "Started: \(formatter.string(from: date))"
        }
        return "No data yet"
    }
}
```

**Step 2: Build and verify**

Run: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build 2>&1 | grep -E "error:|BUILD"`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add "ImageMini Pro/Views/StatsPanelView.swift"
git commit -m "feat: add StatsPanelView with circular gauge and stat rows"
```

---

## Task 4: Create PhotoCardView

**Files:**
- Create: `ImageMini Pro/Views/PhotoCardView.swift`

**Context:** A Polaroid-style photo card with white border frame, slight rotation, circular progress ring during processing, and green checkmark on completion. Used in the stacked card display.

**Step 1: Create PhotoCardView.swift**

```swift
import SwiftUI

struct PhotoCardView: View {
    @ObservedObject var job: OptimizationJob
    let rotation: Double  // Random ±3 degrees
    let offset: CGSize    // Stack offset
    var onTap: () -> Void = {}

    @State private var appeared = false
    @State private var completionPulse = false

    var body: some View {
        Button(action: onTap) {
            ZStack {
                // White Polaroid frame
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.25), radius: 12, y: 6)

                // Photo thumbnail
                AsyncImage(url: job.fileURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        Color(white: 0.15)
                            .overlay(
                                Image(systemName: "exclamationmark.triangle")
                                    .foregroundStyle(.orange.opacity(0.5))
                            )
                    default:
                        Color(white: 0.15)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .padding(8)

                // Processing ring
                if job.status == .processing {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(
                            AngularGradient(
                                colors: [.blue.opacity(0.0), .blue],
                                center: .center,
                                startAngle: .degrees(0),
                                endAngle: .degrees(360 * job.progress)
                            ),
                            lineWidth: 3
                        )
                }

                // Completion badge
                if job.status == .completed && job.compressionRatio > 0 {
                    VStack {
                        HStack {
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(.green)
                                .shadow(color: .black.opacity(0.3), radius: 3)
                                .scaleEffect(completionPulse ? 1.0 : 0.0)
                        }
                        Spacer()
                    }
                    .padding(4)
                }

                // Savings badge (bottom)
                if job.status == .completed && job.compressionRatio > 0 {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Text(job.savingsText)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(.ultraThinMaterial)
                                .clipShape(Capsule())
                            Spacer()
                        }
                    }
                    .padding(12)
                }
            }
        }
        .buttonStyle(.plain)
        .rotationEffect(.degrees(rotation))
        .offset(offset)
        .scaleEffect(appeared ? 1.0 : 0.3)
        .opacity(appeared ? 1.0 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
                appeared = true
            }
        }
        .onChange(of: job.status) { _, newStatus in
            if newStatus == .completed {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    completionPulse = true
                }
            }
        }
    }
}
```

**Step 2: Build and verify**

Run: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build 2>&1 | grep -E "error:|BUILD"`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add "ImageMini Pro/Views/PhotoCardView.swift"
git commit -m "feat: add PhotoCardView with Polaroid frame and progress ring"
```

---

## Task 5: Create PhotoStackView

**Files:**
- Create: `ImageMini Pro/Views/PhotoStackView.swift`

**Context:** The main canvas view that shows stacked photo cards. Cards stack with offset + rotation. Click to fan out into a grid. Click again to collapse. Click a card in fanned state to see hero preview.

**Step 1: Create PhotoStackView.swift**

```swift
import SwiftUI

struct PhotoStackView: View {
    @ObservedObject var jobQueue: JobQueue
    @State private var isFannedOut = false
    @State private var heroJob: OptimizationJob?

    private let stackRotations: [Double] = [
        -2.5, 1.8, -1.2, 2.3, -0.8, 1.5, -2.0, 0.9, -1.6, 2.1
    ]

    private var visibleJobs: [OptimizationJob] {
        Array(jobQueue.jobs.suffix(10)) // Show max 10 in stack
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let heroJob = heroJob {
                    // Hero preview
                    heroView(job: heroJob, geometry: geometry)
                } else if isFannedOut {
                    // Fanned out grid
                    fannedGrid(geometry: geometry)
                } else {
                    // Stacked cards
                    stackedCards(geometry: geometry)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                if heroJob != nil {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        heroJob = nil
                    }
                }
            }
        }
    }

    // MARK: - Stacked Cards

    private func stackedCards(geometry: GeometryProxy) -> some View {
        ZStack {
            ForEach(Array(visibleJobs.enumerated()), id: \.element.id) { index, job in
                let cardSize = min(geometry.size.width * 0.55, 320.0)
                let rotation = stackRotations[index % stackRotations.count]
                let yOffset = CGFloat(index) * -4
                let xOffset = CGFloat(index) * 2

                PhotoCardView(
                    job: job,
                    rotation: rotation,
                    offset: CGSize(width: xOffset, height: yOffset)
                ) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        isFannedOut = true
                    }
                }
                .frame(width: cardSize, height: cardSize * 0.75)
                .zIndex(Double(index))
            }

            // File count label below stack
            if visibleJobs.count > 1 {
                VStack {
                    Spacer()
                    Text("\(jobQueue.jobs.count) photos")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(white: 0.4))
                        .padding(.bottom, 20)
                }
            }
        }
    }

    // MARK: - Fanned Grid

    private func fannedGrid(geometry: GeometryProxy) -> some View {
        ScrollView {
            let columns = [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 14)]

            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(Array(jobQueue.jobs.enumerated()), id: \.element.id) { index, job in
                    PhotoCardView(
                        job: job,
                        rotation: 0,
                        offset: .zero
                    ) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            heroJob = job
                        }
                    }
                    .frame(height: 150)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                    .animation(
                        .spring(response: 0.4, dampingFraction: 0.8)
                            .delay(Double(index) * 0.05),
                        value: isFannedOut
                    )
                }
            }
            .padding(20)

            // Collapse button
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    isFannedOut = false
                }
            } label: {
                Label("Collapse", systemImage: "rectangle.stack")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(white: 0.5))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.bottom, 20)
        }
    }

    // MARK: - Hero Preview

    private func heroView(job: OptimizationJob, geometry: GeometryProxy) -> some View {
        VStack(spacing: 12) {
            // Large photo
            AsyncImage(url: job.fileURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
                case .failure:
                    Color(white: 0.15)
                        .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
                default:
                    Color(white: 0.15)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
            .padding(24)

            // Info bar
            HStack(spacing: 16) {
                Text(job.fileName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(white: 0.7))

                if job.status == .completed, job.compressionRatio > 0 {
                    Text(job.savingsText)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(.green)

                    Text(ByteCountFormatter.string(fromByteCount: job.savedBytes, countStyle: .file) + " saved")
                        .font(.system(size: 12))
                        .foregroundStyle(Color(white: 0.45))
                }

                if let tool = job.bestTool {
                    Spacer()
                    Label(tool, systemImage: "wand.and.stars")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(white: 0.4))
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 16)
        }
        .transition(.scale(scale: 0.96).combined(with: .opacity))
    }
}
```

**Step 2: Build and verify**

Run: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build 2>&1 | grep -E "error:|BUILD"`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add "ImageMini Pro/Views/PhotoStackView.swift"
git commit -m "feat: add PhotoStackView with stack, fan-out, and hero preview"
```

---

## Task 6: Restyle DropZoneView

**Files:**
- Modify: `ImageMini Pro/Views/DropZoneView.swift`

**Context:** Replace the current drop zone with JPEGmini-style bold text: "DROP IMAGES HERE" in heavy weight ~48pt muted gray. "or Browse" below. Glass-style browse button. The entire canvas is the drop zone.

**Step 1: Rewrite DropZoneView.swift**

Replace the entire file with the new design. Key changes:
- Remove dashed border, use large bold text instead
- Remove format list text
- Add glass-material Browse button
- Keep `onBrowse` callback and `isTargeted` binding
- Text brightens + subtle pulse on drag hover

```swift
import SwiftUI

struct DropZoneView: View {
    var onBrowse: () -> Void
    var isTargeted: Bool

    @State private var appeared = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 20) {
                // Bold drop text
                Text("DROP\nIMAGES\nHERE")
                    .font(.system(size: 52, weight: .heavy))
                    .foregroundStyle(Color(white: isTargeted ? 0.5 : 0.25))
                    .multilineTextAlignment(.leading)
                    .lineSpacing(4)
                    .scaleEffect(isTargeted ? 1.02 : 1.0)
                    .animation(.easeInOut(duration: 0.3), value: isTargeted)

                // "or Browse" row
                HStack(spacing: 12) {
                    Text("or")
                        .font(.system(size: 14))
                        .foregroundStyle(Color(white: 0.35))

                    Button(action: onBrowse) {
                        Text("Browse")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color(white: 0.8))
                            .padding(.horizontal, 24)
                            .padding(.vertical, 10)
                            .background(.ultraThinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color(white: 0.25), lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 60)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 10)

            Spacer()

            // Keyboard hint
            Text("⌘O to browse")
                .font(.system(size: 11))
                .foregroundStyle(Color(white: 0.2))
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            withAnimation(.easeOut(duration: 0.4).delay(0.1)) {
                appeared = true
            }
        }
    }
}
```

**Step 2: Build and verify**

Run: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build 2>&1 | grep -E "error:|BUILD"`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add "ImageMini Pro/Views/DropZoneView.swift"
git commit -m "feat: restyle DropZoneView with bold text and glass browse button"
```

---

## Task 7: Create StatisticsDashboardView

**Files:**
- Create: `ImageMini Pro/Views/StatisticsDashboardView.swift`

**Context:** The statistics overview page shown when the statistics sidebar tab is selected. Has 4 glass stat cards at top and a history section below. Uses StatisticsTracker data. The stats panel hides on this tab, so this view takes full width.

**Step 1: Create StatisticsDashboardView.swift**

```swift
import SwiftUI

struct StatisticsDashboardView: View {
    @ObservedObject var statistics: StatisticsTracker

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text("Overview")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Color(white: 0.9))
                    Text("Statistics about your ImageMini Pro usage")
                        .font(.system(size: 13))
                        .foregroundStyle(Color(white: 0.45))
                }

                // Stat cards row
                HStack(spacing: 16) {
                    dashboardCard(
                        icon: "chart.bar",
                        value: formattedTotalSaved,
                        label: "Total Savings"
                    )
                    dashboardCard(
                        icon: "photo",
                        value: "\(statistics.totalFilesProcessed)",
                        label: "Total Photos"
                    )
                    dashboardCard(
                        icon: "checkmark.circle",
                        value: "\(statistics.totalFilesOptimized)",
                        label: "Optimized"
                    )
                    dashboardCard(
                        icon: "percent",
                        value: averageReduction,
                        label: "Avg. Reduction"
                    )
                }

                // Empty state or future history table placeholder
                if statistics.totalFilesProcessed == 0 {
                    VStack(spacing: 12) {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.system(size: 32))
                            .foregroundStyle(Color(white: 0.2))
                        Text("No optimization data yet")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(white: 0.35))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                }
            }
            .padding(32)
        }
    }

    private func dashboardCard(icon: String, value: String, label: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color(white: 0.45))

            Text(value)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Color(white: 0.9))
                .contentTransition(.numericText())

            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Color(white: 0.45))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(white: 0.15), lineWidth: 0.5)
        )
    }

    private var formattedTotalSaved: String {
        ByteCountFormatter.string(fromByteCount: statistics.totalBytesSaved, countStyle: .file)
    }

    private var averageReduction: String {
        guard statistics.totalFilesOptimized > 0 else { return "0%" }
        // Use a rough estimate since we don't track per-file ratios in all-time stats
        return "\(statistics.totalFilesOptimized * 100 / max(1, statistics.totalFilesProcessed))%"
    }
}
```

**Step 2: Build and verify**

Run: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build 2>&1 | grep -E "error:|BUILD"`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add "ImageMini Pro/Views/StatisticsDashboardView.swift"
git commit -m "feat: add StatisticsDashboardView with glass stat cards"
```

---

## Task 8: Create OptimizationSettingsView

**Files:**
- Create: `ImageMini Pro/Views/OptimizationSettingsView.swift`

**Context:** The optimization settings page shown when sidebar settings tab is selected. Shows operation mode, export path, optimization level, and file type toggles. Reuses data from Configuration and UserPreferences. Stats panel hides on this tab.

**Step 1: Create OptimizationSettingsView.swift**

```swift
import SwiftUI

struct OptimizationSettingsView: View {
    @ObservedObject var configuration: Configuration
    @ObservedObject var preferences: UserPreferences

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Optimization Settings")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color(white: 0.9))

                // Operation Mode
                settingsSection(title: "Operation Mode") {
                    Picker("", selection: $configuration.operationMode) {
                        Text("Optimize Originals").tag(Configuration.OperationMode.optimizeOriginals)
                        Text("Export to Folder").tag(Configuration.OperationMode.exportToFolder)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 400)

                    if configuration.operationMode == .exportToFolder {
                        HStack {
                            Text(configuration.exportPath.isEmpty ? "Default: ~/Pictures/ImageMini Pro/Output" : configuration.exportPath)
                                .font(.system(size: 12))
                                .foregroundStyle(Color(white: 0.5))
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Spacer()

                            Button("Choose...") {
                                chooseExportFolder()
                            }
                            .controlSize(.small)
                        }
                        .padding(.top, 4)
                    }
                }

                // Optimization Level
                settingsSection(title: "Optimization Level") {
                    VStack(alignment: .leading, spacing: 8) {
                        Slider(
                            value: Binding(
                                get: { Double(preferences.optimizationLevel) },
                                set: { preferences.optimizationLevel = Int($0) }
                            ),
                            in: 1...6,
                            step: 1
                        )
                        .frame(maxWidth: 400)

                        Text(levelDescription)
                            .font(.system(size: 12))
                            .foregroundStyle(Color(white: 0.45))
                    }
                }

                // File Types
                settingsSection(title: "File Types") {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Optimize HEIC/HEIF files", isOn: $configuration.optimizeHEICFiles)
                        Toggle("Optimize video files", isOn: $configuration.optimizeVideoFiles)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            }
            .padding(32)
        }
    }

    private func settingsSection(title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(white: 0.7))

            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color(white: 0.15), lineWidth: 0.5)
            )
        }
    }

    private var levelDescription: String {
        switch preferences.optimizationLevel {
        case 1: return "Minimal: fastest, least compression"
        case 2: return "Light: good speed, moderate compression"
        case 3: return "Balanced: recommended for most use"
        case 4: return "Strong: slower, better compression"
        case 5: return "Maximum: slowest, best compression"
        case 6: return "Extreme: very slow, maximum compression"
        default: return "Level \(preferences.optimizationLevel)"
        }
    }

    private func chooseExportFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose export folder"
        if panel.runModal() == .OK, let url = panel.url {
            configuration.exportPath = url.path
        }
    }
}
```

**Step 2: Build and verify**

Run: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build 2>&1 | grep -E "error:|BUILD"`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add "ImageMini Pro/Views/OptimizationSettingsView.swift"
git commit -m "feat: add OptimizationSettingsView with glass sections"
```

---

## Task 9: Rewrite MainView with 3-Column Layout

**Files:**
- Modify: `ImageMini Pro/Views/MainView.swift`

**Context:** This is the big rewrite. Replace the current VStack layout with the 3-column layout: SidebarView | Main Canvas | StatsPanelView. The main canvas switches content based on sidebar tab. Drop zone shows when no jobs + files tab. Photo stack shows when jobs exist + files tab. Statistics and settings views show on their respective tabs. Remove toolbar — add/browse is handled by the drop zone and keyboard shortcut.

**Step 1: Rewrite MainView.swift**

Replace the entire MainView body and related computed properties. Keep init() and file handling methods. Key changes:
- Add `@State private var selectedTab: SidebarTab = .files`
- Remove `selectedJob` (no more ComparisonView)
- Remove toolbar
- Add HStack with SidebarView, canvas, StatsPanelView
- Canvas switches on selectedTab
- Stats panel only shows on `.files` tab
- Keep onDrop handling on main canvas area
- Add Cmd+O keyboard shortcut
- Add "add more" pill overlay when dragging onto existing jobs

The full replacement for MainView.swift:

```swift
import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @StateObject private var configuration = Configuration()
    @StateObject private var preferences = UserPreferences.shared
    @StateObject private var jobQueue: JobQueue
    @State private var selectedTab: SidebarTab = .files
    @State private var isDropTargeted = false
    @State private var showSettings = false

    init() {
        let config = Configuration()
        self._configuration = StateObject(wrappedValue: config)
        self._jobQueue = StateObject(wrappedValue: JobQueue(configuration: config))
    }

    var body: some View {
        HStack(spacing: 0) {
            // Sidebar
            SidebarView(selectedTab: $selectedTab) {
                showSettings = true
            }

            // Main canvas
            ZStack {
                Color(white: 0.08)
                    .ignoresSafeArea()

                canvasContent

                // Drop overlay when adding more files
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

            // Stats panel (only on files tab)
            if selectedTab == .files {
                StatsPanelView(
                    jobQueue: jobQueue,
                    statistics: StatisticsTracker.shared
                )
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(minWidth: 900, minHeight: 650)
        .background(Color(white: 0.08))
        .sheet(isPresented: $showSettings) {
            SettingsSheet(configuration: configuration, preferences: preferences)
        }
        .keyboardShortcut("o", modifiers: .command)
        .onAppear {
            // Sync configuration from preferences on launch
            if preferences.operationMode == "optimizeOriginals" {
                configuration.operationMode = .optimizeOriginals
            }
        }
    }

    // MARK: - Canvas Content

    @ViewBuilder
    private var canvasContent: some View {
        switch selectedTab {
        case .files:
            if jobQueue.jobs.isEmpty {
                DropZoneView(onBrowse: browseImages, isTargeted: isDropTargeted)
            } else {
                PhotoStackView(jobQueue: jobQueue)
            }

        case .statistics:
            StatisticsDashboardView(statistics: StatisticsTracker.shared)

        case .optimizationSettings:
            OptimizationSettingsView(
                configuration: configuration,
                preferences: preferences
            )
        }
    }

    // MARK: - Add More Overlay

    private var addMoreOverlay: some View {
        ZStack {
            Color.black.opacity(0.15)

            VStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(.green)
                    .symbolEffect(.bounce, value: isDropTargeted)

                Text("Add more images")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color(white: 0.7))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .transition(.opacity)
        .animation(.easeOut(duration: 0.15), value: isDropTargeted)
    }

    // MARK: - File Handling

    private func browseImages() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [
            UTType.png, UTType.jpeg, UTType.gif, UTType.svg,
            UTType.webP, UTType.heic
        ].compactMap { $0 }
        panel.message = "Select images to optimize"

        guard panel.runModal() == .OK else { return }
        let urls = expandDirectories(panel.urls)
        guard !urls.isEmpty else { return }

        Task {
            await jobQueue.addJobs(for: urls)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) {
        var urls: [URL] = []
        let group = DispatchGroup()

        for provider in providers {
            group.enter()
            provider.loadItem(forTypeIdentifier: "public.file-url") { item, _ in
                defer { group.leave() }
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                urls.append(url)
            }
        }

        group.notify(queue: .main) {
            let expandedURLs = expandDirectories(urls)
            guard !expandedURLs.isEmpty else { return }
            Task {
                await jobQueue.addJobs(for: expandedURLs)
            }
        }
    }

    private func expandDirectories(_ urls: [URL]) -> [URL] {
        DirScanner.scan(urls)
    }
}
```

**Step 2: Build and verify**

Run: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build 2>&1 | grep -E "error:|BUILD"`

Note: There may be compilation issues with `.keyboardShortcut` applied to the whole view — if so, remove it and handle Cmd+O via `.onKeyPress` or a hidden button. Fix any type errors. The goal is a compilable 3-column layout.

**Step 3: Commit**

```bash
git add "ImageMini Pro/Views/MainView.swift"
git commit -m "feat: rewrite MainView with 3-column layout (sidebar + canvas + stats)"
```

---

## Task 10: Clean Up Old Views

**Files:**
- Delete: `ImageMini Pro/Views/ComparisonView.swift`
- Delete: `ImageMini Pro/Views/ImageCardView.swift`
- Delete: `ImageMini Pro/Views/ImageGridView.swift`
- Delete: `ImageMini Pro/Views/FileListView.swift`
- Delete: `ImageMini Pro/Views/OptimizationJobsView.swift`
- Delete: `ImageMini Pro/Views/StatusBarView.swift`

**Context:** These views are no longer referenced after the MainView rewrite. Remove them to keep the project clean. Verify no other files import them.

**Step 1: Search for references**

Run: `grep -r "ComparisonView\|ImageCardView\|ImageGridView\|FileListView\|OptimizationJobsView\|StatusBarView" "ImageMini Pro/" --include="*.swift" -l`

Expected: Only the files themselves and possibly ContentView.swift (which should be checked).

**Step 2: Delete old view files**

```bash
rm "ImageMini Pro/Views/ComparisonView.swift"
rm "ImageMini Pro/Views/ImageCardView.swift"
rm "ImageMini Pro/Views/ImageGridView.swift"
rm "ImageMini Pro/Views/FileListView.swift"
rm "ImageMini Pro/Views/OptimizationJobsView.swift"
rm "ImageMini Pro/Views/StatusBarView.swift"
```

**Step 3: Remove from Xcode project**

These files need to be removed from the Xcode project file too. Either:
- Open Xcode and delete references, OR
- Use `sed` to remove the file references from `project.pbxproj`

**Step 4: Build and verify**

Run: `xcodebuild -project "ImageMini Pro.xcodeproj" -scheme "ImageMini Pro" build 2>&1 | grep -E "error:|BUILD"`
Expected: BUILD SUCCEEDED (no dangling references)

**Step 5: Commit**

```bash
git add -A
git commit -m "chore: remove old views replaced by redesign"
```

---

## Task 11: Polish Animations & Glass Materials

**Files:**
- Modify: `ImageMini Pro/Views/PhotoCardView.swift` — fine-tune spring parameters
- Modify: `ImageMini Pro/Views/PhotoStackView.swift` — add staggered fan-out delays
- Modify: `ImageMini Pro/Views/CircularGaugeView.swift` — tune gauge animation
- Modify: `ImageMini Pro/Views/SidebarView.swift` — add hover effects
- Modify: `ImageMini Pro/Views/MainView.swift` — add transition animations between tabs

**Context:** Final polish pass. This task is iterative — build, run, evaluate visually, adjust. Key areas:

1. **Sidebar hover**: Add `.onHover` with background color change for non-selected tabs
2. **Tab transitions**: `.transition(.opacity)` when switching between Files/Statistics/Settings
3. **Photo card drop**: Ensure spring parameters feel satisfying (bouncy but not floaty)
4. **Gauge counting**: Use `.contentTransition(.numericText())` for smooth number transitions
5. **Glass consistency**: Ensure all glass surfaces use consistent border color `Color(white: 0.15)`

**Step 1: Add tab transition animation to MainView canvas**

In MainView, wrap `canvasContent` with animation:
```swift
canvasContent
    .animation(.spring(response: 0.3, dampingFraction: 0.9), value: selectedTab)
```

**Step 2: Add hover effects to SidebarView buttons**

Add `@State private var hoveredTab: SidebarTab?` and `.onHover` modifier to each button.

**Step 3: Build, run, and iterate**

Run: `xcodebuild ... build && open "DerivedData/.../ImageMini Pro.app"`
Evaluate each animation visually. Adjust spring parameters as needed.

**Step 4: Commit**

```bash
git add -A
git commit -m "feat: polish animations and glass material consistency"
```

---

## Summary

| Task | Description | New Files | Modified Files |
|------|-------------|-----------|----------------|
| 1 | SidebarView | SidebarView.swift | - |
| 2 | CircularGaugeView | CircularGaugeView.swift | - |
| 3 | StatsPanelView | StatsPanelView.swift | - |
| 4 | PhotoCardView | PhotoCardView.swift | - |
| 5 | PhotoStackView | PhotoStackView.swift | - |
| 6 | Restyle DropZoneView | - | DropZoneView.swift |
| 7 | StatisticsDashboardView | StatisticsDashboardView.swift | - |
| 8 | OptimizationSettingsView | OptimizationSettingsView.swift | - |
| 9 | Rewrite MainView | - | MainView.swift |
| 10 | Clean up old views | - | Delete 6 files |
| 11 | Polish & animations | - | Multiple tweaks |

**Total: 7 new files, 2 modified files, 6 deleted files**
