import Foundation

public enum ReaderMode: String, Codable, CaseIterable, Sendable {
    case scroll
    case paged
}

public enum ComicFitMode: String, Codable, CaseIterable, Sendable {
    case width
    case height
    case page
    case original
    case manual
}

public enum ComicLayout: String, Codable, CaseIterable, Sendable {
    case single
    case double
    case webtoon
}

public enum ReadingDirection: String, Codable, CaseIterable, Sendable {
    case ltr
    case rtl
}

public enum ComicNightFilter: String, Codable, CaseIterable, Sendable {
    case off
    case sepia
    case dim
    case invert
}

public enum ReaderPreloadIntensity: String, Codable, CaseIterable, Sendable {
    case low
    case balanced
    case high
}

public enum ChapterLayout: String, Codable, Equatable, Sendable {
    case reflow
    case fixed
    case vertical
}

public enum ReaderColorPreset: String, Codable, CaseIterable, Sendable {
    case `default`
    case paper
    case quiet
    case gray
    case night
}

public struct ChapterViewport: Codable, Equatable, Sendable {
    public let width: Double
    public let height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

public struct TextChapter: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let archivePath: String?
    public let html: String
    public let plainText: String
    public let layout: ChapterLayout
    public let viewport: ChapterViewport?
    public let embeddedFonts: [String]

    public init(
        id: String,
        title: String,
        archivePath: String? = nil,
        html: String,
        plainText: String,
        layout: ChapterLayout = .reflow,
        viewport: ChapterViewport? = nil,
        embeddedFonts: [String] = []
    ) {
        self.id = id
        self.title = title
        self.archivePath = archivePath
        self.html = html
        self.plainText = plainText
        self.layout = layout
        self.viewport = viewport
        self.embeddedFonts = embeddedFonts
    }
}

public struct TocItem: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let href: String?
    public let children: [TocItem]?

    public init(id: String, label: String, href: String? = nil, children: [TocItem]? = nil) {
        self.id = id
        self.label = label
        self.href = href
        self.children = children
    }
}

public struct ParsedTextDocument: Codable, Equatable, Sendable {
    public let bookId: String
    public let format: BookFormat
    public let title: String
    public let author: String?
    public let coverArchivePath: String?
    public let chapters: [TextChapter]
    public let toc: [TocItem]

    public init(
        bookId: String = UUID().uuidString.lowercased(),
        format: BookFormat,
        title: String,
        author: String? = nil,
        coverArchivePath: String? = nil,
        chapters: [TextChapter],
        toc: [TocItem]
    ) {
        self.bookId = bookId
        self.format = format
        self.title = title
        self.author = author
        self.coverArchivePath = coverArchivePath
        self.chapters = chapters
        self.toc = toc
    }
}

public struct ReaderProgress: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case text
        case page
        case epub
    }

    public let kind: Kind
    public let current: Double
    public let total: Double?
    public let percent: Double
    public let label: String?
    public let chapterId: String?
    public let chapterOffset: Double?
    public let pageIndex: Int?
    public let pageOffset: Double?
    public let updatedAt: Date

    public init(
        kind: Kind,
        current: Double,
        total: Double? = nil,
        percent: Double,
        label: String? = nil,
        chapterId: String? = nil,
        chapterOffset: Double? = nil,
        pageIndex: Int? = nil,
        pageOffset: Double? = nil,
        updatedAt: Date = Date()
    ) {
        self.kind = kind
        self.current = current
        self.total = total
        self.percent = max(0, min(1, percent))
        self.label = label
        self.chapterId = chapterId
        self.chapterOffset = chapterOffset
        self.pageIndex = pageIndex
        self.pageOffset = pageOffset
        self.updatedAt = updatedAt
    }
}

public struct Highlight: Identifiable, Codable, Equatable, Sendable {
    public enum Color: String, Codable, CaseIterable, Sendable {
        case yellow
        case green
        case blue
        case pink
    }

    public let id: String
    public let chapterId: String
    public let selectedText: String
    public let contextBefore: String
    public let contextAfter: String
    public let color: Color
    public let note: String?
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        chapterId: String,
        selectedText: String,
        contextBefore: String = "",
        contextAfter: String = "",
        color: Color = .yellow,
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

public struct ReaderPreferences: Codable, Equatable, Sendable {
    public var readerMode: ReaderMode
    public var fontSize: Double
    public var lineHeight: Double
    public var columnWidth: Double
    public var fontFamily: String
    public var readerColorPreset: ReaderColorPreset
    public var justify: Bool
    public var hyphenate: Bool
    public var dropCap: Bool
    public var readingFocus: Bool
    public var comicFit: ComicFitMode
    public var comicLayout: ComicLayout
    public var readingDirection: ReadingDirection
    public var comicCoverSolo: Bool
    public var mangaSnapToPage: Bool
    public var comicNightFilter: ComicNightFilter
    public var preloadIntensity: ReaderPreloadIntensity
    public var reduceMotion: Bool

