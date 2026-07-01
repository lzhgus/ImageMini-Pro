import SwiftUI

/// Right-side statistics panel with circular gauge and live batch stats.
struct StatsPanelView: View {
    @ObservedObject var jobQueue: JobQueue
    @ObservedObject var statistics: StatisticsTracker

    var body: some View {
        VStack(spacing: 0) {
            gaugeSection

            if jobQueue.isProcessing {
                stopButton
            }

            statRows

            Spacer()

            allTimeBadge
        }
        .frame(width: 210)
        .background(Color.appBackground)
        .overlay(
            Rectangle()
                .frame(width: 0.5)
                .foregroundStyle(Color.subtleBorder),
            alignment: .leading
        )
    }

    // MARK: - Gauge Section

    private var gaugeSection: some View {
        CircularGaugeView(
            savedBytes: jobQueue.totalBytesSaved,
            progress: batchProgress,
            isProcessing: jobQueue.isProcessing
        )
        .padding(.top, 24)
        .padding(.bottom, 12)
    }

    private var batchProgress: Double {
        guard !jobQueue.jobs.isEmpty else { return 0 }
        let finished = jobQueue.completedJobs.count + jobQueue.failedJobs.count
        return Double(finished) / Double(jobQueue.jobs.count)
    }

    // MARK: - Stop Button

    private var stopButton: some View {
        Button(action: { jobQueue.pauseProcessing() }) {
            HStack(spacing: 5) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 8))
                Text("Stop")
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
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
        .padding(.bottom, 10)
    }

    // MARK: - Stat Rows

    private var statRows: some View {
        VStack(spacing: 0) {
            panelDivider

            photosRow

            panelDivider

            savingsRow
        }
    }

    // MARK: - Photos Row

    private var photosRow: some View {
        let processed = jobQueue.completedJobs.count + jobQueue.failedJobs.count
        let failed = jobQueue.failedJobs.count
        let total = jobQueue.jobs.count

        return VStack(alignment: .leading, spacing: 6) {
            Text("PHOTOS")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.tertiaryLabel)
                .tracking(0.5)

            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("\(processed)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())

                Text(" / \(total)")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.tertiaryLabel)
            }

            if failed > 0 {
                Text("\(failed) failed")
                    .font(.system(size: 11))
                    .foregroundStyle(.red.opacity(0.7))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    // MARK: - Savings Row

    private var savingsRow: some View {
        let averagePercent = jobQueue.averageCompressionRatio * 100

        return VStack(alignment: .leading, spacing: 6) {
            Text("SAVINGS")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.tertiaryLabel)
                .tracking(0.5)

            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(String(format: "%.1f", averagePercent))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(averagePercent > 0 ? .green : .primary)
                    .contentTransition(.numericText())

                Text("%")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(averagePercent > 0 ? .green.opacity(0.7) : Color.tertiaryLabel)
            }

            Text(savingsSubtitle)
                .font(.system(size: 11))
                .foregroundStyle(Color.tertiaryLabel)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private var savingsSubtitle: String {
        let totalReduction = ByteCountFormatter.string(
            fromByteCount: jobQueue.totalBytesSaved,
            countStyle: .file
        )
        let totalOriginal = ByteCountFormatter.string(
            fromByteCount: totalOriginalSize,
            countStyle: .file
        )
        return "\(totalReduction) / \(totalOriginal)"
    }

    private var totalOriginalSize: Int64 {
        jobQueue.completedJobs.reduce(Int64(0)) { $0 + $1.originalSize }
    }

    // MARK: - All-Time Badge

    private var allTimeBadge: some View {
        VStack(spacing: 0) {
            panelDivider

            VStack(alignment: .leading, spacing: 4) {
                Text("ALL-TIME")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.tertiaryLabel)
                    .tracking(0.5)

                Text(statistics.totalBytesSavedText)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())

                Text("Since \(statistics.startDateText)")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.quaternaryLabel)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
    }

    // MARK: - Divider

    private var panelDivider: some View {
        Rectangle()
            .fill(Color.subtleBorder)
            .frame(height: 0.5)
    }
}
