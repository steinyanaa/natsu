import Foundation

public struct BookRecord: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var hash: String
    public var title: String
    public var author: String?
    public var format: BookFormat
    public var fileName: String
    public var filePath: String?
    public var size: Int64
    public var importedAt: String
    public var lastOpenedAt: String?
    public var progress: ReaderProgress?
    public var bookmarks: [Bookmark]
    public var highlights: [Highlight]
    public var preferences: PartialReaderPreferences?
    public var coverSeed: Int
    public var readingSessions: [ReadingSession]?
    public var tags: [String]?
    public var unknownFields: [String: JSONValue]

    public init(
        id: String,
        hash: String,
        title: String,
        author: String? = nil,
        format: BookFormat,
        fileName: String,
        filePath: String? = nil,
        size: Int64 = 0,
        importedAt: String = NatsuDateFormatter.iso8601String(),
        lastOpenedAt: String? = nil,
        progress: ReaderProgress? = nil,
        bookmarks: [Bookmark] = [],
        highlights: [Highlight] = [],
        preferences: PartialReaderPreferences? = nil,
        coverSeed: Int = 1,
        readingSessions: [ReadingSession]? = nil,
        tags: [String]? = nil,
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.id = id
        self.hash = hash
        self.title = title
        self.author = author
        self.format = format
        self.fileName = fileName
        self.filePath = filePath
        self.size = size
        self.importedAt = importedAt
        self.lastOpenedAt = lastOpenedAt
        self.progress = progress
        self.bookmarks = bookmarks
        self.highlights = highlights
        self.preferences = preferences
        self.coverSeed = coverSeed
        self.readingSessions = readingSessions
        self.tags = tags
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id, hash, title, author, format, fileName, filePath, size
        case importedAt, lastOpenedAt, progress, bookmarks, highlights
        case preferences, coverSeed, readingSessions, tags
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedHash = (try? c.decodeIfPresent(String.self, forKey: .hash)) ?? ""
        let decodedId = (try? c.decodeIfPresent(String.self, forKey: .id))
            ?? (decodedHash.isEmpty ? UUID().uuidString : String(decodedHash.prefix(20)))
        self.id = decodedId
        self.hash = decodedHash
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        self.author = try? c.decodeIfPresent(String.self, forKey: .author)
        let rawFormat = (try? c.decodeIfPresent(String.self, forKey: .format)) ?? "epub"
        self.format = BookFormat(rawValue: rawFormat.lowercased()) ?? .epub
        self.fileName = (try? c.decodeIfPresent(String.self, forKey: .fileName)) ?? "\(decodedId).\(self.format.rawValue)"
        self.filePath = try? c.decodeIfPresent(String.self, forKey: .filePath)
        self.size = (try? c.decodeIfPresent(Int64.self, forKey: .size)) ?? 0
        self.importedAt = (try? c.decodeIfPresent(String.self, forKey: .importedAt)) ?? ""
        self.lastOpenedAt = try? c.decodeIfPresent(String.self, forKey: .lastOpenedAt)
        self.progress = try? c.decodeIfPresent(ReaderProgress.self, forKey: .progress)
        self.bookmarks = (try? c.decodeIfPresent([Bookmark].self, forKey: .bookmarks)) ?? []
        self.highlights = (try? c.decodeIfPresent([Highlight].self, forKey: .highlights)) ?? []
        self.preferences = try? c.decodeIfPresent(PartialReaderPreferences.self, forKey: .preferences)
        self.coverSeed = (try? c.decodeIfPresent(Int.self, forKey: .coverSeed)) ?? SHA256Hasher.seedFromHash(decodedHash)
        self.readingSessions = try? c.decodeIfPresent([ReadingSession].self, forKey: .readingSessions)
        self.tags = try? c.decodeIfPresent([String].self, forKey: .tags)
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(hash, forKey: .hash)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(author, forKey: .author)
        try c.encode(format, forKey: .format)
        try c.encode(fileName, forKey: .fileName)
        try c.encodeIfPresent(filePath, forKey: .filePath)
        try c.encode(size, forKey: .size)
        try c.encode(importedAt, forKey: .importedAt)
        try c.encodeIfPresent(lastOpenedAt, forKey: .lastOpenedAt)
        try c.encodeIfPresent(progress, forKey: .progress)
        try c.encode(bookmarks, forKey: .bookmarks)
        try c.encode(highlights, forKey: .highlights)
        try c.encodeIfPresent(preferences, forKey: .preferences)
        try c.encode(coverSeed, forKey: .coverSeed)
        try c.encodeIfPresent(readingSessions, forKey: .readingSessions)
        try c.encodeIfPresent(tags, forKey: .tags)
        try encodeUnknownFields(unknownFields, to: encoder)
    }

    /// Creates a backup representation of the book that never exposes `filePath`
    /// and re-attaches reading sessions from the split session store.
    public func toBackupRecord(sessions: [ReadingSession]) -> BackupBookRecord {
        BackupBookRecord(
            id: id,
            hash: hash,
            title: title,
            author: author,
            format: format,
            fileName: fileName,
            size: size,
            importedAt: importedAt,
            lastOpenedAt: lastOpenedAt,
            progress: progress,
            bookmarks: bookmarks,
            highlights: highlights,
            preferences: preferences,
            coverSeed: coverSeed,
            readingSessions: sessions,
            tags: tags,
            unknownFields: unknownFields.filter { $0.key != "filePath" && $0.key != "fileUrl" }
        )
    }
}

