import Foundation

// MARK: - Search Models (matching src/reader/searchChapters.ts:L1-L20)

public struct SearchableChapter: Codable, Sendable, Equatable {
    public var id: String
    public var title: String?
    public var plainText: String?

    public init(id: String, title: String? = nil, plainText: String? = nil) {
        self.id = id
        self.title = title
        self.plainText = plainText
    }
}

public struct ChapterSearchResult: Codable, Sendable, Equatable {
    public var chapterId: String
    public var chapterTitle: String
    public var chapterIndex: Int
    public var snippet: String
    public var matchOffset: Int
    public var matchLength: Int

    public init(
        chapterId: String,
        chapterTitle: String,
        chapterIndex: Int,
        snippet: String,
        matchOffset: Int,
        matchLength: Int
    ) {
        self.chapterId = chapterId
        self.chapterTitle = chapterTitle
        self.chapterIndex = chapterIndex
        self.snippet = snippet
        self.matchOffset = matchOffset
        self.matchLength = matchLength
    }
}

public struct ChapterSearchOptions: Sendable, Equatable {
    public var maxResults: Int
    public var maxPerChapter: Int
    public var contextChars: Int

    public init(
        maxResults: Int = 60,
        maxPerChapter: Int = 3,
        contextChars: Int = 60
    ) {
        self.maxResults = maxResults
        self.maxPerChapter = maxPerChapter
        self.contextChars = contextChars
    }
}

// MARK: - Background NFKC Full-Book Search Service

/// Background NFKC-normalized chapter search executing in a Swift Concurrency `TaskGroup` off `MainActor`.
/// Matches `src/reader/searchChapters.ts:L22-L71` with instant cancellation via `Task.isCancelled`.
public struct ChapterSearchService: Sendable {
    public init() {}

    /// Normalizes a string using Unicode NFKC (`precomposedStringWithCompatibilityMapping`).
    public static func normalizeNFKC(_ input: String) -> String {
        input.precomposedStringWithCompatibilityMapping
    }

    /// Searches all chapters concurrently using `withTaskGroup`, returning deterministic chapter-ordered results
    /// capped at `options.maxPerChapter` per chapter and `options.maxResults` total.
    public func search(
        chapters: [SearchableChapter],
        query: String,
        options: ChapterSearchOptions = ChapterSearchOptions()
    ) async -> [ChapterSearchResult] {
        let normalizedQuery = Self.normalizeNFKC(query)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        guard !normalizedQuery.isEmpty,
              options.maxResults > 0,
              options.maxPerChapter > 0,
              !chapters.isEmpty else {
            return []
        }

        if Task.isCancelled {
            return []
        }

        let queryChars = Array(normalizedQuery)
        let queryLength = queryChars.count

        // Run chapter scanning off MainActor in a concurrent TaskGroup.
        let perChapterResults: [(Int, [ChapterSearchResult])] = await withTaskGroup(
            of: (Int, [ChapterSearchResult]).self
        ) { group in
            for (chapterIndex, chapter) in chapters.enumerated() {
                if Task.isCancelled {
                    group.cancelAll()
                    return []
                }

                group.addTask {
                    if Task.isCancelled {
                        return (chapterIndex, [])
                    }
                    let matches = Self.searchSingleChapter(
                        chapter: chapter,
                        chapterIndex: chapterIndex,
                        normalizedQuery: normalizedQuery,
                        queryLength: queryLength,
                        options: options
                    )
                    return (chapterIndex, matches)
                }
            }

            var collected: [(Int, [ChapterSearchResult])] = []
            collected.reserveCapacity(chapters.count)

            for await entry in group {
                if Task.isCancelled {
                    group.cancelAll()
                    return []
                }
                if !entry.1.isEmpty {
                    collected.append(entry)
                }
            }
            return collected
        }

        if Task.isCancelled {
            return []
        }

        // Preserve deterministic chapter order and apply global maxResults cap.
        let ordered = perChapterResults.sorted { $0.0 < $1.0 }
        var finalResults: [ChapterSearchResult] = []
        finalResults.reserveCapacity(min(options.maxResults, ordered.count * options.maxPerChapter))

        for (_, matches) in ordered {
            if Task.isCancelled {
                return []
            }
            for match in matches {
                finalResults.append(match)
                if finalResults.count >= options.maxResults {
                    return finalResults
                }
            }
        }

        return finalResults
    }

