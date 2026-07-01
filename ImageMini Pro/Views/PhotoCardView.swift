import SwiftUI
import ImageIO

/// Edge-to-edge photo card for the stacked card display.
/// Image fills the entire card with rounded corners, dark gradient overlay
/// for badges, and subtle shadow. No Polaroid frame.
struct PhotoCardView: View {
    @ObservedObject var job: OptimizationJob
    let rotation: Double
    let offset: CGSize
    let thumbnailMaxPixelSize: CGFloat
    var onTap: () -> Void = {}

    @State private var isAppeared = false
    @State private var showCheckmark = false

    var body: some View {
        Button(action: onTap) {
            cardContent
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.4), radius: 16, x: 0, y: 8)
                .shadow(color: .black.opacity(0.15), radius: 4, x: 0, y: 2)
                .rotationEffect(.degrees(rotation))
                .offset(offset)
                .scaleEffect(isAppeared ? 1.0 : 0.3)
                .animation(
                    .spring(response: 0.5, dampingFraction: 0.75),
                    value: isAppeared
                )
        }
        .buttonStyle(.plain)
        .onAppear {
            isAppeared = true
        }
        .onChange(of: job.status) { _, newStatus in
            if newStatus == .completed && job.compressionRatio > 0 {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                    showCheckmark = true
                }
            }
        }
    }

    // MARK: - Card Content

    private var cardContent: some View {
        ZStack {
            // Full-bleed photo thumbnail
            thumbnail

            // Dark gradient at bottom for badges
            if job.status == .completed && job.compressionRatio > 0 {
                VStack {
                    Spacer()
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 50)
                }
            }

            // Processing spinner (centered)
            if job.status == .processing {
                processingIndicator
            }

            // Completion checkmark badge (top-right)
            if showCheckmark {
                completionBadge
            }

            // Failure badge (top-right, red X)
            if job.status == .failed {
                failureBadge
            }

            // Savings text badge (bottom-left, on gradient)
            if job.status == .completed && job.compressionRatio > 0 {
                savingsBadge
            }
        }
    }

    // MARK: - Thumbnail

    private var thumbnail: some View {
        PreviewThumbnailView(
            fileURL: job.fileURL,
            maxPixelSize: thumbnailMaxPixelSize,
            reloadToken: "\(job.status.rawValue)-\(job.optimizedSize ?? job.originalSize)"
        )
    }

    // MARK: - Processing Indicator

    @State private var isSpinning = false

    private var processingIndicator: some View {
        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .frame(width: 44, height: 44)

            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(
                    AngularGradient(
                        colors: [.blue.opacity(0.2), .blue],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .frame(width: 32, height: 32)
                .rotationEffect(.degrees(isSpinning ? 360 : 0))
                .animation(.linear(duration: 1.0).repeatForever(autoreverses: false), value: isSpinning)
                .onAppear { isSpinning = true }
        }
        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
    }

    // MARK: - Completion Badge

    private var completionBadge: some View {
        VStack {
            HStack {
                Spacer()
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.green)
                    .background(
                        Circle()
                            .fill(.white)
                            .frame(width: 16, height: 16)
                    )
                    .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                    .scaleEffect(showCheckmark ? 1.0 : 0.0)
                    .animation(
                        .spring(response: 0.4, dampingFraction: 0.6),
                        value: showCheckmark
                    )
            }
            Spacer()
        }
        .padding(8)
    }

    // MARK: - Failure Badge

    private var failureBadge: some View {
        VStack {
            HStack {
                Spacer()
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(.red)
                    .background(
                        Circle()
                            .fill(.white)
                            .frame(width: 16, height: 16)
                    )
                    .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
            }
            Spacer()
        }
        .padding(8)
    }

    // MARK: - Savings Badge

    private var savingsBadge: some View {
        VStack {
            Spacer()
            HStack {
                Text(job.savingsText)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
            }
        }
        .padding(10)
    }
}

private struct PreviewThumbnailView: View {
    let fileURL: URL
    let maxPixelSize: CGFloat
    let reloadToken: String

    @State private var phase: PreviewThumbnailPhase = .loading

    var body: some View {
        Group {
            switch phase {
            case .success(let thumbnail):
                Image(decorative: thumbnail.image, scale: 1.0, orientation: .up)
                    .resizable()
                    .scaledToFill()
            case .failure:
                previewPlaceholder(icon: "exclamationmark.triangle", color: .orange)
            case .loading:
                previewPlaceholder(icon: "photo", color: .secondary)
            }
        }
        .task(id: taskID) {
            await loadThumbnail()
        }
    }

    private var taskID: String {
        "\(fileURL.path)#\(Int(maxPixelSize.rounded(.up)))#\(reloadToken)"
    }

    @MainActor
    private func loadThumbnail() async {
        phase = .loading

        if let thumbnail = await PreviewThumbnailStore.shared.thumbnail(
            for: fileURL,
            maxPixelSize: maxPixelSize
        ) {
            phase = .success(thumbnail)
        } else {
            phase = .failure
        }
    }
}

private enum PreviewThumbnailPhase {
    case loading
    case success(CGImageBox)
    case failure
}

final class CGImageBox: NSObject, @unchecked Sendable {
    let image: CGImage

    init(_ image: CGImage) {
        self.image = image
    }

    var cost: Int {
        image.width * image.height * 4
    }
}

actor PreviewThumbnailStore {
    static let shared = PreviewThumbnailStore()

    private let cache = NSCache<NSString, CGImageBox>()
    private var inFlightTasks: [NSString: Task<CGImageBox?, Never>] = [:]

    private init() {
        cache.countLimit = 300
        cache.totalCostLimit = 96 * 1024 * 1024
    }

    func thumbnail(for fileURL: URL, maxPixelSize: CGFloat) async -> CGImageBox? {
        let key = cacheKey(for: fileURL, maxPixelSize: maxPixelSize)

        if let cached = cache.object(forKey: key) {
            return cached
        }

        if let task = inFlightTasks[key] {
            return await task.value
        }

        let task = Task(priority: .utility) {
            PreviewThumbnailRenderer.makeThumbnail(for: fileURL, maxPixelSize: maxPixelSize)
        }

        inFlightTasks[key] = task
        let thumbnail = await task.value
        inFlightTasks[key] = nil

        if let thumbnail {
            cache.setObject(thumbnail, forKey: key, cost: thumbnail.cost)
        }

        return thumbnail
    }

    private func cacheKey(for fileURL: URL, maxPixelSize: CGFloat) -> NSString {
        let resourceValues = try? fileURL.resourceValues(
            forKeys: [.contentModificationDateKey, .fileSizeKey]
        )
        let pixelSize = Int(maxPixelSize.rounded(.up))
        let fileSize = resourceValues?.fileSize ?? 0
        let modificationDate = Int(resourceValues?.contentModificationDate?.timeIntervalSince1970 ?? 0)

        return "\(fileURL.path)|\(pixelSize)|\(fileSize)|\(modificationDate)" as NSString
    }
}

enum PreviewThumbnailRenderer {
    static func makeThumbnail(for fileURL: URL, maxPixelSize: CGFloat) -> CGImageBox? {
        let pixelSize = max(1, Int(maxPixelSize.rounded(.up)))
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary

        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, sourceOptions) else {
            return nil
        }

        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: false,
            kCGImageSourceThumbnailMaxPixelSize: pixelSize
        ] as CFDictionary

        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else {
            return nil
        }

        return CGImageBox(image)
    }
}

private func previewPlaceholder(icon: String, color: Color) -> some View {
    Color.cardSurface
        .overlay(
            Image(systemName: icon)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(color.opacity(0.35))
        )
}
