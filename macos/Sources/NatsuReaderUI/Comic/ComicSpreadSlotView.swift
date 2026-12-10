import AppKit
import CoreImage
import NatsuCore

/// Reusable AppKit spread slot view hosting 1 or 2 comic pages with RTL/LTR ordering,
/// fit-mode sizing, placeholder styling, and GPU-backed `CIFilter` night filters.
final class ComicSpreadSlotView: NSView {
    private(set) var spreadIndex: Int = -1
    private var pageViews: [NSImageView] = []
    private var placeholderViews: [NSView] = []
    private var currentNightFilter: ComicNightFilter = .off

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        setupSublayers()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func setupSublayers() {
        for _ in 0..<2 {
            let placeholder = NSView(frame: .zero)
            placeholder.wantsLayer = true
            placeholder.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.06).cgColor
            placeholder.layer?.cornerRadius = 6
            placeholder.isHidden = true
            addSubview(placeholder)
            placeholderViews.append(placeholder)

            let imageView = NSImageView(frame: .zero)
            imageView.wantsLayer = true
            imageView.imageScaling = .scaleProportionallyUpOrDown
            imageView.imageAlignment = .alignCenter
            imageView.isHidden = true
            addSubview(imageView)
            pageViews.append(imageView)
        }
    }

    /// Clears image references so evicted `CGImage`s are never retained in the reuse pool.
    func prepareForReuse() {
        spreadIndex = -1
        for imageView in pageViews {
            imageView.image = nil
            imageView.isHidden = true
        }
        for placeholder in placeholderViews {
            placeholder.isHidden = true
        }
    }

    /// Configures the spread slot and returns its measured content height (pt).
    @discardableResult
    func configure(
        spreadIndex: Int,
        pages: [Int],
        direction: ReadingDirection,
        fit: ComicFitMode,
        layout: ComicLayout,
        manualScale: Double,
        containerSize: CGSize,
        nightFilter: ComicNightFilter,
        decodedPages: [Int: DecodedComicPage],
        estimatedHeight: Double
    ) -> Double {
        self.spreadIndex = spreadIndex
        let ordered = ComicSpreadLayout.visualPageOrder(for: pages, direction: direction)
        let count = min(ordered.count, 2)
        let interPageGap: CGFloat = count > 1 ? 4 : 0

        if currentNightFilter != nightFilter {
            currentNightFilter = nightFilter
            let filters = ComicNightFilterPipeline.filters(for: nightFilter)
            for imageView in pageViews {
                imageView.contentFilters = filters
            }
        }

        var slotSizes: [CGSize] = []
        slotSizes.reserveCapacity(count)

        for slot in 0..<2 {
            guard slot < count else {
                pageViews[slot].image = nil
                pageViews[slot].isHidden = true
                placeholderViews[slot].isHidden = true
                continue
            }

            let pageIndex = ordered[slot]
            if let decoded = decodedPages[pageIndex] {
                let natSize = CGSize(width: decoded.naturalWidth, height: decoded.naturalHeight)
                let fitted = ComicVirtualLayout.fittedPageSize(
                    naturalSize: natSize,
                    containerSize: containerSize,
                    fit: fit,
                    layout: layout,
                    pagesInSpread: count,
                    manualScale: manualScale
                )
                let nsImage = NSImage(cgImage: decoded.image, size: fitted)
                pageViews[slot].image = nsImage
                pageViews[slot].isHidden = false
                placeholderViews[slot].isHidden = true
                slotSizes.append(fitted)
            } else {
                let fallbackW = max(
                    120,
                    ((containerSize.width - (layout == .webtoon ? 0 : 32)) - interPageGap) / CGFloat(max(1, count))
                )
                let fallbackSize = CGSize(width: fallbackW.rounded(), height: CGFloat(estimatedHeight))
                pageViews[slot].image = nil
                pageViews[slot].isHidden = true
                placeholderViews[slot].isHidden = false
                slotSizes.append(fallbackSize)
            }
        }

        let totalContentWidth = slotSizes.reduce(CGFloat(0)) { $0 + $1.width } + (count > 1 ? interPageGap : 0)
        let maxSlotHeight = slotSizes.map(\.height).max() ?? CGFloat(estimatedHeight)
        let contentWidth = max(containerSize.width, totalContentWidth)

        var cursorX = max(0, ((contentWidth - totalContentWidth) * 0.5).rounded())
        for slot in 0..<count {
            let size = slotSizes[slot]
            let yOffset = max(0, ((maxSlotHeight - size.height) * 0.5).rounded())
            let rect = CGRect(x: cursorX, y: yOffset, width: size.width, height: size.height)
            if !pageViews[slot].isHidden {
                pageViews[slot].frame = rect
            } else {
                placeholderViews[slot].frame = rect
            }
            cursorX += size.width + interPageGap
        }

        return Double(maxSlotHeight)
    }
}
