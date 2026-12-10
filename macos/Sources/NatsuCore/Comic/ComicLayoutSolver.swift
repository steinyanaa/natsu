import CoreGraphics
import Foundation

/// Exact scroll anchor for preserving viewport reading position across resizes and layout changes.
/// Mirrors `PageScrollAnchor` in `src/reader/ComicPane.tsx:L24-L28`.
public struct ComicScrollAnchor: Equatable, Sendable {
    public let pageIndex: Int?
    public let pageOffset: Double?
    public let percent: Double

    public init(pageIndex: Int? = nil, pageOffset: Double? = nil, percent: Double = 0) {
        self.pageIndex = pageIndex
        self.pageOffset = pageOffset.map { max(0, $0) }
        self.percent = max(0, min(1, percent))
    }
}

/// Screen-space geometry for a single page within a spread.
public struct PageQuadLayout: Equatable, Sendable {
    public let pageIndex: Int
    public let spreadIndex: Int
    /// Frame in document content coordinates (points, top-left origin).
    public let documentFrame: CGRect
    /// Frame in viewport coordinates (points, top-left origin, relative to current scrollTop).
    public let viewportFrame: CGRect
    /// Natural pixel size of the page.
    public let naturalSize: CGSize

    public init(
        pageIndex: Int,
        spreadIndex: Int,
        documentFrame: CGRect,
        viewportFrame: CGRect,
        naturalSize: CGSize
    ) {
        self.pageIndex = pageIndex
        self.spreadIndex = spreadIndex
        self.documentFrame = documentFrame
        self.viewportFrame = viewportFrame
        self.naturalSize = naturalSize
    }
}

/// Screen-space geometry for an entire spread (1 page in single/webtoon/solo, up to 2 in double).
public struct SpreadQuadLayout: Equatable, Sendable {
    public let spreadIndex: Int
    public let documentFrame: CGRect
    public let viewportFrame: CGRect
    public let pages: [PageQuadLayout]

    public init(
        spreadIndex: Int,
        documentFrame: CGRect,
        viewportFrame: CGRect,
        pages: [PageQuadLayout]
    ) {
        self.spreadIndex = spreadIndex
        self.documentFrame = documentFrame
        self.viewportFrame = viewportFrame
        self.pages = pages
    }
}

/// Pure Swift layout, spread-grouping, prefix-sum virtualization, and screen-space quad solver
/// for the native Metal manga/comic renderer.
///
/// Maintains 1:1 parity with:
/// - `src/reader/comicLayout.ts:L15-L43` (`computeSpreads`)
/// - `src/reader/pagedVirtual.ts:L12-L83` (`cumulativeOffsets`, `findSpreadRange`, `anchorSpread`)
/// - `src/reader/ComicPane.tsx:L45-L197` (fit modes, manual zoom 45%–180%, RTL ordering, anchor lock)
public enum ComicLayoutSolver {
    /// Shared grid row gap (points) for paged layouts (`PAGED_GRID_GAP`).
    public static let pagedGridGap: Double = 28
    /// Shared top padding (points) for paged layouts (`PAGED_GRID_TOP_PAD`).
    public static let pagedGridTopPad: Double = 82
    /// Horizontal gap between facing pages in a double spread.
    public static let doubleSpreadPageGap: Double = 4
    /// Minimum manual zoom scale (45%).
    public static let manualScaleMin: Double = 0.45
    /// Maximum manual zoom scale (180%).
    public static let manualScaleMax: Double = 1.80
    /// Aspect-ratio threshold above which a page is treated as a wide double-page illustration.
    public static let widePageAspectThreshold: Double = 1.2

    // MARK: - Spread Grouping (`comicLayout.ts:L15-L43`)

