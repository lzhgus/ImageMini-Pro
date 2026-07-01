import SwiftUI
import AppKit

/// Main canvas view showing stacked photo cards with three sub-states:
/// 1. Stacked -- cards pile up with offset + rotation, latest on top
/// 2. Fanned out -- grid of cards with staggered spring animation
/// 3. Hero preview -- large zoomable photo with info bar + toolbar
struct PhotoStackView: View {
    @ObservedObject var jobQueue: JobQueue
    @State private var isFannedOut = false
    @State private var heroJob: OptimizationJob?

    // Zoom & pan state for hero preview
    @State private var zoomScale: CGFloat = 1.0
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var lastPanOffset: CGSize = .zero

    private let minZoom: CGFloat = 1.0
    private let maxZoom: CGFloat = 8.0

    // Pre-defined rotations for stacked cards
    private let stackRotations: [Double] = [
        -3.0, 2.2, -1.5, 2.8, -1.0, 1.8, -2.5, 1.2, -2.0, 2.5
    ]

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if heroJob != nil {
                    heroView(in: geometry)
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                } else if isFannedOut {
                    fannedOutView(in: geometry)
                        .transition(.opacity)
                } else {
                    stackedView(in: geometry)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: isFannedOut)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: heroJob?.id)
        }
    }

    // MARK: - Stacked View

    /// Cards piled up with offset and rotation. Click to fan out.
    private func stackedView(in geometry: GeometryProxy) -> some View {
        let visibleJobs = Array(jobQueue.jobs.suffix(10))
        // Make the card larger — use more of the available space
        let maxCardWidth = min(geometry.size.width * 0.6, 380.0)
        let maxCardHeight = min(geometry.size.height * 0.55, 280.0)
        let cardWidth = maxCardWidth
        let cardHeight = maxCardHeight

        return VStack(spacing: 16) {
            ZStack {
                ForEach(Array(visibleJobs.enumerated()), id: \.element.id) { index, job in
                    let rotation = stackRotations[index % stackRotations.count]
                    let offset = CGSize(
                        width: CGFloat(index) * 1.5,
                        height: CGFloat(index) * -3
                    )

                    PhotoCardView(
                        job: job,
                        rotation: rotation,
                        offset: offset,
                        thumbnailMaxPixelSize: max(cardWidth, cardHeight) * 2,
                        onTap: {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                                isFannedOut = true
                            }
                        }
                    )
                    .frame(width: cardWidth, height: cardHeight)
                    .zIndex(Double(index))
                }
            }

            if jobQueue.jobs.count > 1 {
                Text("\(jobQueue.jobs.count) photos")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Fanned Out View

    /// Grid of cards with staggered spring animation. Click card for hero preview.
    private func fannedOutView(in geometry: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(
                    columns: [
                        GridItem(.adaptive(minimum: 160, maximum: 220), spacing: 12)
                    ],
                    spacing: 12
                ) {
                    ForEach(Array(jobQueue.jobs.enumerated()), id: \.element.id) { index, job in
                        PhotoCardView(
                            job: job,
                            rotation: 0,
                            offset: .zero,
                            thumbnailMaxPixelSize: 440,
                            onTap: {
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                                    heroJob = job
                                }
                            }
                        )
                        .frame(height: 160)
                        .animation(
                            .spring(response: 0.4, dampingFraction: 0.8)
                                .delay(Double(index) * 0.04),
                            value: isFannedOut
                        )
                    }
                }
                .padding(16)
            }

            // Collapse button
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    isFannedOut = false
                }
            } label: {
                Label("Collapse", systemImage: "rectangle.compress.vertical")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(.ultraThinMaterial)
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
                            )
                    )
            }
            .buttonStyle(.plain)
            .padding(.bottom, 14)
        }
    }

    // MARK: - Hero Preview

    /// Large zoomable photo with info bar and zoom toolbar.
    /// Supports trackpad pinch, scroll-wheel zoom, +/- buttons, drag pan, double-click reset.
    private func heroView(in geometry: GeometryProxy) -> some View {
        ZStack {
            // Dimmed tap-to-dismiss background
            Color.black.opacity(0.6)
                .contentShape(Rectangle())
                .onTapGesture {
                    dismissHero()
                }

            if let job = heroJob {
                VStack(spacing: 0) {
                    // Zoomable image container
                    AsyncImage(url: job.fileURL) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFit()
                                .scaleEffect(zoomScale)
                                .offset(panOffset)
                                .gesture(zoomGesture)
                                .gesture(panGesture)
                                .onTapGesture(count: 2) {
                                    resetZoom()
                                }
                        case .failure:
                            heroPlaceholder(icon: "exclamationmark.triangle", color: .orange)
                        case .empty:
                            heroPlaceholder(icon: "photo", color: .secondary)
                        @unknown default:
                            heroPlaceholder(icon: "photo", color: .secondary)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
                    )
                    .shadow(color: .black.opacity(0.4), radius: 24, x: 0, y: 12)
                    .onScrollWheel { delta in
                        let zoomDelta: CGFloat = delta > 0 ? 1.15 : 0.87
                        let newScale = (zoomScale * zoomDelta).clamped(to: minZoom...maxZoom)
                        withAnimation(.easeOut(duration: 0.12)) {
                            zoomScale = newScale
                            lastZoomScale = newScale
                            if newScale <= 1.0 {
                                panOffset = .zero
                                lastPanOffset = .zero
                            }
                        }
                    }

                    // Info bar + zoom toolbar
                    HStack(spacing: 0) {
                        heroInfoBar(for: job)
                        Spacer(minLength: 16)
                        zoomToolbar
                    }
                    .padding(.top, 14)
                }
                .padding(32)
            }
        }
        .onAppear { resetZoom() }
        .onChange(of: heroJob?.id) { _, _ in resetZoom() }
    }

    // MARK: - Zoom Gestures

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let newScale = (lastZoomScale * value.magnification).clamped(to: minZoom...maxZoom)
                zoomScale = newScale
            }
            .onEnded { value in
                let newScale = (lastZoomScale * value.magnification).clamped(to: minZoom...maxZoom)
                lastZoomScale = newScale
                zoomScale = newScale
                if newScale <= 1.0 {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        panOffset = .zero
                        lastPanOffset = .zero
                    }
                }
            }
    }

    private var panGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard zoomScale > 1.0 else { return }
                panOffset = CGSize(
                    width: lastPanOffset.width + value.translation.width,
                    height: lastPanOffset.height + value.translation.height
                )
            }
            .onEnded { value in
                guard zoomScale > 1.0 else { return }
                lastPanOffset = panOffset
            }
    }

    private func resetZoom() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            zoomScale = 1.0
            lastZoomScale = 1.0
            panOffset = .zero
            lastPanOffset = .zero
        }
    }

    private func dismissHero() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            heroJob = nil
        }
        zoomScale = 1.0
        lastZoomScale = 1.0
        panOffset = .zero
        lastPanOffset = .zero
    }

    private func zoomIn() {
        let newScale = min(zoomScale * 1.5, maxZoom)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            zoomScale = newScale
            lastZoomScale = newScale
        }
    }

    private func zoomOut() {
        let newScale = max(zoomScale / 1.5, minZoom)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            zoomScale = newScale
            lastZoomScale = newScale
            if newScale <= 1.0 {
                panOffset = .zero
                lastPanOffset = .zero
            }
        }
    }

    // MARK: - Zoom Toolbar

    private var zoomToolbar: some View {
        HStack(spacing: 2) {
            Button(action: zoomOut) {
                Image(systemName: "minus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(zoomScale <= minZoom)

            Text(zoomPercentText)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .frame(width: 44)

            Button(action: zoomIn) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(zoomScale >= maxZoom)

            Divider()
                .frame(height: 16)
                .padding(.horizontal, 4)

            Button(action: resetZoom) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help("Fit to view")
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
                )
        )
    }

    private var zoomPercentText: String {
        let pct = Int(round(zoomScale * 100))
        return "\(pct)%"
    }

    private func heroPlaceholder(icon: String, color: Color) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.cardSurface)
            .frame(height: 300)
            .overlay(
                Image(systemName: icon)
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(color.opacity(0.35))
            )
    }

    /// Info bar showing filename, savings, saved bytes, and tool name.
    private func heroInfoBar(for job: OptimizationJob) -> some View {
        HStack(spacing: 14) {
            // Filename
            Text(job.fileName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            // Savings percentage
            if job.status == .completed && job.compressionRatio > 0 {
                Text(job.savingsText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.green)

                // Saved bytes
                Text(ByteCountFormatter.string(
                    fromByteCount: job.savedBytes,
                    countStyle: .file
                ))
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(.secondary)
            }

            // Tool name
            if let tool = job.bestTool {
                Text(tool)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(Color.cardSurface)
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
                            )
                    )
            }
        }
    }
}

