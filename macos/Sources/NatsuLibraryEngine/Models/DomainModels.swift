import Foundation

// MARK: - Book Formats

public enum BookFormat: String, Codable, Sendable, CaseIterable, Hashable {
    case epub
    case txt
    case mobi
    case azw3
    case pdf
    case cbz
    case zip
    case cbr
    case rar

    public var isNovel: Bool {
        switch self {
        case .epub, .txt, .mobi, .azw3:
            return true
        case .pdf, .cbz, .zip, .cbr, .rar:
            return false
        }
    }

    public var isComic: Bool {
        switch self {
        case .cbz, .zip, .cbr, .rar:
            return true
        case .epub, .txt, .mobi, .azw3, .pdf:
            return false
        }
    }

    public var coverEligiblePath: CoverEligiblePath? {
        switch self {
        case .epub:
            return .epub
        case .pdf:
            return .pdf
        case .cbz, .zip, .cbr, .rar:
            return .comic
        case .txt, .mobi, .azw3:
            return nil
        }
    }
}

public enum CoverEligiblePath: String, Codable, Sendable, Equatable {
    case epub
    case pdf
    case comic
}

// MARK: - Reader Anchors & Progress

public enum ReaderProgressKind: String, Codable, Sendable, Hashable {
    case text
    case page
    case epub
}

/// Unified reading position anchor emitted by WKWebView, manga, and PDFKit readers.
public struct ReaderAnchor: Codable, Sendable, Equatable, Hashable {
    public var kind: ReaderProgressKind
    public var chapterId: String?
    public var chapterOffset: Double?
    public var pageIndex: Int?
    public var pageOffset: Double?
    public var cfi: String?

    public init(
        kind: ReaderProgressKind,
        chapterId: String? = nil,
        chapterOffset: Double? = nil,
        pageIndex: Int? = nil,
        pageOffset: Double? = nil,
        cfi: String? = nil
    ) {
        self.kind = kind
        self.chapterId = chapterId
        self.chapterOffset = chapterOffset
        self.pageIndex = pageIndex
        self.pageOffset = pageOffset
        self.cfi = cfi
    }

    public static func text(chapterId: String, chapterOffset: Double = 0) -> ReaderAnchor {
        ReaderAnchor(kind: .text, chapterId: chapterId, chapterOffset: chapterOffset)
    }

    public static func page(pageIndex: Int, pageOffset: Double = 0) -> ReaderAnchor {
        ReaderAnchor(kind: .page, pageIndex: pageIndex, pageOffset: pageOffset)
    }

    public static func epub(
        chapterId: String? = nil,
        chapterOffset: Double? = nil,
        cfi: String? = nil
    ) -> ReaderAnchor {
        ReaderAnchor(kind: .epub, chapterId: chapterId, chapterOffset: chapterOffset, cfi: cfi)
    }
}

/// Reading progress model matching `src/types.ts:L34-L46` for JSON compatibility with Electron.
public struct ReaderProgress: Codable, Sendable, Equatable, Hashable {
    public var kind: ReaderProgressKind
    public var current: Double
    public var total: Double?
    public var percent: Double
    public var label: String?
    public var cfi: String?
    public var chapterId: String?
    public var chapterOffset: Double?
    public var pageIndex: Int?
    public var pageOffset: Double?
    public var updatedAt: String

    public init(
        kind: ReaderProgressKind,
        current: Double,
        total: Double? = nil,
        percent: Double,
        label: String? = nil,
        cfi: String? = nil,
        chapterId: String? = nil,
        chapterOffset: Double? = nil,
        pageIndex: Int? = nil,
        pageOffset: Double? = nil,
        updatedAt: String = ISO8601DateUtility.nowString()
    ) {
        self.kind = kind
        self.current = current
        self.total = total
        self.percent = percent
        self.label = label
        self.cfi = cfi
        self.chapterId = chapterId
        self.chapterOffset = chapterOffset
        self.pageIndex = pageIndex
        self.pageOffset = pageOffset
        self.updatedAt = updatedAt
    }

    public init(
        anchor: ReaderAnchor,
        current: Double,
        total: Double? = nil,
        percent: Double,
        label: String? = nil,
        updatedAt: String = ISO8601DateUtility.nowString()
    ) {
        self.init(
            kind: anchor.kind,
            current: current,
            total: total,
            percent: percent,
            label: label,
            cfi: anchor.cfi,
            chapterId: anchor.chapterId,
            chapterOffset: anchor.chapterOffset,
            pageIndex: anchor.pageIndex,
            pageOffset: anchor.pageOffset,
            updatedAt: updatedAt
        )
    }

    public var anchor: ReaderAnchor {
        ReaderAnchor(
            kind: kind,
            chapterId: chapterId,
            chapterOffset: chapterOffset,
            pageIndex: pageIndex,
            pageOffset: pageOffset,
            cfi: cfi
        )
    }
}

// MARK: - Bookmarks & Highlights

public struct Bookmark: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var label: String
    public var progress: ReaderProgress
    public var createdAt: String
    public var note: String?

    public init(
        id: String = UUID().uuidString,
        label: String,
        progress: ReaderProgress,
        createdAt: String = ISO8601DateUtility.nowString(),
        note: String? = nil
    ) {
        self.id = id
        self.label = label
        self.progress = progress
        self.createdAt = createdAt
        self.note = note
    }
}

public enum HighlightColor: String, Codable, Sendable, CaseIterable, Hashable {
    case yellow
    case green
    case blue
    case pink

    public var cssRGBA: String {
        switch self {
        case .yellow: return "rgba(255,235,59,0.45)"
        case .green:  return "rgba(165,214,167,0.45)"
        case .blue:   return "rgba(144,202,249,0.45)"
        case .pink:   return "rgba(244,143,177,0.45)"
        }
    }
}

