import Foundation

/// Pure layout, spread-grouping, and lazy-mounting rules for manga and reflow EPUBs.
/// Mirrors `src/reader/TextPane.tsx:L170-L244`, `L577-L614`, `src/reader/chapterHeight.ts`,
/// and `docs/EPUB_MANGA_READING.md:L1-L47`.
public enum MangaEpubLayoutEngine {
    public static let mangaThreshold: Double = 0.7
    public static let defaultLazyRadius: Int = 2
    public static let prefetchRadiusOffset: Int = 2

    public static func isMangaEpub(format: BookFormat, layouts: [ChapterLayout]) -> Bool {
        guard format == .epub, !layouts.isEmpty else {
            return false
        }
        let fixedOrVerticalCount = layouts.filter { $0 == .fixed || $0 == .vertical }.count
        return Double(fixedOrVerticalCount) / Double(layouts.count) >= mangaThreshold
    }

    public static func isMangaEpub(document: ParsedTextDocument) -> Bool {
        isMangaEpub(format: document.format, layouts: document.chapters.map(\.layout))
    }

    public static func effectiveReaderMode(isMangaEpub: Bool, preferred: ReaderMode) -> ReaderMode {
        isMangaEpub ? .scroll : preferred
    }

    public static func effectiveReadingFocus(isMangaEpub: Bool, preferred: Bool) -> Bool {
        preferred && !isMangaEpub
    }

    /// Groups chapter indices into single pages or double-page spreads.
    /// Mirrors `chapterSpreads` in `src/reader/TextPane.tsx:L182-L204`.
    public static func computeChapterSpreads(
        layouts: [ChapterLayout],
        layout: ComicLayout,
        coverSolo: Bool
    ) -> [[Int]] {
        guard !layouts.isEmpty else { return [] }
        guard layout == .double else {
            return layouts.indices.map { [$0] }
        }

        var result: [[Int]] = []
        var index = 0

        if coverSolo {
            result.append([0])
            index = 1
        }

        while index < layouts.count {
            let current = layouts[index]
            let next: ChapterLayout? = (index + 1 < layouts.count) ? layouts[index + 1] : nil
            if current == .fixed && next == .fixed {
                result.append([index, index + 1])
                index += 2
            } else {
                result.append([index])
                index += 1
            }
        }

        return result
    }

    /// Computes which chapter indices should be mounted in the EPUB host.
    /// Enforces `lazyRadius = 2`, spread-level co-mounting, and keeps active footnote target chapters mounted.
    public static func mountedChapterIndices(
        isEpub: Bool,
        activeChapterIndex: Int,
        totalChapters: Int,
        spreads: [[Int]],
        lazyRadius: Int = defaultLazyRadius,
        noteTargetChapterIndex: Int? = nil,
        pinnedNoteChapterIndices: Set<Int> = []
    ) -> Set<Int> {
        guard totalChapters > 0 else { return [] }
        guard isEpub else {
            return Set(0..<totalChapters)
        }

        var mounted: Set<Int> = []
        for spread in spreads {
            let spreadInRange = spread.contains { idx in
                abs(idx - activeChapterIndex) <= lazyRadius ||
                idx == noteTargetChapterIndex ||
                pinnedNoteChapterIndices.contains(idx)
            }
            if spreadInRange {
                for idx in spread where idx >= 0 && idx < totalChapters {
                    mounted.insert(idx)
                }
            }
        }
        return mounted
    }

    /// Returns the inclusive chapter index range for image prefetching (`lazyRadius + 2`).
    public static func imagePrefetchWindow(
        activeChapterIndex: Int,
        totalChapters: Int,
        lazyRadius: Int = defaultLazyRadius
    ) -> ClosedRange<Int>? {
        guard totalChapters > 0 else { return nil }
        let preloadRadius = lazyRadius + prefetchRadiusOffset
        let start = max(0, activeChapterIndex - preloadRadius)
        let end = min(totalChapters - 1, activeChapterIndex + preloadRadius)
        guard start <= end else { return nil }
        return start...end
    }

    /// Extracts internal `natsu-book://` image URLs from chapter HTML for prefetching.
    public static func imageUrlsFromHtml(_ html: String) -> [String] {
        var urls: [String] = []
        var seen: Set<String> = []

        func appendIfBookUrl(_ candidate: String) {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.lowercased().hasPrefix("\(EpubPaths.scheme)://") else { return }
            if seen.insert(trimmed).inserted {
                urls.append(trimmed)
            }
        }

        let attrPattern = #"\b(?:src|href|xlink:href|poster)=["']([^"']+)["']"#
        if let regex = try? NSRegularExpression(pattern: attrPattern, options: [.caseInsensitive]) {
            let ns = html as NSString
            for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
                appendIfBookUrl(ns.substring(with: match.range(at: 1)))
            }
        }

        let srcsetPattern = #"\bsrcset=["']([^"']+)["']"#
        if let regex = try? NSRegularExpression(pattern: srcsetPattern, options: [.caseInsensitive]) {
            let ns = html as NSString
            for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
                let raw = ns.substring(with: match.range(at: 1))
                for part in raw.split(separator: ",") {
                    if let first = part.trimmingCharacters(in: .whitespaces).split(whereSeparator: \.isWhitespace).first {
                        appendIfBookUrl(String(first))
                    }
                }
            }
        }

        let cssUrlPattern = #"url\(\s*(['"]?)(.*?)\1\s*\)"#
        if let regex = try? NSRegularExpression(pattern: cssUrlPattern, options: [.caseInsensitive]) {
            let ns = html as NSString
            for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
                appendIfBookUrl(ns.substring(with: match.range(at: 2)))
            }
        }

        return urls
    }

    /// Estimates unmounted chapter placeholder height. Mirrors `src/reader/chapterHeight.ts`.
    public static func estimateChapterHeight(
        chapter: TextChapter,
        preferences: ReaderPreferences,
        viewportHeight: Double
    ) -> Double {
        if chapter.layout == .fixed, let viewport = chapter.viewport {
            let ratio = viewport.height / max(1, viewport.width)
            let widthBoundHeight = min(preferences.columnWidth, viewport.width) * ratio
            let base = widthBoundHeight > 0 ? widthBoundHeight : viewport.height
            return max(360, min(max(420, viewportHeight - 160), base))
        }

        let strippedLen = EpubSanitizer.stripTags(chapter.html).trimmingCharacters(in: .whitespacesAndNewlines).count
        let plainLen = max(chapter.plainText.count, strippedLen)
        let charsPerLine = max(12.0, floor(preferences.columnWidth / max(12.0, preferences.fontSize)))
        let lineCount = ceil(Double(plainLen) / charsPerLine)
        let textHeight = lineCount * preferences.fontSize * preferences.lineHeight

        let imageCount = countMatches(in: chapter.html, pattern: #"<(?:img|svg|picture|image)\b"#)
        let imageHeight = Double(imageCount) * min(viewportHeight * 0.68, preferences.columnWidth * 0.72)

        let blockCount = countMatches(in: chapter.html, pattern: #"<(?:p|div|section|h[1-6]|li|blockquote)\b"#)
        let blockSpacing = Double(blockCount) * max(4.0, preferences.fontSize * 0.38)

        return max(viewportHeight * 0.62, min(12000.0, textHeight + imageHeight + blockSpacing + 180.0))
    }

    private static func countMatches(in text: String, pattern: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return 0
        }
        return regex.numberOfMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }
}