    /// Groups page indices into spreads.
    /// - Non-`double` layouts render one page per spread.
    /// - `double` pairs pages two-up, respecting `coverSolo` and isolating `widePages`
    ///   with pairing realigned around them.
    public static func computeSpreads(
        pageCount: Int,
        layout: ComicLayout,
        coverSolo: Bool,
        widePages: Set<Int> = []
    ) -> [[Int]] {
        guard pageCount > 0 else { return [] }
        guard layout == .double else {
            return (0..<pageCount).map { [$0] }
        }

        var result: [[Int]] = []
        result.reserveCapacity((pageCount + 1) / 2 + 1)

        var i = 0
        if coverSolo {
            result.append([0])
            i = 1
        }
        while i < pageCount {
            if !widePages.contains(i), i + 1 < pageCount, !widePages.contains(i + 1) {
                result.append([i, i + 1])
                i += 2
            } else {
                result.append([i])
                i += 1
            }
        }
        return result
    }

    /// Returns true if a page's natural dimensions mark it as a wide cross-page spread
    /// (`naturalWidth > naturalHeight * 1.2`, matching `ComicPane.tsx:L186`).
    public static func isWidePage(width: Double, height: Double) -> Bool {
        guard height > 0 else { return false }
        return width > height * widePageAspectThreshold
    }

    /// Builds a page-index -> spread-index lookup table.
    public static func spreadOfPageMap(spreads: [[Int]], pageCount: Int) -> [Int] {
        guard pageCount > 0 else { return [] }
        var map = Array(repeating: 0, count: pageCount)
        for (spreadIndex, spread) in spreads.enumerated() {
            for pageIndex in spread where pageIndex >= 0 && pageIndex < pageCount {
                map[pageIndex] = spreadIndex
            }
        }
        return map
    }

    // MARK: - Prefix-Sum Virtualization (`pagedVirtual.ts:L22-L83`)

    /// Prefix sums of spread heights with optional inter-item `gap`.
    /// Length is `heights.count + 1` with leading 0.
    public static func cumulativeOffsets(heights: [Double], gap: Double = 0) -> [Double] {
        var offsets = Array(repeating: 0.0, count: heights.count + 1)
        let itemGap = max(0, gap)
        for i in 0..<heights.count {
            let trailingGap = i < heights.count - 1 ? itemGap : 0
            offsets[i + 1] = offsets[i] + max(0, heights[i]) + trailingGap
        }
        return offsets
    }