    public init(
        readerMode: ReaderMode = .scroll,
        fontSize: Double = 18,
        lineHeight: Double = 1.75,
        columnWidth: Double = 720,
        fontFamily: String = "serif",
        readerColorPreset: ReaderColorPreset = .default,
        justify: Bool = true,
        hyphenate: Bool = false,
        dropCap: Bool = false,
        readingFocus: Bool = false,
        comicFit: ComicFitMode = .width,
        comicLayout: ComicLayout = .single,
        readingDirection: ReadingDirection = .ltr,
        comicCoverSolo: Bool = true,
        mangaSnapToPage: Bool = true,
        comicNightFilter: ComicNightFilter = .off,
        preloadIntensity: ReaderPreloadIntensity = .balanced,
        reduceMotion: Bool = false
    ) {
        self.readerMode = readerMode
        self.fontSize = fontSize
        self.lineHeight = lineHeight
        self.columnWidth = columnWidth
        self.fontFamily = fontFamily
        self.readerColorPreset = readerColorPreset
        self.justify = justify
        self.hyphenate = hyphenate
        self.dropCap = dropCap
        self.readingFocus = readingFocus
        self.comicFit = comicFit
        self.comicLayout = comicLayout
        self.readingDirection = readingDirection
        self.comicCoverSolo = comicCoverSolo
        self.mangaSnapToPage = mangaSnapToPage
        self.comicNightFilter = comicNightFilter
        self.preloadIntensity = preloadIntensity
        self.reduceMotion = reduceMotion
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.readerMode = try container.decodeIfPresent(ReaderMode.self, forKey: .readerMode) ?? .scroll
        self.fontSize = try container.decodeIfPresent(Double.self, forKey: .fontSize) ?? 18
        self.lineHeight = try container.decodeIfPresent(Double.self, forKey: .lineHeight) ?? 1.75
        self.columnWidth = try container.decodeIfPresent(Double.self, forKey: .columnWidth) ?? 720
        self.fontFamily = try container.decodeIfPresent(String.self, forKey: .fontFamily) ?? "serif"
        self.readerColorPreset = try container.decodeIfPresent(ReaderColorPreset.self, forKey: .readerColorPreset) ?? .default
        self.justify = try container.decodeIfPresent(Bool.self, forKey: .justify) ?? true
        self.hyphenate = try container.decodeIfPresent(Bool.self, forKey: .hyphenate) ?? false
        self.dropCap = try container.decodeIfPresent(Bool.self, forKey: .dropCap) ?? false
        self.readingFocus = try container.decodeIfPresent(Bool.self, forKey: .readingFocus) ?? false
        self.comicFit = try container.decodeIfPresent(ComicFitMode.self, forKey: .comicFit) ?? .width
        self.comicLayout = try container.decodeIfPresent(ComicLayout.self, forKey: .comicLayout) ?? .single
        self.readingDirection = try container.decodeIfPresent(ReadingDirection.self, forKey: .readingDirection) ?? .ltr
        self.comicCoverSolo = try container.decodeIfPresent(Bool.self, forKey: .comicCoverSolo) ?? true
        self.mangaSnapToPage = try container.decodeIfPresent(Bool.self, forKey: .mangaSnapToPage) ?? true
        self.comicNightFilter = try container.decodeIfPresent(ComicNightFilter.self, forKey: .comicNightFilter) ?? .off
        self.preloadIntensity = try container.decodeIfPresent(ReaderPreloadIntensity.self, forKey: .preloadIntensity) ?? .balanced
        self.reduceMotion = try container.decodeIfPresent(Bool.self, forKey: .reduceMotion) ?? false
    }
}

public struct NoteOverlay: Equatable, Sendable {
    public let targetId: String
    public let html: String?
    public let anchorRect: CGRect

    public init(targetId: String, html: String?, anchorRect: CGRect) {
        self.targetId = targetId
        self.html = html
        self.anchorRect = anchorRect
    }
}

public struct PinnedNote: Identifiable, Equatable, Sendable {
    public var id: String { targetId }
    public let targetId: String
    public let label: String
    public let html: String?
    public let refId: String?

    public init(targetId: String, label: String, html: String?, refId: String? = nil) {
        self.targetId = targetId
        self.label = label
        self.html = html
        self.refId = refId
    }
}

public struct EpubManifestItem: Equatable, Sendable {
    public let id: String
    public let href: String
    public let mediaType: String
    public let properties: String

    public init(id: String, href: String, mediaType: String, properties: String) {
        self.id = id
        self.href = href
        self.mediaType = mediaType
        self.properties = properties
    }
}

public struct EpubSpineItem: Equatable, Sendable {
    public let idref: String
    public let linear: Bool
    public let properties: String

    public init(idref: String, linear: Bool, properties: String) {
        self.idref = idref
        self.linear = linear
        self.properties = properties
    }
}

public struct EpubSpineChapterDescriptor: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let archivePath: String
    public let spineProperties: String
    public let layout: ChapterLayout
    public let viewport: ChapterViewport?

    public init(
        id: String,
        title: String,
        archivePath: String,
        spineProperties: String,
        layout: ChapterLayout,
        viewport: ChapterViewport?
    ) {
        self.id = id
        self.title = title
        self.archivePath = archivePath
        self.spineProperties = spineProperties
        self.layout = layout
        self.viewport = viewport
    }
}

public struct PdfScrollAnchor: Equatable, Sendable {
    public let pageIndex: Int
    public let pageOffset: Double
    public let percent: Double

    public init(pageIndex: Int, pageOffset: Double, percent: Double) {
        self.pageIndex = max(0, pageIndex)
        self.pageOffset = max(0, pageOffset)
        self.percent = max(0, min(1, percent))
    }
}

public struct ComicScrollAnchor: Equatable, Sendable {
    public let pageIndex: Int
    public let pageOffset: Double
    public let percent: Double

    public init(pageIndex: Int, pageOffset: Double, percent: Double) {
        self.pageIndex = max(0, pageIndex)
        self.pageOffset = max(0, pageOffset)
        self.percent = max(0, min(1, percent))
    }
}
