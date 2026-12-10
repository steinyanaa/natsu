import Foundation

/// Snapshot produced by a format-specific rendering engine (EPUB, PDF, CBZ, MOBI, TXT).
/// Core parsing/rendering internals plug into the SwiftUI scene shell through this protocol.
public struct ReaderDocumentSnapshot: Equatable, Sendable {
    public var bookId: BookRecord.ID
    public var title: String
    public var author: String?
    public var format: BookFormat
    public var totalPages: Int
    public var toc: [TocItem]
    public var chapters: [TextChapter]

    public init(
        bookId: BookRecord.ID,
        title: String,
        author: String? = nil,
        format: BookFormat,
        totalPages: Int,
        toc: [TocItem],
        chapters: [TextChapter]
    ) {
        self.bookId = bookId
        self.title = title
        self.author = author
        self.format = format
        self.totalPages = max(1, totalPages)
        self.toc = toc
        self.chapters = chapters
    }
}

public struct ReaderSearchMatch: Identifiable, Equatable, Sendable {
    public var id: String
    public var chapterId: String
    public var chapterTitle: String
    public var pageIndex: Int
    public var excerpt: String

    public init(
        id: String = UUID().uuidString,
        chapterId: String,
        chapterTitle: String,
        pageIndex: Int,
        excerpt: String
    ) {
        self.id = id
        self.chapterId = chapterId
        self.chapterTitle = chapterTitle
        self.pageIndex = pageIndex
        self.excerpt = excerpt
    }
}

/// Bridge protocol connecting Natsu's EPUB, PDF, CBZ, MOBI, and TXT engines
/// to the multi-window macOS SwiftUI Reader shell.
public protocol ReaderEngineProtocol: Sendable {
    func supportedFormats() -> Set<BookFormat>
    func loadDocument(for book: BookRecord) async throws -> ReaderDocumentSnapshot
    func search(query: String, in snapshot: ReaderDocumentSnapshot) -> [ReaderSearchMatch]
}

/// Default reader engine adapter that hydrates sample/local text chapters and
/// delegates format-specific binary decoding to pluggable engines.
public struct DefaultReaderEngine: ReaderEngineProtocol {
    public init() {}

    public func supportedFormats() -> Set<BookFormat> {
        Set(BookFormat.allCases)
    }

    public func loadDocument(for book: BookRecord) async throws -> ReaderDocumentSnapshot {
        if let url = book.fileURL, book.format == .txt,
           let rawText = try? String(contentsOf: url, encoding: .utf8),
           !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let paragraphs = rawText
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let chapter = TextChapter(
                id: "ch-1",
                title: book.title,
                paragraphs: paragraphs.isEmpty ? [rawText] : paragraphs,
                estimatedReadingMinutes: max(1, paragraphs.count / 4)
            )
            let toc = [TocItem(id: chapter.id, label: chapter.title, pageIndex: 1)]
            return ReaderDocumentSnapshot(
                bookId: book.id,
                title: book.title,
                author: book.author,
                format: book.format,
                totalPages: max(1, paragraphs.count),
                toc: toc,
                chapters: [chapter]
            )
        }

        // Provide structured chapters for preview/fallback when engine delegate is not yet attached.
        let chapters: [TextChapter] = [
            TextChapter(
                id: "ch-1",
                title: "1. Hamburg Airport",
                paragraphs: [
                    "The plane descended through a cool grey mist as the cabin lights dimmed for landing.",
                    "Memories surfaced quietly, like melodies overheard from an open window across a courtyard."
                ],
                estimatedReadingMinutes: 9
            ),
            TextChapter(
                id: "ch-2",
                title: "2. The Dormitory",
                paragraphs: [
                    "Morning sunlight pooled along the narrow corridor, catching dust motes above the wooden floorboards.",
                    "A stack of paperbacks rested beside the radio, corners softened from years of late-night reading."
                ],
                estimatedReadingMinutes: 11
            ),
            TextChapter(
                id: "ch-3",
                title: "3. Sunday Walk",
                paragraphs: [
                    "We walked from the station without checking a map, letting the quiet residential lanes decide our direction.",
                    "By noon the breeze carried the scent of cedar and roasted coffee from the corner shop."
                ],
                estimatedReadingMinutes: 10
            ),
            TextChapter(
                id: "ch-4",
                title: "4. Autumn in Tokyo",
                paragraphs: [
                    "The afternoon light slanted through the tall windows of the university library, casting long, quiet rectangles across the oak tables. Outside, the ginkgo trees had begun to turn a pale, luminous gold, their fan-shaped leaves drifting down onto the damp pavement.",
                    "I opened the hardcover edition she had lent me the week before. Between pages eighty-four and eighty-five, a pressed maple leaf rested like a fragile bookmark, its edges still faintly crimson.",
                    "“You always read as if you’re trying to memorize the air in the room,” she had said once, sitting across from me at the small café near Waseda. Perhaps she was right. Words had a way of anchoring a season long after the rain had washed the streets clean.",
                    "I turned the page, listening to the distant hum of the Yamanote Line and the soft rustle of paper."
                ],
                estimatedReadingMinutes: 12
            ),
            TextChapter(
                id: "ch-5",
                title: "5. The Record Shop",
                paragraphs: [
                    "Rows of vinyl sleeves lined the narrow aisles, each labeled in neat hand-lettered ink.",
                    "A quiet jazz trio played from a pair of warm bookshelf speakers near the counter."
                ],
                estimatedReadingMinutes: 8
            ),
            TextChapter(
                id: "ch-6",
                title: "6. Winter Solstice",
                paragraphs: [
                    "Dusk arrived early that December, turning the glass storefronts along the avenue into glowing lanterns.",
                    "Inside the café, steam rose from two ceramic cups while the first flakes of snow drifted past the window."
                ],
                estimatedReadingMinutes: 14
            )
        ]

        let totalPages = book.progress?.total ?? 280
        let toc = chapters.enumerated().map { index, chapter in
            let page = max(1, Int((Double(index) / Double(max(1, chapters.count))) * Double(totalPages)) + 1)
            return TocItem(id: chapter.id, label: chapter.title, pageIndex: page)
        }

        return ReaderDocumentSnapshot(
            bookId: book.id,
            title: book.title,
            author: book.author,
            format: book.format,
            totalPages: totalPages,
            toc: toc,
            chapters: chapters
        )
    }

    public func search(query: String, in snapshot: ReaderDocumentSnapshot) -> [ReaderSearchMatch] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return [] }

        var matches: [ReaderSearchMatch] = []
        for (chapterIndex, chapter) in snapshot.chapters.enumerated() {
            for (paragraphIndex, paragraph) in chapter.paragraphs.enumerated() {
                if paragraph.lowercased().contains(normalized) {
                    let pageEstimate = max(
                        1,
                        Int((Double(chapterIndex) / Double(max(1, snapshot.chapters.count))) * Double(snapshot.totalPages)) + paragraphIndex + 1
                    )
                    matches.append(
                        ReaderSearchMatch(
                            id: "\(chapter.id)-\(paragraphIndex)",
                            chapterId: chapter.id,
                            chapterTitle: chapter.title,
                            pageIndex: min(snapshot.totalPages, pageEstimate),
                            excerpt: paragraph
                        )
                    )
                }
            }
        }
        return matches
    }
}