    private static func searchSingleChapter(
        chapter: SearchableChapter,
        chapterIndex: Int,
        normalizedQuery: String,
        queryLength: Int,
        options: ChapterSearchOptions
    ) -> [ChapterSearchResult] {
        guard let rawText = chapter.plainText, !rawText.isEmpty else {
            return []
        }

        let text = normalizeNFKC(rawText)
        let textChars = Array(text)
        let lowerChars = Array(text.lowercased())
        let queryChars = Array(normalizedQuery)

        // Fast path when lowercasing preserves character count (true for CJK, Latin, full/half-width).
        let useIndexedSearch = lowerChars.count == textChars.count
        let chapterTitle: String
        if let title = chapter.title, !title.isEmpty {
            chapterTitle = title
        } else {
            chapterTitle = "第 \(chapterIndex + 1) 章"
        }

        var results: [ChapterSearchResult] = []
        results.reserveCapacity(options.maxPerChapter)

        if useIndexedSearch {
            var pos = 0
            let limit = lowerChars.count - queryLength
            while pos <= limit && results.count < options.maxPerChapter {
                if Task.isCancelled {
                    return []
                }

                if matchesAt(haystack: lowerChars, needle: queryChars, offset: pos) {
                    let start = max(0, pos - options.contextChars)
                    let end = min(textChars.count, pos + queryLength + options.contextChars)
                    let snippet = String(textChars[start..<end])
                    results.append(
                        ChapterSearchResult(
                            chapterId: chapter.id,
                            chapterTitle: chapterTitle,
                            chapterIndex: chapterIndex,
                            snippet: snippet,
                            matchOffset: pos - start,
                            matchLength: queryLength
                        )
                    )
                    pos += queryLength
                } else {
                    pos += 1
                }
            }
        } else {
            // Fallback for rare Unicode characters whose lowercased form changes grapheme count.
            var searchStart = text.startIndex
            while searchStart < text.endIndex && results.count < options.maxPerChapter {
                if Task.isCancelled {
                    return []
                }
                guard let range = text.range(
                    of: normalizedQuery,
                    options: [.caseInsensitive],
                    range: searchStart..<text.endIndex
                ) else {
                    break
                }

                let idx = text.distance(from: text.startIndex, to: range.lowerBound)
                let matchedLen = text.distance(from: range.lowerBound, to: range.upperBound)
                let start = max(0, idx - options.contextChars)
                let end = min(textChars.count, idx + matchedLen + options.contextChars)
                let snippet = String(textChars[start..<end])

                results.append(
                    ChapterSearchResult(
                        chapterId: chapter.id,
                        chapterTitle: chapterTitle,
                        chapterIndex: chapterIndex,
                        snippet: snippet,
                        matchOffset: idx - start,
                        matchLength: matchedLen
                    )
                )
                searchStart = range.upperBound
            }
        }

        return results
    }

    @inline(__always)
    private static func matchesAt(haystack: [Character], needle: [Character], offset: Int) -> Bool {
        for i in 0..<needle.count {
            if haystack[offset + i] != needle[i] {
                return false
            }
        }
        return true
    }
}

/// Coordinates live search queries so typing a new query cancels any previous in-flight search immediately.
public actor ChapterSearchCoordinator {
    private let service: ChapterSearchService
    private var activeTask: Task<[ChapterSearchResult], Never>?

    public init(service: ChapterSearchService = ChapterSearchService()) {
        self.service = service
    }

    public func cancelCurrentSearch() {
        activeTask?.cancel()
        activeTask = nil
    }

    public func search(
        chapters: [SearchableChapter],
        query: String,
        options: ChapterSearchOptions = ChapterSearchOptions()
    ) async -> [ChapterSearchResult] {
        activeTask?.cancel()
        let service = self.service
        let task = Task.detached(priority: .userInitiated) {
            await service.search(chapters: chapters, query: query, options: options)
        }
        activeTask = task
        return await task.value
    }
}