// MARK: - Scroll Wheel Modifier (macOS)

/// Captures NSEvent scroll-wheel deltas on macOS for zoom control.
private struct ScrollWheelModifier: ViewModifier {
    let handler: (CGFloat) -> Void

    func body(content: Content) -> some View {
        content.background(
            ScrollWheelReceiver(handler: handler)
        )
    }
}

private struct ScrollWheelReceiver: NSViewRepresentable {
    let handler: (CGFloat) -> Void

    func makeNSView(context: Context) -> ScrollWheelNSView {
        let view = ScrollWheelNSView()
        view.handler = handler
        return view
    }

    func updateNSView(_ nsView: ScrollWheelNSView, context: Context) {
        nsView.handler = handler
    }
}

private class ScrollWheelNSView: NSView {
    var handler: ((CGFloat) -> Void)?

    override func scrollWheel(with event: NSEvent) {
        // Use scrollingDeltaY; negative = scroll down (zoom out), positive = scroll up (zoom in)
        let delta = event.scrollingDeltaY
        guard abs(delta) > 0.1 else { return }
        handler?(delta)
    }
}

extension View {
    func onScrollWheel(handler: @escaping (CGFloat) -> Void) -> some View {
        modifier(ScrollWheelModifier(handler: handler))
    }
}

// MARK: - Comparable Clamping

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
