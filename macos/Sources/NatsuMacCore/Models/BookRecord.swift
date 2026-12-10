import Foundation

public enum BookFormat: String, Codable, CaseIterable, Sendable, Identifiable {
    case epub
    case txt
    case mobi
    case azw3
    case pdf
    case cbz
    case zip
    case cbr
    case rar

    public var id: String { rawValue }

    public var displayName: String {
        rawValue.uppercased()
    }

    public var category: BookFormatFilter {
        switch self {
        case .epub, .txt, .mobi, .azw3:
            return .novels
        case .cbz, .zip, .cbr, .rar:
            return .comics
        case .pdf:
            return .pdf
        }
    }

    public var sfSymbolName: String {
        switch self {
        case .epub, .mobi, .azw3:
            return "book.closed"
        case .txt:
            return "doc.text"
        case .pdf:
            return "doc.richtext"
        case .cbz, .zip, .cbr, .rar:
            return "books.vertical"
        }
    }

    public static func from(fileExtension ext: String) -> BookFormat? {
        BookFormat(rawValue: ext.lowercased())
    }

    public static var supportedExtensions: [String] {
        allCases.map(\.rawValue)
    }
}

public enum BookFormatFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case novels = "Novels"
    case comics = "Comics"
    case pdf = "PDF"

    public var id: String { rawValue }

    public func matches(_ format: BookFormat) -> Bool {
        switch self {
        case .all:
            return true
        case .novels:
            return format.category == .novels
        case .comics:
            return format.category == .comics
        case .pdf:
            return format == .pdf
        }
    }
}

public enum LibrarySortOption: String, CaseIterable, Identifiable, Sendable {
    case recent = "Recent Activity"
    case title = "Title"
    case author = "Author"
    case progress = "Reading Progress"
    case fileSize = "File Size"

    public var id: String { rawValue }
}

public enum LibraryViewMode: String, CaseIterable, Identifiable, Sendable {
    case grid
    case list

    public var id: String { rawValue }
}

public enum LibrarySidebarDestination: Hashable, Sendable {
    case library
    case recent
    case stats
    case collection(BookCollection.ID)
}

public enum ReaderProgressKind: String, Codable, Sendable {
    case text
    case page
    case epub
}

public struct ReaderProgress: Codable, Equatable, Hashable, Sendable {
    public var kind: ReaderProgressKind
    public var current: Int
    public var total: Int?
    public var percent: Double
    public var label: String?
    public var cfi: String?
    public var chapterId: String?
    public var chapterOffset: Double?
    public var pageIndex: Int?
    public var pageOffset: Double?
    public var updatedAt: Date

    public init(
        kind: ReaderProgressKind,
        current: Int,
        total: Int? = nil,
        percent: Double,
        label: String? = nil,
        cfi: String? = nil,
        chapterId: String? = nil,
        chapterOffset: Double? = nil,
        pageIndex: Int? = nil,
        pageOffset: Double? = nil,
        updatedAt: Date = Date()
    ) {
        self.kind = kind
        self.current = current
        self.total = total
        self.percent = min(100, max(0, percent))
        self.label = label
        self.cfi = cfi
        self.chapterId = chapterId
        self.chapterOffset = chapterOffset
        self.pageIndex = pageIndex
        self.pageOffset = pageOffset
        self.updatedAt = updatedAt
    }

    public var formattedPercent: String {
        "\(Int(percent.rounded()))%"
    }
}

public struct Bookmark: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var progress: ReaderProgress
    public var createdAt: Date
    public var note: String?

    public init(
        id: String = UUID().uuidString,
        label: String,
        progress: ReaderProgress,
        createdAt: Date = Date(),
        note: String? = nil
    ) {
        self.id = id
        self.label = label
        self.progress = progress
        self.createdAt = createdAt
        self.note = note
    }
}

public enum HighlightColor: String, Codable, CaseIterable, Sendable {
    case yellow
    case green
    case blue
    case pink
}

