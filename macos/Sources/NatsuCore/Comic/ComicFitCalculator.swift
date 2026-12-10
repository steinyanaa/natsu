import CoreGraphics
import Foundation

/// Pure sizing, placeholder height, manual zoom, and scrubber geometry calculator
/// for the native SwiftUI comic reader.
/// Mirrors `src/reader/ComicPane.tsx:L99-L106, L476-L495` and `src/reader/ComicScrubber.tsx:L31-L84`.
public enum ComicFitCalculator {
    public static let manualScaleMin: Double = 0.45
    public static let manualScaleMax: Double = 1.80
    public static let manualScaleStep: Double = 0.10

    public static let defaultSpreadSpacing: Double = 28.0
    public static let webtoonSpreadSpacing: Double = 0.0
    public static let doublePageGap: Double = 4.0
    public static let horizontalPadding: Double = 24.0
    public static let verticalChromeReserve: Double = 120.0

    public static func clampManualScale(_ scale: Double) -> Double {
        guard scale.isFinite else { return 1.0 }
        return max(manualScaleMin, min(manualScaleMax, scale))
    }

    public static func spreadSpacing(for layout: ComicLayout) -> Double {
        layout == .webtoon ? webtoonSpreadSpacing : defaultSpreadSpacing
    }

    /// Returns whether page snapping is active.
    /// Mirrors `src/reader/ComicPane.tsx:L63`.
    public static func isSnapEnabled(
        mangaSnapToPage: Bool,
        layout: ComicLayout,
        fit: ComicFitMode
    ) -> Bool {
        mangaSnapToPage && layout != .webtoon && fit != .manual
    }

    /// Aspect-estimated placeholder height for an unloaded spread to minimize scroll jitter in `LazyVStack`.
    /// Mirrors `src/reader/ComicPane.tsx:L100-L105`.
    public static func estimatedPlaceholderHeight(
        fit: ComicFitMode,
        layout: ComicLayout,
        manualScale: Double,
        viewportHeight: Double,
        knownAspectRatio: Double? = nil,
        viewportWidth: Double = 900
    ) -> Double {
        let scale = fit == .manual ? clampManualScale(manualScale) : 1.0
        let safeViewportH = max(360, viewportHeight.isFinite ? viewportHeight : 900)
        let safeViewportW = max(240, viewportWidth.isFinite ? viewportWidth : 900)

        if let aspect = knownAspectRatio, aspect.isFinite, aspect > 0.1 {
            let targetWidth = max(160, safeViewportW - horizontalPadding) * scale
            switch fit {
            case .height:
                return max(360, safeViewportH - 20)
            case .page:
                return min(max(360, safeViewportH - verticalChromeReserve), targetWidth / aspect)
            case .width, .manual, .original:
                return max(240, (targetWidth / aspect).rounded())
            }
        }

        if fit == .height {
            return max(360, safeViewportH - 20)
        }
        if layout == .webtoon {
            return (safeViewportH * 0.9).rounded()
        }
        if layout == .double {
            return (640.0 * scale).rounded()
        }
        return (1120.0 * scale).rounded()
    }

    /// Computes the display size for a single page image within a spread slot.
    public static func displaySize(
        naturalWidth: Double,
        naturalHeight: Double,
        fit: ComicFitMode,
        layout: ComicLayout,
        isDoubleSpread: Bool,
        viewportSize: CGSize,
        manualScale: Double
    ) -> CGSize {
        let natW = max(1, naturalWidth)
        let natH = max(1, naturalHeight)
        let aspect = natW / natH

        let padH = layout == .webtoon ? 0.0 : horizontalPadding
        let availTotalW = max(120, Double(viewportSize.width) - padH)
        let slotMaxW = isDoubleSpread ? max(60, (availTotalW - doublePageGap) / 2.0) : availTotalW
        let availH = max(160, Double(viewportSize.height) - (layout == .webtoon ? 0 : verticalChromeReserve))

        switch fit {
        case .width:
            let w = slotMaxW
            return CGSize(width: w, height: w / aspect)

        case .height:
            let h = max(160, Double(viewportSize.height) - 20)
            let w = h * aspect
            if isDoubleSpread && w > slotMaxW {
                return CGSize(width: slotMaxW, height: slotMaxW / aspect)
            }
            return CGSize(width: w, height: h)

        case .page:
            let scale = min(slotMaxW / natW, availH / natH)
            return CGSize(width: natW * scale, height: natH * scale)

        case .original:
            return CGSize(width: natW, height: natH)

        case .manual:
            let clamped = clampManualScale(manualScale)
            let w = slotMaxW * clamped
            return CGSize(width: w, height: w / aspect)
        }
    }

    /// Converts a normalized horizontal track position (`0...1`) into a 0-based page index, respecting RTL.
    /// Mirrors `src/reader/ComicScrubber.tsx:L36-L40`.
    public static func scrubberPageIndex(ratio: Double, pageCount: Int, rtl: Bool) -> Int {
        guard pageCount > 1 else { return 0 }
        let clamped = max(0.0, min(1.0, ratio.isFinite ? ratio : 0.0))
        let seekRatio = rtl ? (1.0 - clamped) : clamped
        let raw = Int((seekRatio * Double(pageCount - 1)).rounded())
        return max(0, min(pageCount - 1, raw))
    }

    /// Converts a 0-based page index into a normalized horizontal track position (`0...1`), respecting RTL.
    /// Mirrors `src/reader/ComicScrubber.tsx:L82-L83`.
    public static func scrubberFillRatio(currentPage: Int, pageCount: Int, rtl: Bool) -> Double {
        guard pageCount > 1 else { return 0 }
        let clampedPage = max(0, min(pageCount - 1, currentPage))
        let raw = Double(clampedPage) / Double(pageCount - 1)
        return rtl ? (1.0 - raw) : raw
    }
}
