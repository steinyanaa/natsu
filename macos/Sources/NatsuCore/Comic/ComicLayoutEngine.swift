import Foundation

/// A single image entry discovered inside a CBZ, ZIP, CBR, or RAR archive.
public struct ComicPageEntry: Identifiable, Equatable, Hashable, Sendable {
    public let id: Int
    public let index: Int
    public let name: String
    public let mimeType: String

    public init(index: Int, name: String, mimeType: String? = nil) {
        self.id = index
        self.index = index
        self.name = name
        self.mimeType = mimeType ?? ComicLayoutEngine.mimeType(for: name)
    }
}

/// A spread slot displayed in the comic viewport (1 page for single/webtoon/wide/cover, up to 2 for double).
public struct ComicSpread: Identifiable, Equatable, Hashable, Sendable {
    /// Stable identifier anchored to the spread's leading page index (`pages[0]`).
    public let id: Int
    public let spreadIndex: Int
    public let pages: [Int]

    public var firstPageIndex: Int { pages[0] }
    public var isDouble: Bool { pages.count > 1 }

    public init(spreadIndex: Int, pages: [Int]) {
        precondition(!pages.isEmpty, "ComicSpread must contain at least one page index.")
        self.id = pages[0]
        self.spreadIndex = spreadIndex
        self.pages = pages
    }

    /// Returns the page indices in left-to-right visual order for rendering.
    /// In RTL double-page spreads, the first page appears on the right and the second on the left.
    public func orderedPages(rtl: Bool) -> [Int] {
        guard rtl, pages.count > 1 else { return pages }
        return Array(pages.reversed())
    }
}

/// Pure comic archive entry filtering, natural sorting, wide-page detection, and spread grouping.
/// Mirrors `src/readers/comic.ts:L27-L41`, `src/reader/comicLayout.ts:L15-L43`,
/// and `src/reader/ComicPane.tsx:L182-L197`.
public enum ComicLayoutEngine {
    /// Supported comic image file extensions (case-insensitive), matching `src/readers/comic.ts:L27`.
    public static let supportedImageExtensions: Set<String> = [
        "avif", "bmp", "gif", "jpg", "jpeg", "png", "webp"
    ]

    /// Landscape threshold ratio for isolating cross-page spreads in double layout.
    /// Mirrors `img.naturalWidth > img.naturalHeight * 1.2` in `src/reader/ComicPane.tsx:L186`.
    public static let widePageAspectThreshold: Double = 1.2

    /// Returns true if the archive entry filename has a supported comic image extension.
    public static func isSupportedImageFilename(_ filename: String) -> Bool {
        let ext = (filename as NSString).pathExtension.lowercased()
        guard !ext.isEmpty else { return false }
        return supportedImageExtensions.contains(ext)
    }

    /// Resolves MIME type from filename extension, matching `src/readers/comic.ts:L33-L41`.
    public static func mimeType(for filename: String) -> String {
        let lower = filename.lowercased()
        if lower.hasSuffix(".png") { return "image/png" }
        if lower.hasSuffix(".webp") { return "image/webp" }
        if lower.hasSuffix(".gif") { return "image/gif" }
        if lower.hasSuffix(".avif") { return "image/avif" }
        if lower.hasSuffix(".bmp") { return "image/bmp" }
        return "image/jpeg"
    }

    /// Natural, numeric-aware, case- and diacritic-insensitive string comparison.
    /// Mirrors `a.localeCompare(b, undefined, { numeric: true, sensitivity: "base" })`
    /// in `src/readers/comic.ts:L29-L31`.
    public static func naturalCompare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let primary = lhs.compare(rhs, options: [.numeric, .caseInsensitive, .diacriticInsensitive])
        if primary != .orderedSame {
            return primary
        }
        return lhs.compare(rhs, options: [.numeric])
    }

    /// Naturally sorts an array of archive entry names.
    public static func naturalSort(_ names: [String]) -> [String] {
        names.sorted { naturalCompare($0, $1) == .orderedAscending }
    }

    /// Returns true when a decoded page is clearly landscape (`naturalWidth > naturalHeight * 1.2`).
    public static func isWidePage(naturalWidth: Int, naturalHeight: Int) -> Bool {
        guard naturalWidth > 0, naturalHeight > 0 else { return false }
        return Double(naturalWidth) > Double(naturalHeight) * widePageAspectThreshold
    }

    /// Groups page indices into spreads for the comic reader.
    /// Exact port of `computeSpreads` in `src/reader/comicLayout.ts:L15-L43`.
    public static func computeSpreads(
        pageCount: Int,
        layout: ComicLayout,
        coverSolo: Bool,
        widePages: Set<Int> = []
    ) -> [[Int]] {
        guard pageCount > 0 else { return [] }
        if layout != .double {
            return (0..<pageCount).map { [$0] }
        }

        var result: [[Int]] = []
        result.reserveCapacity((pageCount + 1) / 2)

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

    /// Builds `ComicSpread` models from `computeSpreads`.
    public static func buildSpreads(
        pageCount: Int,
        layout: ComicLayout,
        coverSolo: Bool,
        widePages: Set<Int> = []
    ) -> [ComicSpread] {
        let groups = computeSpreads(
            pageCount: pageCount,
            layout: layout,
            coverSolo: coverSolo,
            widePages: layout == .double ? widePages : []
        )
        return groups.enumerated().map { index, pages in
            ComicSpread(spreadIndex: index, pages: pages)
        }
    }

    /// Builds a lookup table mapping each `pageIndex` (`0..<pageCount`) to its spread index.
    public static func spreadIndexByPage(spreads: [[Int]], pageCount: Int) -> [Int] {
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
