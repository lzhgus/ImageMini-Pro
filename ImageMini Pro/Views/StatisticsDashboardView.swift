import SwiftUI
import AppKit

// MARK: - Sort State

private enum SortKey: String {
    case date, images, reduced, savings, runtime
}

private enum SortOrder {
    case ascending, descending

    var toggled: SortOrder {
        self == .ascending ? .descending : .ascending
    }
}

// MARK: - Dashboard View

struct StatisticsDashboardView: View {
    @ObservedObject var statistics: StatisticsTracker
    @State private var sortKey: SortKey = .date
    @State private var sortOrder: SortOrder = .descending
    @State private var hoveredSessionID: UUID?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                if statistics.totalFilesProcessed == 0 && statistics.sessions.isEmpty {
                    emptyState
                } else {
                    statsCards
                    sessionLogSection
                }
            }
            .padding(36)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.appBackground)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Overview")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.primary)

                Text("Statistics about your ImageMini Pro usage")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer()

            if statistics.totalFilesProcessed > 0 {
                Text("Since \(statistics.startDateText)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.tertiaryLabel)
                    .padding(.top, 8)
            }
        }
    }

    // MARK: - Stats Cards

    private var statsCards: some View {
        HStack(spacing: 12) {
            accentStatCard(
                icon: "arrow.down.circle.fill",
                value: formattedBytesSaved,
                label: "Total Savings",
                accent: .green
            )

            accentStatCard(
                icon: "photo.stack.fill",
                value: "\(statistics.totalFilesProcessed)",
                label: "Total Photos",
                accent: .blue
            )

            accentStatCard(
                icon: "checkmark.seal.fill",
                value: "\(statistics.totalFilesOptimized)",
                label: "Optimized",
                accent: .cyan
            )

            accentStatCard(
                icon: "gauge.with.needle.fill",
                value: formattedOptimizationRate,
                label: "Avg. Reduction",
                accent: .orange
            )
        }
    }

    private func accentStatCard(icon: String, value: String, label: String, accent: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(accent.opacity(0.7))

            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .contentTransition(.numericText())

            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(0.06), accent.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(accent.opacity(0.12), lineWidth: 0.5)
        )
    }

    // MARK: - Session Log

    private var sessionLogSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text("SESSION HISTORY")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .tracking(0.5)

                Text("\(statistics.sessions.count)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.tertiaryLabel)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(Color.cardSurface)
                    )

                Spacer()

                if !statistics.sessions.isEmpty {
                    Button(action: exportLog) {
                        HStack(spacing: 4) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 11, weight: .medium))
                            Text("Export")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(Color.cardSurface)
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.subtleBorder, lineWidth: 0.5)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if statistics.sessions.isEmpty {
                Text("No sessions recorded yet")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.tertiaryLabel)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 28)
            } else {
                sessionTable
            }
        }
    }

    // MARK: - Sortable Session Table

    private var sessionTable: some View {
        VStack(spacing: 0) {
            // Header row
            HStack(spacing: 0) {
                sortableHeader("Date", key: .date, width: 150, alignment: .leading)
                sortableHeader("Images", key: .images, width: 70)
                sortableHeader("Reduced", key: .reduced, width: 100)
                sortableHeader("Savings", key: .savings, width: 80)
                sortableHeader("Runtime", key: .runtime, width: 80)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.cardSurface)

            // Data rows
            ForEach(sortedSessions) { session in
                sessionRow(session)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.appBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.subtleBorder, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func sortableHeader(_ title: String, key: SortKey, width: CGFloat, alignment: Alignment = .center) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.9)) {
                if sortKey == key {
                    sortOrder = sortOrder.toggled
                } else {
                    sortKey = key
                    sortOrder = .descending
                }
            }
        } label: {
            HStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(sortKey == key ? Color.primary : Color.secondary)

                if sortKey == key {
                    Image(systemName: sortOrder == .descending ? "chevron.down" : "chevron.up")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.secondary)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: width, alignment: alignment)
        }
        .buttonStyle(.plain)
    }

    private func sessionRow(_ session: SessionRecord) -> some View {
        let isHovered = hoveredSessionID == session.id

        return HStack(spacing: 0) {
            Text(session.dateText)
                .frame(width: 150, alignment: .leading)

            Text("\(session.imageCount)")
                .frame(width: 70)

            Text(session.reducedText)
                .frame(width: 100)

            // Color-coded savings
            Text(session.savingsText)
                .foregroundStyle(savingsColor(for: session.savingsPercent))
                .frame(width: 80)

            Text(session.runtimeText)
                .frame(width: 80)
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(isHovered ? Color.cardSurface : Color.clear)
        .onHover { hovering in
            hoveredSessionID = hovering ? session.id : nil
        }
    }

    private func savingsColor(for percent: Double) -> Color {
        if percent >= 40 { return .green }
        if percent >= 20 { return .secondary }
        return Color.tertiaryLabel
    }

    // MARK: - Sorting Logic

    private var sortedSessions: [SessionRecord] {
        let sessions = statistics.sessions
        let ascending = sortOrder == .ascending

        return sessions.sorted { a, b in
            switch sortKey {
            case .date:
                return ascending ? a.date < b.date : a.date > b.date
            case .images:
                return ascending ? a.imageCount < b.imageCount : a.imageCount > b.imageCount
            case .reduced:
                return ascending ? a.totalSavedBytes < b.totalSavedBytes : a.totalSavedBytes > b.totalSavedBytes
            case .savings:
                return ascending ? a.savingsPercent < b.savingsPercent : a.savingsPercent > b.savingsPercent
            case .runtime:
                return ascending ? a.runtimeSeconds < b.runtimeSeconds : a.runtimeSeconds > b.runtimeSeconds
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 36, weight: .thin))
                .foregroundStyle(Color.quaternaryLabel)

            VStack(spacing: 4) {
                Text("No optimization data yet")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.tertiaryLabel)

                Text("Drop images to get started")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.quaternaryLabel)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    // MARK: - Actions

    private func exportLog() {
        let csv = statistics.exportSessionsCSV()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "ImageMini_Sessions.csv"
        if panel.runModal() == .OK, let url = panel.url {
            try? csv.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Computed Values

    private var formattedBytesSaved: String {
        ByteCountFormatter.string(fromByteCount: statistics.totalBytesSaved, countStyle: .file)
    }

    private var formattedOptimizationRate: String {
        guard statistics.totalFilesProcessed > 0 else { return "0%" }
        let rate = Double(statistics.totalFilesOptimized) / Double(statistics.totalFilesProcessed) * 100
        return String(format: "%.1f%%", rate)
    }
}
