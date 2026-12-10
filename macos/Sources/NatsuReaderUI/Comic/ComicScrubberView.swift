import CoreGraphics
import NatsuCore
import SwiftUI

/// Floating Liquid Glass page indicator HUD (`current / total`).
/// Mirrors `src/reader/PageHud.tsx`.
public struct ComicPageHudView: View {
    public let currentPage: Int
    public let totalPages: Int

    public init(currentPage: Int, totalPages: Int) {
        self.currentPage = currentPage
        self.totalPages = totalPages
    }

    public var body: some View {
        if totalPages > 0 {
            Text("\(min(totalPages, max(1, currentPage))) / \(totalPages)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .liquidGlassSurface(cornerRadius: 12)
        }
    }
}

/// Bottom Liquid Glass page seek scrubber with RTL support and 160x220 thumbnail preview
/// backed by `ThumbnailCacheActor`.
/// Mirrors `src/reader/ComicScrubber.tsx:L10-L120`.
public struct ComicScrubberView: View {
    public let pageCount: Int
    public let currentPage: Int
    public let rtl: Bool
    public let onSeek: (Int) -> Void
    public let requestThumbnail: (Int) async -> CGImage?

    @State private var hoverRatio: Double?
    @State private var hoverPage: Int?
    @State private var previewImage: CGImage?
    @State private var previewTask: Task<Void, Never>?
    @State private var isDragging: Bool = false

    public init(
        pageCount: Int,
        currentPage: Int,
        rtl: Bool,
        onSeek: @escaping (Int) -> Void,
        requestThumbnail: @escaping (Int) async -> CGImage?
    ) {
        self.pageCount = pageCount
        self.currentPage = currentPage
        self.rtl = rtl
        self.onSeek = onSeek
        self.requestThumbnail = requestThumbnail
    }

    public var body: some View {
        if pageCount > 1 {
            VStack(spacing: 8) {
                GeometryReader { geo in
                    let width = max(1, geo.size.width)
                    let fillRatio = ComicFitCalculator.scrubberFillRatio(
                        currentPage: currentPage,
                        pageCount: pageCount,
                        rtl: rtl
                    )
                    let handleX = CGFloat(fillRatio) * width

                    ZStack(alignment: .leading) {
                        // Track background
                        Capsule()
                            .fill(Color.primary.opacity(0.16))
                            .frame(height: 6)

                        // Active fill
                        if rtl {
                            HStack(spacing: 0) {
                                Spacer(minLength: 0)
                                Capsule()
                                    .fill(Color.accentColor)
                                    .frame(width: max(6, width - handleX), height: 6)
                            }
                        } else {
                            Capsule()
                                .fill(Color.accentColor)
                                .frame(width: max(6, handleX), height: 6)
                        }

                        // Handle thumb
                        Circle()
                            .fill(Color.accentColor)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5))
                            .frame(width: 14, height: 14)
                            .offset(x: max(0, min(width - 14, handleX - 7)))

                        // Floating 160x220 thumbnail preview above hover/drag position
                        if let hoverPage, let hoverRatio {
                            let previewX = max(84, min(width - 84, CGFloat(hoverRatio) * width))
                            thumbnailPreviewPopover(for: hoverPage)
                                .position(x: previewX, y: -132)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(height: 24)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            let ratio = max(0, min(1, Double(location.x / width)))
                            updateHover(ratio: ratio)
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
                                let ratio = max(0, min(1, Double(value.location.x / width)))
                                updateHover(ratio: ratio)
                                let target = ComicFitCalculator.scrubberPageIndex(
                                    ratio: ratio,
                                    pageCount: pageCount,
                                    rtl: rtl
                                )
                                onSeek(target)
                            }
                            .onEnded { value in
                                isDragging = false
                                let ratio = max(0, min(1, Double(value.location.x / width)))
                                let target = ComicFitCalculator.scrubberPageIndex(
                                    ratio: ratio,
                                    pageCount: pageCount,
                                    rtl: rtl
                                )
                                onSeek(target)
                                clearHover()
                            }
                    )
                }
                .frame(height: 24)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .liquidGlassSurface(cornerRadius: 16)
            .accessibilityElement()
            .accessibilityLabel("Page progress")
            .accessibilityValue("\(currentPage + 1) of \(pageCount)")
            .accessibilityAdjustableAction { direction in
                let delta = rtl ? -1 : 1
                switch direction {
                case .increment:
                    onSeek(max(0, min(pageCount - 1, currentPage + delta)))
                case .decrement:
                    onSeek(max(0, min(pageCount - 1, currentPage - delta)))
                @unknown default:
                    break
                }
            }
        }
    }

    private func thumbnailPreviewPopover(for page: Int) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.25))
                if let previewImage {
                    Image(decorative: previewImage, scale: 1.0, orientation: .up)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .frame(
                width: CGFloat(ThumbnailCacheActor.maxWidth),
                height: CGFloat(ThumbnailCacheActor.maxHeight)
            )

            Text("\(page + 1) / \(pageCount)")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(.primary)
        }
        .padding(8)
        .liquidGlassSurface(cornerRadius: 12)
    }

    private func updateHover(ratio: Double) {
        let page = ComicFitCalculator.scrubberPageIndex(ratio: ratio, pageCount: pageCount, rtl: rtl)
        hoverRatio = ratio
        guard hoverPage != page else { return }
        hoverPage = page
        previewImage = nil
        previewTask?.cancel()
        previewTask = Task {
            let img = await requestThumbnail(page)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if self.hoverPage == page {
                    self.previewImage = img
                }
            }
        }
    }

    private func clearHover() {
        previewTask?.cancel()
        previewTask = nil
        hoverRatio = nil
        hoverPage = nil
        previewImage = nil
    }
}
