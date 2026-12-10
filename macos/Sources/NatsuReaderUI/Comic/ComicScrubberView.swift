import AppKit
import NatsuCore
import SwiftUI

/// Floating Liquid Glass page indicator pill (`current / total`).
/// Mirrors `src/reader/PageHud.tsx`.
public struct ComicPageHudView: View {
    public let currentPage: Int
    public let pageCount: Int

    public init(currentPage: Int, pageCount: Int) {
        self.currentPage = currentPage
        self.pageCount = pageCount
    }

    public var body: some View {
        if pageCount > 0 {
            Text("\(min(pageCount, max(1, currentPage + 1))) / \(pageCount)")
                .font(.caption.weight(.semibold).monospacedDigit())
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .liquidGlassSurface(cornerRadius: 12)
                .accessibilityLabel("Page \(min(pageCount, max(1, currentPage + 1))) of \(pageCount)")
        }
    }
}

/// Bottom Liquid Glass scrubber bar with LTR/RTL support, keyboard seeking, and
/// `160x220` aspect-preserving thumbnail previews backed by `ThumbnailCacheActor`.
/// Mirrors `src/reader/ComicScrubber.tsx:L9-L119`.
public struct ComicScrubberView: View {
    public let pageCount: Int
    public let currentPage: Int
    public let rtl: Bool
    public let thumbnailCache: ThumbnailCacheActor
    public let onSeek: (Int) -> Void

    @State private var hoverRatio: Double?
    @State private var hoverPage: Int?
    @State private var hoverImage: NSImage?
    @State private var isDragging: Bool = false
    @State private var thumbTask: Task<Void, Never>?

    public init(
        pageCount: Int,
        currentPage: Int,
        rtl: Bool,
        thumbnailCache: ThumbnailCacheActor,
        onSeek: @escaping (Int) -> Void
    ) {
        self.pageCount = pageCount
        self.currentPage = currentPage
        self.rtl = rtl
        self.thumbnailCache = thumbnailCache
        self.onSeek = onSeek
    }

    public var body: some View {
        if pageCount > 1 {
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let fill = ComicScrubberMath.fillRatio(
                    forPage: currentPage,
                    pageCount: pageCount,
                    rtl: rtl
                )

                ZStack(alignment: .leading) {
                    // Track background
                    Capsule()
                        .fill(Color.primary.opacity(0.16))
                        .frame(height: 6)

                    // Filled progress bar
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: max(6, width * fill), height: 6)

                    // Handle knob
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 14, height: 14)
                        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                        .offset(x: max(0, min(width - 14, (width * fill) - 7)))

                    // Floating 160x220 thumbnail preview above cursor
                    if let ratio = hoverRatio, let page = hoverPage {
                        previewCard(for: page)
                            .position(
                                x: max(92, min(width - 92, width * ratio)),
                                y: -124
                            )
                            .allowsHitTesting(false)
                    }
                }
                .frame(height: 24)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        let ratio = max(0, min(1, location.x / width))
                        let page = ComicScrubberMath.pageIndex(
                            forNormalizedX: ratio,
                            pageCount: pageCount,
                            rtl: rtl
                        )
                        updateHover(ratio: ratio, page: page)
                    case .ended:
                        if !isDragging {
                            clearHover()
                        }
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDragging = true
                            let ratio = max(0, min(1, value.location.x / width))
                            let page = ComicScrubberMath.pageIndex(
                                forNormalizedX: ratio,
                                pageCount: pageCount,
                                rtl: rtl
                            )
                            updateHover(ratio: ratio, page: page)
                            onSeek(page)
                        }
                        .onEnded { value in
                            isDragging = false
                            let ratio = max(0, min(1, value.location.x / width))
                            let page = ComicScrubberMath.pageIndex(
                                forNormalizedX: ratio,
                                pageCount: pageCount,
                                rtl: rtl
                            )
                            onSeek(page)
                            clearHover()
                        }
                )
            }
            .frame(height: 24)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .liquidGlassSurface(cornerRadius: 16)
            .focusable()
            .onKeyPress { press in
                guard let key = mapKey(press.key),
                      let nextPage = ComicScrubberMath.resolveKeyPage(
                        key: key,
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
            .onDisappear {
                thumbTask?.cancel()
            }
        }
    }

    private func previewCard(for page: Int) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                if let hoverImage {
                    Image(nsImage: hoverImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .frame(
                width: CGFloat(ComicThumbnailSizing.maxWidth),
                height: CGFloat(ComicThumbnailSizing.maxHeight)
            )

            Text("\(page + 1) / \(pageCount)")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .liquidGlassSurface(cornerRadius: 14)
    }

    private func updateHover(ratio: Double, page: Int) {
        hoverRatio = ratio
        guard hoverPage != page else { return }
        hoverPage = page
        hoverImage = nil
        thumbTask?.cancel()

        let cache = thumbnailCache
        thumbTask = Task {
            guard let cgImage = await cache.thumbnail(for: page), !Task.isCancelled else {
                return
            }
            let nsImage = NSImage(
                cgImage: cgImage,
                size: NSSize(width: cgImage.width, height: cgImage.height)
            )
            await MainActor.run {
                if hoverPage == page {
                    hoverImage = nsImage
                }
            }
        }
    }

    private func clearHover() {
        thumbTask?.cancel()
        thumbTask = nil
        hoverRatio = nil
        hoverPage = nil
        hoverImage = nil
    }

    private func mapKey(_ key: KeyEquivalent) -> ComicScrubberMath.NavigationKey? {
        switch key {
        case .leftArrow: return .arrowLeft
        case .rightArrow: return .arrowRight
        case .upArrow: return .arrowUp
        case .downArrow: return .arrowDown
        case .home: return .home
        case .end: return .end
        default: return nil
        }
    }
}