public struct Highlight: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var chapterId: String
    public var selectedText: String
    public var contextBefore: String
    public var contextAfter: String
    public var color: HighlightColor
    public var note: String?
    public var createdAt: String

    public init(
        id: String = UUID().uuidString,
        chapterId: String,
        selectedText: String,
        contextBefore: String,
        contextAfter: String,
        color: HighlightColor = .yellow,
        note: String? = nil,
        createdAt: String = ISO8601DateUtility.nowString()
    ) {
        self.id = id
        self.chapterId = chapterId
        self.selectedText = selectedText
        self.contextBefore = contextBefore
        self.contextAfter = contextAfter
        self.color = color
        self.note = note
        self.createdAt = createdAt
    }
}

// MARK: - Sessions, Collections & BookRecord

public struct ReadingSession: Codable, Sendable, Equatable, Hashable {
    public var bookId: String
    public var start: String
    public var end: String
    public var charsRead: Int

    public init(bookId: String, start: String, end: String, charsRead: Int) {
        self.bookId = bookId
        self.start = start
        self.end = end
        self.charsRead = charsRead
    }
}

public struct Collection: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var bookIds: [String]
    public var color: String?
    public var createdAt: String

    public init(
        id: String = UUID().uuidString,
        name: String,
        bookIds: [String] = [],
        color: String? = nil,
        createdAt: String = ISO8601DateUtility.nowString()
    ) {
        self.id = id
        self.name = name
        self.bookIds = bookIds
        self.color = color
        self.createdAt = createdAt
    }
}

/// Backward-compatible with both `src/types.ts:L186-L204` (fileUrl) and `electron/ipc/types.ts:L211-L228` (filePath).
public struct BookRecord: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var hash: String
    public var title: String
    public var author: String?
    public var format: BookFormat
    public var fileName: String
    public var fileUrl: String?
    public var filePath: String?
    public var size: Int64
    public var importedAt: String
    public var lastOpenedAt: String?
    public var progress: ReaderProgress?
    public var bookmarks: [Bookmark]
    public var highlights: [Highlight]
    public var coverSeed: Int
    public var coverVersion: String?
    public var readingSessions: [ReadingSession]?
    public var tags: [String]?

    public init(
        id: String,
        hash: String,
        title: String,
        author: String? = nil,
        format: BookFormat,
        fileName: String,
        fileUrl: String? = nil,
        filePath: String? = nil,
        size: Int64,
        importedAt: String = ISO8601DateUtility.nowString(),
        lastOpenedAt: String? = nil,
        progress: ReaderProgress? = nil,
        bookmarks: [Bookmark] = [],
        highlights: [Highlight] = [],
        coverSeed: Int = 1,
        coverVersion: String? = nil,
        readingSessions: [ReadingSession]? = nil,
        tags: [String]? = nil
    ) {
        self.id = id
        self.hash = hash
        self.title = title
        self.author = author
        self.format = format
        self.fileName = fileName
        self.fileUrl = fileUrl
        self.filePath = filePath
        self.size = size
        self.importedAt = importedAt
        self.lastOpenedAt = lastOpenedAt
        self.progress = progress
        self.bookmarks = bookmarks
        self.highlights = highlights
        self.coverSeed = coverSeed
        self.coverVersion = coverVersion
        self.readingSessions = readingSessions
        self.tags = tags
    }

    enum CodingKeys: String, CodingKey {
        case id, hash, title, author, format, fileName, fileUrl, filePath, size
        case importedAt, lastOpenedAt, progress, bookmarks, highlights
        case coverSeed, coverVersion, readingSessions, tags
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.hash = try container.decode(String.self, forKey: .hash)
        self.title = try container.decode(String.self, forKey: .title)
        self.author = try container.decodeIfPresent(String.self, forKey: .author)
        self.format = try container.decode(BookFormat.self, forKey: .format)
        self.fileName = try container.decode(String.self, forKey: .fileName)
        self.fileUrl = try container.decodeIfPresent(String.self, forKey: .fileUrl)
        self.filePath = try container.decodeIfPresent(String.self, forKey: .filePath)
        self.size = try container.decode(Int64.self, forKey: .size)
        self.importedAt = try container.decode(String.self, forKey: .importedAt)
        self.lastOpenedAt = try container.decodeIfPresent(String.self, forKey: .lastOpenedAt)
        self.progress = try container.decodeIfPresent(ReaderProgress.self, forKey: .progress)
        self.bookmarks = try container.decodeIfPresent([Bookmark].self, forKey: .bookmarks) ?? []
        self.highlights = try container.decodeIfPresent([Highlight].self, forKey: .highlights) ?? []
        self.coverSeed = try container.decodeIfPresent(Int.self, forKey: .coverSeed) ?? 1
        self.coverVersion = try container.decodeIfPresent(String.self, forKey: .coverVersion)
        self.readingSessions = try container.decodeIfPresent([ReadingSession].self, forKey: .readingSessions)
        self.tags = try container.decodeIfPresent([String].self, forKey: .tags)
    }

    /// Effective cache version for cover invalidation when a book file or cover changes.
    public var effectiveCoverVersion: String {
        if let coverVersion, !coverVersion.isEmpty {
            return coverVersion
        }
        return hash.isEmpty ? id : hash
    }
}

// MARK: - ISO-8601 Utility

public enum ISO8601DateUtility {
    public static func nowString(date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    public static func parseTimestamp(_ value: String?) -> TimeInterval {
        guard let value, !value.isEmpty else { return 0 }
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: value) {
            return date.timeIntervalSince1970
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        if let date = standard.date(from: value) {
            return date.timeIntervalSince1970
        }
        return 0
    }
}