    /// Largest index `s` with `offsets[s] <= value`, clamped to `[0, n - 1]`.
    private static func lowerSpread(offsets: [Double], value: Double) -> Int {
        let n = offsets.count - 1
        guard n > 0 else { return 0 }
        var lo = 0
        var hi = n - 1
        var best = 0
        while lo <= hi {
            let mid = (lo + hi) >> 1
            if offsets[mid] <= value {
                best = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return best
    }

    /// Inclusive `(start, end)` spread range intersecting `[top, bottom]`, grown by
    /// `overscan` spreads on each side and clamped. Returns `(0, -1)` when there are no spreads.
    public static func findSpreadRange(
        offsets: [Double],
        top: Double,
        bottom: Double,
        overscan: Int
    ) -> (start: Int, end: Int) {
        let n = offsets.count - 1
        guard n > 0 else { return (0, -1) }

        // First spread whose end (offsets[s + 1]) is past `top`.
        // Use binary search for O(log n) even on 300+ page webtoons.
        var lo = 0
        var hi = n - 1
        var start = n - 1
        while lo <= hi {
            let mid = (lo + hi) >> 1
            if offsets[mid + 1] > top {
                start = mid
                hi = mid - 1
            } else {
                lo = mid + 1
            }
        }

        // Last spread whose start (offsets[s]) is before `bottom`.
        var end = lowerSpread(offsets: offsets, value: bottom)
        if offsets[end] >= bottom && end > 0 {
            end -= 1
        }

        let safeOverscan = max(0, overscan)
        start = max(0, start - safeOverscan)
        end = min(n - 1, end + safeOverscan)
        if end < start {
            end = start
        }
        return (start, end)
    }

    /// Index of the spread containing `scrollTop`, clamped to `[0, n - 1]`.
    public static func anchorSpread(offsets: [Double], scrollTop: Double) -> Int {
        lowerSpread(offsets: offsets, value: scrollTop)
    }

    // MARK: - Fit Mode & Scale Calculation

    public static func clampManualScale(_ scale: Double) -> Double {
        max(manualScaleMin, min(manualScaleMax, scale))
    }

    public static func effectiveGap(for layout: ComicLayout) -> Double {
        layout == .webtoon ? 0 : pagedGridGap
    }

    public static func effectiveTopPad(for layout: ComicLayout) -> Double {
        layout == .webtoon ? 0 : pagedGridTopPad
    }

    public static func estimatedSpreadHeight(
        fit: ComicFitMode,
        layout: ComicLayout,
        manualScale: Double,
        viewportHeight: Double
    ) -> Double {
        let scale = fit == .manual ? clampManualScale(manualScale) : 1.0
        if fit == .height {
            return max(360, viewportHeight - 20)
        }
        if layout == .webtoon {
            return (viewportHeight * 0.9).rounded()
        }
        if layout == .double {
            return (640.0 * scale).rounded()
        }
        return (1120.0 * scale).rounded()
    }

    /// Computes the display size (in points) for a single page inside a spread slot.
    public static func displaySize(
        naturalSize: CGSize,
        fit: ComicFitMode,
        layout: ComicLayout,
        manualScale: Double,
        viewportSize: CGSize,
        isDoubleSpreadSlot: Bool
    ) -> CGSize {
        let natW = max(1.0, Double(naturalSize.width))
        let natH = max(1.0, Double(naturalSize.height))
        let horizontalPadding: Double = layout == .webtoon ? 0 : 32
        let verticalPadding: Double = layout == .webtoon ? 0 : 120
        let totalAvailW = max(120, Double(viewportSize.width) - horizontalPadding)
        let slotAvailW = isDoubleSpreadSlot
            ? max(60, (totalAvailW - doubleSpreadPageGap) * 0.5)
            : totalAvailW
        let availH = max(180, Double(viewportSize.height) - verticalPadding)

        let scale: Double
        switch fit {
        case .width:
            scale = slotAvailW / natW
        case .height:
            scale = availH / natH
        case .page:
            scale = min(slotAvailW / natW, availH / natH)
        case .original:
            scale = 1.0
        case .manual:
            let base = slotAvailW / natW
            scale = base * clampManualScale(manualScale)
        }

        return CGSize(
            width: max(1, natW * scale),
            height: max(1, natH * scale)
        )
    }

    /// Computes exact screen-space quads for every visible spread in `[visibleStart...visibleEnd]`.
    /// Handles LTR/RTL slot ordering in double-spread mode and centers spreads horizontally.
    public static func computeVisibleSpreadQuads(
        spreads: [[Int]],
        offsets: [Double],
        visibleRange: (start: Int, end: Int),
        pageNaturalSizes: [Int: CGSize],
        defaultPageSize: CGSize = CGSize(width: 800, height: 1200),
        fit: ComicFitMode,
        layout: ComicLayout,
        readingDirection: ReadingDirection,
        manualScale: Double,
        viewportSize: CGSize,
        scrollTop: Double,
        topPad: Double? = nil
    ) -> [SpreadQuadLayout] {
        guard !spreads.isEmpty, visibleRange.start <= visibleRange.end else {
            return []
        }

        let resolvedTopPad = topPad ?? effectiveTopPad(for: layout)
        let viewportW = max(1.0, Double(viewportSize.width))
        let clampedStart = max(0, min(spreads.count - 1, visibleRange.start))
        let clampedEnd = max(clampedStart, min(spreads.count - 1, visibleRange.end))

        var results: [SpreadQuadLayout] = []
        results.reserveCapacity(clampedEnd - clampedStart + 1)

        for spreadIndex in clampedStart...clampedEnd {
            let spreadPages = spreads[spreadIndex]
            guard !spreadPages.isEmpty else { continue }

            let isDoubleSlot = layout == .double && spreadPages.count == 2
            let orderedPages: [Int] = (isDoubleSlot && readingDirection == .rtl)
                ? spreadPages.reversed()
                : spreadPages

            let pageSizes: [(pageIndex: Int, natural: CGSize, display: CGSize)] = orderedPages.map { pIdx in
                let natural = pageNaturalSizes[pIdx] ?? defaultPageSize
                let display = displaySize(
                    naturalSize: natural,
                    fit: fit,
                    layout: layout,
                    manualScale: manualScale,
                    viewportSize: viewportSize,
                    isDoubleSpreadSlot: isDoubleSlot
                )
                return (pIdx, natural, display)
            }

            let interPageGap = isDoubleSlot ? doubleSpreadPageGap : 0
            let totalWidth = pageSizes.reduce(0.0) { $0 + Double($1.display.width) } + interPageGap
            let spreadHeight = pageSizes.reduce(0.0) { max($0, Double($1.display.height)) }
            let spreadTopDocY = resolvedTopPad + offsets[spreadIndex]
            let spreadLeftX = (viewportW - totalWidth) * 0.5

            var cursorX = spreadLeftX
            var pageQuads: [PageQuadLayout] = []
            pageQuads.reserveCapacity(pageSizes.count)

            for item in pageSizes {
                let pageY = spreadTopDocY + (spreadHeight - Double(item.display.height)) * 0.5
                let docRect = CGRect(
                    x: cursorX,
                    y: pageY,
                    width: Double(item.display.width),
                    height: Double(item.display.height)
                )
                let viewRect = CGRect(
                    x: docRect.origin.x,
                    y: docRect.origin.y - scrollTop,
                    width: docRect.size.width,
                    height: docRect.size.height
                )
                pageQuads.append(
                    PageQuadLayout(
                        pageIndex: item.pageIndex,
                        spreadIndex: spreadIndex,
                        documentFrame: docRect,
                        viewportFrame: viewRect,
                        naturalSize: item.natural
                    )
                )
                cursorX += Double(item.display.width) + interPageGap
            }

            let spreadDocRect = CGRect(
                x: spreadLeftX,
                y: spreadTopDocY,
                width: totalWidth,
                height: spreadHeight
            )
            let spreadViewRect = CGRect(
                x: spreadDocRect.origin.x,
                y: spreadDocRect.origin.y - scrollTop,
                width: spreadDocRect.size.width,
                height: spreadDocRect.size.height
            )

            results.append(
                SpreadQuadLayout(
                    spreadIndex: spreadIndex,
                    documentFrame: spreadDocRect,
                    viewportFrame: spreadViewRect,
                    pages: pageQuads
                )
            )
        }

        return results
    }

    // MARK: - Scroll Anchor Capture & Restoration

    /// Captures `{ pageIndex, pageOffset, percent }` at the current scroll position.
    public static func readScrollAnchor(
        scrollTop: Double,
        contentHeight: Double,
        viewportHeight: Double,
        offsets: [Double],
        spreads: [[Int]],
        topPad: Double
    ) -> ComicScrollAnchor {
        let maxScroll = max(0, contentHeight - viewportHeight)
        let s = anchorSpread(offsets: offsets, scrollTop: scrollTop - topPad)
        let pageIndex = (s >= 0 && s < spreads.count) ? spreads[s].first : nil
        let spreadStart = (s >= 0 && s < offsets.count) ? offsets[s] : 0
        let pageOffset = max(0, scrollTop - topPad - spreadStart)
        let percent = maxScroll <= 0 ? 0 : max(0, min(1, scrollTop / maxScroll))
        return ComicScrollAnchor(pageIndex: pageIndex, pageOffset: pageOffset, percent: percent)
    }

    /// Resolves the exact `scrollTop` that restores `anchor` after a viewport resize or layout recompute.
    public static func resolveScrollTop(
        for anchor: ComicScrollAnchor,
        contentHeight: Double,
        viewportHeight: Double,
        offsets: [Double],
        spreadOfPage: [Int],
        topPad: Double
    ) -> Double {
        let maxScroll = max(0, contentHeight - viewportHeight)
        if let pageIndex = anchor.pageIndex,
           pageIndex >= 0,
           pageIndex < spreadOfPage.count {
            let spreadIndex = spreadOfPage[pageIndex]
            if spreadIndex >= 0 && spreadIndex < offsets.count {
                let target = topPad + offsets[spreadIndex] + (anchor.pageOffset ?? 0)
                return max(0, min(maxScroll, target))
            }
        }
        return max(0, min(maxScroll, anchor.percent * maxScroll))
    }
}
