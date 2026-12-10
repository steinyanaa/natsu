import Foundation

/// Pure layout scale and progress calculator for native PDFKit reading.
/// Mirrors `src/reader/PdfPane.tsx:L130-L295`.
public enum PdfFitCalculator {
    public static let horizontalPadding: Double = 36
    public static let verticalPadding: Double = 28
    public static let autoScaleMin: Double = 0.3
    public static let autoScaleMax: Double = 3.0
    public static let manualScaleMin: Double = 0.55
    public static let manualScaleMax: Double = 2.2

    public static func computeScale(
        fit: ComicFitMode,
        pageSize: CGSize,
        containerSize: CGSize,
        manualScale: Double
    ) -> Double {
        switch fit {
        case .manual:
            return clamp(manualScale, min: manualScaleMin, max: manualScaleMax)
        case .original:
            return 1.0
        case .width, .height, .page:
            let pageW = max(1, Double(pageSize.width))
            let pageH = max(1, Double(pageSize.height))
            let availW = max(120, Double(containerSize.width) - horizontalPadding)
            let availH = max(120, Double(containerSize.height) - verticalPadding)

            let raw: Double
            switch fit {
            case .width:
                raw = availW / pageW
            case .height:
                raw = availH / pageH
            case .page:
                raw = min(availW / pageW, availH / pageH)
            default:
                raw = 1.0
            }

            return clamp(raw, min: autoScaleMin, max: autoScaleMax)
        }
    }

    public static func progress(
        pageIndex: Int,
        pageCount: Int,
        pageOffset: Double,
        scrollOffset: Double,
        maxScrollOffset: Double
    ) -> ReaderProgress {
        let safePageCount = max(1, pageCount)
        let clampedPage = max(0, min(safePageCount - 1, pageIndex))
        let percent: Double
        if maxScrollOffset > 0 {
            percent = clamp(scrollOffset / maxScrollOffset, min: 0, max: 1)
        } else if safePageCount > 1 {
            percent = clamp(Double(clampedPage) / Double(safePageCount - 1), min: 0, max: 1)
        } else {
            percent = 0
        }

        return ReaderProgress(
            kind: .page,
            current: scrollOffset,
            total: maxScrollOffset,
            percent: percent,
            label: "\(clampedPage + 1) / \(safePageCount)",
            pageIndex: clampedPage,
            pageOffset: max(0, pageOffset)
        )
    }

    private static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        Swift.max(lower, Swift.min(upper, value))
    }
}