public struct Highlight: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var chapterId: String
    public var selectedText: String
    public var contextBefore: String
    public var contextAfter: String
    public var color: HighlightColor
    public var note: String?
    public var createdAt: Date

    public init(
        id: String = UUID().uuidString,
        chapterId: String,
        selectedText: String,
        contextBefore: String = "",
        contextAfter: String = "",
        color: HighlightColor = .yellow,
        note: String? = nil,
        createdAt: Date = Date()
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

public struct ReadingSession: Codable, Equatable, Hashable, Sendable {
    public var bookId: String
    public var start: Date
    public var end: Date
    public var charsRead: Int

    public init(bookId: String, start: Date, end: Date, charsRead: Int = 0) {
        self.bookId = bookId
        self.start = start
        self.end = end
        self.charsRead = charsRead
    }

    public var durationMinutes: Double {
        max(0, end.timeIntervalSince(start) / 60.0)
    }
}

public struct BookCollection: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var bookIds: [String]
    public var symbolName: String
    public var colorHex: String?
    public var createdAt: Date

    public init(
        id: String = UUID().uuidString,
        name: String,
        bookIds: [String] = [],
        symbolName: String = "folder",
        colorHex: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.bookIds = bookIds
        self.symbolName = symbolName
        self.colorHex = colorHex
        self.createdAt = createdAt
    }
}

public struct TocItem: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var href: String?
    public var pageIndex: Int?
    public var children: [TocItem]?

    public init(
        id: String,
        label: String,
        href: String? = nil,
        pageIndex: Int? = nil,
        children: [TocItem]? = nil
    ) {
        self.id = id
        self.label = label
        self.href = href
        self.pageIndex = pageIndex
        self.children = children
    }
}

public struct TextChapter: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var paragraphs: [String]
    public var estimatedReadingMinutes: Int

    public init(
        id: String,
        title: String,
        paragraphs: [String],
        estimatedReadingMinutes: Int = 10
    ) {
        self.id = id
        self.title = title
        self.paragraphs = paragraphs
        self.estimatedReadingMinutes = estimatedReadingMinutes
    }
}

public struct BookRecord: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var hash: String
    public var title: String
    public var author: String?
    public var format: BookFormat
    public var fileName: String
    public var fileURL: URL?
    public var size: Int64
    public var importedAt: Date
    public var lastOpenedAt: Date?
    public var progress: ReaderProgress?
    public var bookmarks: [Bookmark]
    public var highlights: [Highlight]
    public var coverSeed: Int
    public var tags: [String]

    public init(
        id: String = UUID().uuidString,
        hash: String,
        title: String,
        author: String? = nil,
        format: BookFormat,
        fileName: String,
        fileURL: URL? = nil,
        size: Int64 = 0,
        importedAt: Date = Date(),
        lastOpenedAt: Date? = nil,
        progress: ReaderProgress? = nil,
        bookmarks: [Bookmark] = [],
        highlights: [Highlight] = [],
        coverSeed: Int = 0,
        tags: [String] = []
    ) {
        self.id = id
        self.hash = hash
        self.title = title
        self.author = author
        self.format = format
        self.fileName = fileName
        self.fileURL = fileURL
        self.size = size
        self.importedAt = importedAt
        self.lastOpenedAt = lastOpenedAt
        self.progress = progress
        self.bookmarks = bookmarks
        self.highlights = highlights
        self.coverSeed = coverSeed
        self.tags = tags
    }

    public var progressPercent: Double {
        progress?.percent ?? 0
    }

    public var subtitleSummary: String {
        "\(format.displayName) · \(Int(progressPercent.rounded()))%"
    }
}

public struct DailyReadingStat: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { date }
    public var date: String
    public var minutes: Int

    public init(date: String, minutes: Int) {
        self.date = date
        self.minutes = minutes
    }
}

public struct GoalStats: Codable, Equatable, Hashable, Sendable {
    public var todayMinutes: Int
    public var dailyGoalMinutes: Int
    public var streak: Int
    public var goalReachedToday: Bool

    public init(
        todayMinutes: Int,
        dailyGoalMinutes: Int,
        streak: Int,
        goalReachedToday: Bool
    ) {
        self.todayMinutes = todayMinutes
        self.dailyGoalMinutes = dailyGoalMinutes
        self.streak = streak
        self.goalReachedToday = goalReachedToday
    }

    public var progressFraction: Double {
        guard dailyGoalMinutes > 0 else { return 0 }
        return min(1.0, Double(todayMinutes) / Double(dailyGoalMinutes))
    }
}
