import Foundation

/// Pure variable-height virtualization offset model and fit-mode calculator for the comic reader.
/// Mirrors `src/reader/pagedVirtual.ts:L12-L83` and `src/reader/ComicPane.tsx:L63-L180`.
public struct ComicVirtualLayout: Equatable, Sendable {
    /// Shared row gap (pt) between spreads in non-webtoon modes.
    public static let pagedGridGap: Double = 28
    /// Shared top padding (pt) above the first spread in non-webtoon modes.
    public static let pagedGridTopPad: Double = 82
    /// Minimum measured height delta (pt) required to trigger a layout offset recomputation.
    public static let heightMeasurementEpsilon: Double = 1.0
    /// Manual zoom bounds matching `ComicPane.tsx:L481-L489` (45% to 180%).
    public static let manualScaleMin: Double = 0.45
    public static let manualScaleMax: Double = 1.80

    public private(set) var measuredHeights: [Int: Double]
    public let spreadCount: Int
    public let gap: Double
    public let topPad: Double
    public let estimatedHeight: Double

    public init(
        spreadCount: Int,
        layout: ComicLayout,
        fit: ComicFitMode,
        viewportHeight: Double,
        manualScale: Double = 1.0,
        measuredHeights: [Int: Double] = [:]
    ) {
        self.spreadCount = max(0, spreadCount)
        self.gap = layout == .webtoon ? 0 : Self.pagedGridGap
        self.topPad = layout == .webtoon ? 0 : Self.pagedGridTopPad
        self.estimatedHeight = Self.estimateContentHeight(
            fit: fit,
            layout: layout,
            viewportHeight: viewportHeight,
            manualScale: manualScale
        )
        self.measuredHeights = measuredHeights
    }

    /// Computes the per-spread content height estimate before images decode.
    /// Mirrors `estimateContentHeight` in `src/reader/ComicPane.tsx:L100-L105`.
    public static func estimateContentHeight(
        fit: ComicFitMode,
        layout: ComicLayout,
        viewportHeight: Double,
        manualScale: Double = 1.0
    ) -> Double {
        let clampedScale = fit == .manual ? clampManualScale(manualScale) : 1.0
        let safeViewportH = max(1, viewportHeight)
        if fit == .height {
            return max(360, safeViewportH - 20)
        }
        if layout == .webtoon {
            return (safeViewportH * 0.9).rounded()
        }
        if layout == .double {
            return (640 * clampedScale).rounded()
        }
        return (1120 * clampedScale).rounded()
    }

    public static func clampManualScale(_ scale: Double) -> Double {
        guard scale.isFinite else { return 1.0 }
        return max(manualScaleMin, min(manualScaleMax, scale))
    }

    /// Whether page snapping is active for the current layout/fit combination.
    /// Mirrors `ComicPane.tsx:L63`.
    public static func shouldSnapToPage(
        mangaSnapToPage: Bool,
        layout: ComicLayout,
        fit: ComicFitMode
    ) -> Bool {
        mangaSnapToPage && layout != .webtoon && fit != .manual
    }

    /// Updates the measured height for a spread if the delta exceeds 1 pt.
    /// Returns `true` when the height changed and offsets should be recomputed.
    @discardableResult
    public mutating func recordMeasuredHeight(_ height: Double, forSpread spreadIndex: Int) -> Bool {
        guard spreadIndex >= 0, spreadIndex < spreadCount, height.isFinite, height > 0 else {
            return false
        }
        if let prev = measuredHeights[spreadIndex], abs(prev - height) <= Self.heightMeasurementEpsilon {
            return false
        }
        measuredHeights[spreadIndex] = height
        return true
    }

    /// Clears all measured heights (e.g., when layout, fit mode, scale, or coverSolo changes).
    public mutating func resetMeasurements() {
        measuredHeights.removeAll(keepingCapacity: true)
    }

    /// Current height for a spread (measured if available, otherwise estimated).
    public func height(forSpread spreadIndex: Int) -> Double {
        measuredHeights[spreadIndex] ?? estimatedHeight
    }