/// Exportable book record used in JSON backups. Guarantees `filePath` is never encoded.
public struct BackupBookRecord: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var hash: String
    public var title: String
    public var author: String?
    public var format: BookFormat
    public var fileName: String
    public var size: Int64
    public var importedAt: String
    public var lastOpenedAt: String?
    public var progress: ReaderProgress?
    public var bookmarks: [Bookmark]
    public var highlights: [Highlight]
    public var preferences: PartialReaderPreferences?
    public var coverSeed: Int
    public var readingSessions: [ReadingSession]?
    public var tags: [String]?
    public var unknownFields: [String: JSONValue]

    public init(
        id: String,
        hash: String,
        title: String,
        author: String? = nil,
        format: BookFormat,
        fileName: String,
        size: Int64 = 0,
        importedAt: String = NatsuDateFormatter.iso8601String(),
        lastOpenedAt: String? = nil,
        progress: ReaderProgress? = nil,
        bookmarks: [Bookmark] = [],
        highlights: [Highlight] = [],
        preferences: PartialReaderPreferences? = nil,
        coverSeed: Int = 1,
        readingSessions: [ReadingSession]? = nil,
        tags: [String]? = nil,
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.id = id
        self.hash = hash
        self.title = title
        self.author = author
        self.format = format
        self.fileName = fileName
        self.size = size
        self.importedAt = importedAt
        self.lastOpenedAt = lastOpenedAt
        self.progress = progress
        self.bookmarks = bookmarks
        self.highlights = highlights
        self.preferences = preferences
        self.coverSeed = coverSeed
        self.readingSessions = readingSessions
        self.tags = tags
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id, hash, title, author, format, fileName, size
        case importedAt, lastOpenedAt, progress, bookmarks, highlights
        case preferences, coverSeed, readingSessions, tags
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedHash = (try? c.decodeIfPresent(String.self, forKey: .hash)) ?? ""
        let decodedId = (try? c.decodeIfPresent(String.self, forKey: .id))
            ?? (decodedHash.isEmpty ? UUID().uuidString : String(decodedHash.prefix(20)))
        self.id = decodedId
        self.hash = decodedHash
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        self.author = try? c.decodeIfPresent(String.self, forKey: .author)
        let rawFormat = (try? c.decodeIfPresent(String.self, forKey: .format)) ?? "epub"
        self.format = BookFormat(rawValue: rawFormat.lowercased()) ?? .epub
        self.fileName = (try? c.decodeIfPresent(String.self, forKey: .fileName)) ?? "\(decodedId).\(self.format.rawValue)"
        self.size = (try? c.decodeIfPresent(Int64.self, forKey: .size)) ?? 0
        self.importedAt = (try? c.decodeIfPresent(String.self, forKey: .importedAt)) ?? ""
        self.lastOpenedAt = try? c.decodeIfPresent(String.self, forKey: .lastOpenedAt)
        self.progress = try? c.decodeIfPresent(ReaderProgress.self, forKey: .progress)
        self.bookmarks = (try? c.decodeIfPresent([Bookmark].self, forKey: .bookmarks)) ?? []
        self.highlights = (try? c.decodeIfPresent([Highlight].self, forKey: .highlights)) ?? []
        self.preferences = try? c.decodeIfPresent(PartialReaderPreferences.self, forKey: .preferences)
        self.coverSeed = (try? c.decodeIfPresent(Int.self, forKey: .coverSeed)) ?? SHA256Hasher.seedFromHash(decodedHash)
        self.readingSessions = try? c.decodeIfPresent([ReadingSession].self, forKey: .readingSessions)
        self.tags = try? c.decodeIfPresent([String].self, forKey: .tags)
        var unknown = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
        unknown.removeValue(forKey: "filePath")
        unknown.removeValue(forKey: "fileUrl")
        self.unknownFields = unknown
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(hash, forKey: .hash)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(author, forKey: .author)
        try c.encode(format, forKey: .format)
        try c.encode(fileName, forKey: .fileName)
        try c.encode(size, forKey: .size)
        try c.encode(importedAt, forKey: .importedAt)
        try c.encodeIfPresent(lastOpenedAt, forKey: .lastOpenedAt)
        try c.encodeIfPresent(progress, forKey: .progress)
        try c.encode(bookmarks, forKey: .bookmarks)
        try c.encode(highlights, forKey: .highlights)
        try c.encodeIfPresent(preferences, forKey: .preferences)
        try c.encode(coverSeed, forKey: .coverSeed)
        try c.encodeIfPresent(readingSessions, forKey: .readingSessions)
        try c.encodeIfPresent(tags, forKey: .tags)
        try encodeUnknownFields(unknownFields, to: encoder, excluding: ["filePath", "fileUrl"])
    }
}
