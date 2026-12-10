import Foundation

/// Pure spread grouping and wide-page realignment logic for the native comic reader.
/// Mirrors `src/reader/comicLayout.ts:L15-L43` and `src/reader/ComicPane.tsx:L68-L76,L182-L194`.
public struct ComicSpreadLayout: Equatable, Sendable {
    /// Aspect ratio threshold above which a decoded page is treated as a cross-page
    /// landscape spread (`naturalWidth > naturalHeight * 1.2`).
    public static let widePageAspectThreshold: Double = 1.2

    public let pageCount: Int
    public let layout: ComicLayout
    public let coverSolo: Bool
    public let widePages: Set<Int>
    public let spreads: [[Int]]
    public let spreadOfPage: [Int]

    public init(
        pageCount: Int,
        layout: ComicLayout,
        coverSolo: Bool,
        widePages: Set<Int> = []
    ) {
        let clampedCount = max(0, pageCount)
        self.pageCount = clampedCount
        self.layout = layout
        self.coverSolo = coverSolo
        self.widePages = widePages
        let computed = Self.computeSpreads(
            pageCount: clampedCount,
            layout: layout,
            coverSolo: coverSolo,
            widePages: layout == .double ? widePages : nil
        )
        self.spreads = computed
        self.spreadOfPage = Self.buildSpreadIndexMap(spreads: computed, pageCount: clampedCount)
    }

    /// Groups 0-based page indices into spreads.
    ///
    /// - Non-`double` layouts (`single`, `webtoon`) render one page per spread.
    /// - `double` layout pairs pages two-up. When `coverSolo` is true, page 0 stands alone
    ///   and subsequent pages pair from index 1; a trailing odd page is shown solo.
    /// - Pages in `widePages` always occupy their own solo spread so double-page artwork is
    ///   never split across two facing slots, and pairing realigns immediately after them.
    public static func computeSpreads(
        pageCount: Int,
        layout: ComicLayout,
        coverSolo: Bool,
        widePages: Set<Int>? = nil
    ) -> [[Int]] {
        guard pageCount > 0 else { return [] }
        guard layout == .double else {
            return (0..<pageCount).map { [$0] }
        }

        let isWide: (Int) -> Bool = { index in
            widePages?.contains(index) ?? false
        }

        var result: [[Int]] = []
        result.reserveCapacity((pageCount / 2) + 2)
        var i = 0
        if coverSolo {
            result.append([0])
            i = 1
        }

        while i < pageCount {
            if !isWide(i), i + 1 < pageCount, !isWide(i + 1) {
                result.append([i, i + 1])
                i += 2
            } else {
                result.append([i])
                i += 1
            }
        }
        return result
    }

    /// Returns `true` when decoded pixel dimensions indicate a cross-page landscape spread.
    public static func isWidePage(naturalWidth: Double, naturalHeight: Double) -> Bool {
        guard naturalWidth > 0, naturalHeight > 0 else { return false }
        return naturalWidth > naturalHeight * widePageAspectThreshold
    }

    /// Returns `true` when decoded pixel dimensions indicate a cross-page landscape spread.
    public static func isWidePage(naturalWidth: Int, naturalHeight: Int) -> Bool {
        isWidePage(naturalWidth: Double(naturalWidth), naturalHeight: Double(naturalHeight))
    }

    /// Returns the left-to-right visual display order of pages within a spread,
    /// reversing two-page spreads when reading right-to-left (RTL).
    public static func visualPageOrder(for spread: [Int], direction: ReadingDirection) -> [Int] {
        guard direction == .rtl, spread.count > 1 else {
            return spread
        }
        return Array(spread.reversed())
    }

    /// Returns a new layout realigned after registering a newly decoded landscape page.
    /// Returns `self` unchanged if the page was already marked wide or out of bounds.
    public func registeringWidePage(_ pageIndex: Int) -> ComicSpreadLayout {
        guard pageIndex >= 0, pageIndex < pageCount, !widePages.contains(pageIndex) else {
            return self
        }
        var nextWide = widePages
        nextWide.insert(pageIndex)
        return ComicSpreadLayout(
            pageCount: pageCount,
            layout: layout,
            coverSolo: coverSolo,
            widePages: nextWide
        )
    }

    /// Maps a 0-based page index to its containing spread index.
    public func spreadIndex(forPage pageIndex: Int) -> Int? {
        guard pageIndex >= 0, pageIndex < spreadOfPage.count else { return nil }
        return spreadOfPage[pageIndex]
    }

    /// Returns the leading (first) page index for a given spread index.
    public func firstPageIndex(forSpread spreadIndex: Int) -> Int? {
        guard spreadIndex >= 0, spreadIndex < spreads.count else { return nil }
        return spreads[spreadIndex].first
    }

    public static func buildSpreadIndexMap(spreads: [[Int]], pageCount: Int) -> [Int] {
        guard pageCount > 0 else { return [] }
        var map = Array(repeating: 0, count: pageCount)
        for (spreadIndex, spread) in spreads.enumerated() {
            for page in spread where page >= 0 && page < pageCount {
                map[page] = spreadIndex
            }
        }
        return map
    }
}