    /// Prefix-sum offsets for all spreads, length `spreadCount + 1`.
    public func offsets() -> [Double] {
        guard spreadCount > 0 else { return [0] }
        let heights = (0..<spreadCount).map { measuredHeights[$0] ?? estimatedHeight }
        return Self.cumulativeOffsets(heights: heights, gap: gap)
    }

    /// Total document height including topPad and bottom breathing space.
    public func totalDocumentHeight(offsets: [Double], bottomPad: Double = 0) -> Double {
        let contentHeight = offsets.last ?? 0
        return topPad + contentHeight + max(0, bottomPad)
    }

    // MARK: - Pure prefix-sum & binary search primitives (pagedVirtual.ts parity)

    /// Prefix sums of spread heights with optional inter-item gap;
    /// length is `heights.count + 1`, leading `0`.
    /// Mirrors `cumulativeOffsets` in `src/reader/pagedVirtual.ts:L22-L31`.
    public static func cumulativeOffsets(heights: [Double], gap: Double = 0) -> [Double] {
        var offsets = Array(repeating: 0.0, count: heights.count + 1)
        let itemGap = max(0, gap)
        for i in 0..<heights.count {
            let trailingGap = i < heights.count - 1 ? itemGap : 0
            offsets[i + 1] = offsets[i] + max(0, heights[i]) + trailingGap
        }
        return offsets
    }

    /// Largest spread index `s` with `offsets[s] <= value`, clamped to `[0, n-1]`.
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
    /// `overscan` spreads on each side and clamped. Returns `(0, -1)` when empty.
    /// Mirrors `findSpreadRange` in `src/reader/pagedVirtual.ts:L57-L78`.
    public static func findSpreadRange(
        offsets: [Double],
        top: Double,
        bottom: Double,
        overscan: Int
    ) -> (start: Int, end: Int) {
        let n = offsets.count - 1
        guard n > 0 else { return (0, -1) }

        var start = 0
        while start < n - 1 && offsets[start + 1] <= top {
            start += 1
        }

        var end = lowerSpread(offsets: offsets, value: bottom)
        if offsets[end] >= bottom && end > 0 {
            end -= 1
        }

        let pad = max(0, overscan)
        start = max(0, start - pad)
        end = min(n - 1, end + pad)
        if end < start {
            end = start
        }
        return (start, end)
    }

    /// Index of the spread containing `scrollTop`, clamped to `[0, n-1]`.
    /// Mirrors `anchorSpread` in `src/reader/pagedVirtual.ts:L81-L83`.
    public static func anchorSpread(offsets: [Double], scrollTop: Double) -> Int {
        lowerSpread(offsets: offsets, value: scrollTop)
    }

    /// Computes the display size for a page inside a spread slot given the active fit mode.
    public static func fittedPageSize(
        naturalSize: CGSize,
        containerSize: CGSize,
        fit: ComicFitMode,
        layout: ComicLayout,
        pagesInSpread: Int,
        manualScale: Double
    ) -> CGSize {
        let natW = max(1.0, Double(naturalSize.width))
        let natH = max(1.0, Double(naturalSize.height))
        let horizontalPad = layout == .webtoon ? 0.0 : 32.0
        let verticalPad = layout == .webtoon ? 0.0 : 120.0
        let interPageGap = pagesInSpread > 1 ? 4.0 : 0.0
        let availTotalW = max(120.0, Double(containerSize.width) - horizontalPad)
        let availSlotW = max(80.0, (availTotalW - interPageGap) / Double(max(1, pagesInSpread)))
        let availH = max(160.0, Double(containerSize.height) - verticalPad)

        let scale: Double
        switch fit {
        case .width:
            scale = availSlotW / natW
        case .height:
            scale = min(availSlotW / natW, availH / natH)
        case .page:
            scale = min(availSlotW / natW, availH / natH)
        case .original:
            scale = 1.0
        case .manual:
            let zoom = clampManualScale(manualScale)
            scale = (availSlotW / natW) * zoom
        }

        let safeScale = max(0.05, scale)
        return CGSize(
            width: (natW * safeScale).rounded(),
            height: (natH * safeScale).rounded()
        )
    }
}
