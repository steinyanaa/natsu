import AppKit
import NatsuCore
import SwiftUI

/// SwiftUI Liquid Glass page scrubber for native comic/manga reading.
/// Mirrors `src/reader/ComicScrubber.tsx:L9-L119`:
/// - Hover or drag anywhere on the track to preview a 160x220 thumbnail from `ThumbnailCacheActor`.
/// - Supports RTL track direction (`rtl ? 1 - ratio : ratio`).
/// - Supports keyboard navigation (`ArrowLeft`/`ArrowRight`/`ArrowUp`/`ArrowDown`/`Home`/`End`).
public struct ComicScrubberView: View {
    public let pageCount: Int
    public let currentPage: Int
    public let rtl: Bool
    public let engine: ArchivePageEngine?
    public let thumbnailCache: ThumbnailCacheActor
    public let onSeek: (Int) -> Void

    @State private var hoverState: HoverState?
    @State private var isDragging: Bool = false
    @State private var previewImage: NSImage?
    @State private var previewPageLoaded: Int?

    private struct HoverState: Equatable {
        let normalizedX: CGFloat
        let pageIndex: Int
    }

    public init(
        pageCount: Int,
        currentPage: Int,
        rtl: Bool,
        engine: ArchivePageEngine?,
        thumbnailCache: ThumbnailCacheActor,
        onSeek: @escaping (Int) -> Void
    ) {
        self.pageCount = pageCount
        self.currentPage = currentPage
        self.rtl = rtl
        self.engine = engine
        self.thumbnailCache = thumbnailCache
        self.onSeek = onSeek
    }

    private var fillRatio: CGFloat {
        guard pageCount > 1 else { return 0 }
        let ratio = CGFloat(max(0, min(pageCount - 1, currentPage))) / CGFloat(pageCount - 1)
        return rtl ? (1.0 - ratio) : ratio
    }

    public var body: some View {
        if pageCount <= 1 {
            EmptyView()
        } else {
            GeometryReader { geometry in
                let trackWidth = max(1, geometry.size.width)

                ZStack(alignment: .bottomLeading) {
                    // Floating Liquid Glass thumbnail preview above the hovered/dragged position
                    if let hover = hoverState {
                        previewCard(for: hover.pageIndex)
                            .position(
                                x: clampedPreviewX(normalizedX: hover.normalizedX, trackWidth: trackWidth),
                                y: -124
                            )
                            .allowsHitTesting(false)
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    }

                    // Scrubber track
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.16))
                            .frame(height: 6)

                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: max(6, trackWidth * fillRatio), height: 6)

                        Circle()
                            .fill(Color.white)
                            .shadow(color: .black.opacity(0.25), radius: 3, x: 0, y: 1)
                            .frame(width: 14, height: 14)
                            .offset(x: max(0, min(trackWidth - 14, trackWidth * fillRatio - 7)))
                    }
                    .frame(height: 24)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            let target = pageFromX(location.x, trackWidth: trackWidth)
                            hoverState = HoverState(normalizedX: target.normalizedX, pageIndex: target.page)
                        case .ended:
                            if !isDragging {
                                hoverState = nil
                            }
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                isDragging = true
                                let target = pageFromX(value.location.x, trackWidth: trackWidth)
                                hoverState = HoverState(normalizedX: target.normalizedX, pageIndex: target.page)
                                onSeek(target.page)
                            }
                            .onEnded { _ in
                                isDragging = false
                                hoverState = nil
                            }
                    )
                }
            }
            .frame(height: 24)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .liquidGlassSurface(cornerRadius: 16)
            .focusable()
            .onKeyPress { press in
                let keyName: String
                switch press.key {
                case .leftArrow: keyName = "ArrowLeft"
                case .rightArrow: keyName = "ArrowRight"
                case .upArrow: keyName = "ArrowUp"
                case .downArrow: keyName = "ArrowDown"
                case .home: keyName = "Home"
                case .end: keyName = "End"
                default: return .ignored
                }
                guard let nextPage = ThumbnailCacheActor.resolveScrubberKeyPage(
                    key: keyName,
                    currentPage: currentPage,
                    pageCount: pageCount,
                    rtl: rtl
                ) else {
                    return .ignored
                }
                onSeek(nextPage)
                return .handled
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Page progress")
            .accessibilityValue("Page \(currentPage + 1) of \(pageCount)")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    let next = min(pageCount - 1, currentPage + 1)
                    onSeek(next)
                case .decrement:
                    let prev = max(0, currentPage - 1)
                    onSeek(prev)
                @unknown default:
                    break
                }
            }
            .task(id: hoverState?.pageIndex) {
                guard let pageIndex = hoverState?.pageIndex, let engine else {
                    return
                }
                if previewPageLoaded == pageIndex { return }
                if let cached = await thumbnailCache.cachedThumbnail(for: pageIndex),
                   let image = NSImage(data: cached.data) {
                    previewImage = image
                    previewPageLoaded = pageIndex
                    return
                }
                if let thumb = await thumbnailCache.thumbnail(for: pageIndex, from: engine),
                   !Task.isCancelled,
                   let image = NSImage(data: thumb.data) {
                    previewImage = image
                    previewPageLoaded = pageIndex
                }
            }
        }
    }

    @ViewBuilder
    private func previewCard(for pageIndex: Int) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.25))
                    .frame(
                        width: CGFloat(ThumbnailCacheActor.maxWidth),
                        height: CGFloat(ThumbnailCacheActor.maxHeight)
                    )

                if previewPageLoaded == pageIndex, let previewImage {
                    Image(nsImage: previewImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            maxWidth: CGFloat(ThumbnailCacheActor.maxWidth),
                            maxHeight: CGFloat(ThumbnailCacheActor.maxHeight)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            Text("\(pageIndex + 1) / \(pageCount)")
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(.primary)
        }
        .padding(8)
        .liquidGlassSurface(cornerRadius: 12)
    }

    private func pageFromX(_ x: CGFloat, trackWidth: CGFloat) -> (page: Int, normalizedX: CGFloat) {
        let ratio = max(0, min(1, x / max(1, trackWidth)))
        let seekRatio = rtl ? (1.0 - ratio) : ratio
        let page = max(0, min(pageCount - 1, Int((seekRatio * CGFloat(pageCount - 1)).rounded())))
        return (page, ratio)
    }

    private func clampedPreviewX(normalizedX: CGFloat, trackWidth: CGFloat) -> CGFloat {
        let halfCard: CGFloat = CGFloat(ThumbnailCacheActor.maxWidth) * 0.5 + 12
        let raw = normalizedX * trackWidth
        return max(halfCard, min(max(halfCard, trackWidth - halfCard), raw))
    }
}
