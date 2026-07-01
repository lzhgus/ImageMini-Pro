import SwiftUI

// MARK: - ArcShape

/// A shape that draws an arc between two angles, with animatable endpoints.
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
        let center = CGPoint(x: rect.midX, y: rect.midY + 10)
        let radius = min(rect.width, rect.height) / 2 - 8

        var path = Path()
        path.addArc(
            center: center,
            radius: radius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: false
        )
        return path
    }
}

// MARK: - CircularGaugeView

/// Semi-circular arc gauge (~240 degrees) showing batch completion progress
/// and total bytes saved during optimization.
///
/// The arc represents batch progress (0% → 100% as photos complete).
/// The center text shows total MB/GB saved.
struct CircularGaugeView: View {
    let savedBytes: Int64
    let progress: Double  // 0.0 to 1.0 batch completion
    let isProcessing: Bool

    /// Arc spans 240 degrees: from 150 to 390 (equivalent to -210 to 30).
    private let arcStart = Angle.degrees(150)
    private let arcEnd = Angle.degrees(390)
    private let arcSpan: Double = 240

    var body: some View {
        ZStack {
            // Dark track arc (background)
            ArcShape(startAngle: arcStart, endAngle: arcEnd)
                .stroke(
                    Color.subtleBorder,
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )

            // Green gradient fill arc (foreground) — driven by batch progress
            ArcShape(startAngle: arcStart, endAngle: fillEndAngle)
                .stroke(
                    LinearGradient(
                        colors: [.green.opacity(0.7), .green],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .animation(
                    .spring(response: 0.6, dampingFraction: 0.8),
                    value: progress
                )

            // Center text
            VStack(spacing: 2) {
                Text(formattedNumber)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.6, dampingFraction: 0.8), value: formattedNumber)

                Text(unitLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1)
                    .foregroundStyle(.secondary)
            }
            .offset(y: 4)
        }
        .frame(width: 160, height: 120)
    }

    // MARK: - Computed Properties

    /// The end angle for the filled portion of the arc, based on batch progress.
    private var fillEndAngle: Angle {
        let clampedProgress = min(1.0, max(0.0, progress))
        let fillDegrees = arcSpan * clampedProgress
        return Angle.degrees(150 + fillDegrees)
    }

    /// Megabytes as a Double for formatting.
    private var megabytes: Double {
        Double(savedBytes) / 1_000_000.0
    }

    /// Gigabytes as a Double for formatting.
    private var gigabytes: Double {
        Double(savedBytes) / 1_000_000_000.0
    }

    /// Whether to display in GB units.
    private var useGigabytes: Bool {
        megabytes >= 1000
    }

    /// The formatted number string shown in the center of the gauge.
    private var formattedNumber: String {
        if useGigabytes {
            return String(format: "%.2f", gigabytes)
        }
        if megabytes < 10 {
            return String(format: "%.2f", megabytes)
        }
        if megabytes < 100 {
            return String(format: "%.1f", megabytes)
        }
        return String(format: "%.0f", megabytes)
    }

    /// The unit label shown below the number.
    private var unitLabel: String {
        useGigabytes ? "GB SAVED" : "MB SAVED"
    }
}

// MARK: - Preview

#Preview("Zero") {
    CircularGaugeView(savedBytes: 0, progress: 0, isProcessing: false)
        .padding()
        .background(Color.appBackground)
}

#Preview("50% progress - 1.8 MB") {
    CircularGaugeView(savedBytes: 1_800_000, progress: 0.5, isProcessing: true)
        .padding()
        .background(Color.appBackground)
}

#Preview("100% complete - 12.3 MB") {
    CircularGaugeView(savedBytes: 12_300_000, progress: 1.0, isProcessing: false)
        .padding()
        .background(Color.appBackground)
}

#Preview("GB - 1.23 GB") {
    CircularGaugeView(savedBytes: 1_230_000_000, progress: 1.0, isProcessing: false)
        .padding()
        .background(Color.appBackground)
}
