import Foundation

/// Root schema of `natsu.json`. Preserves unknown top-level keys (such as `zlibCache`).
public struct NatsuStoreFile: Codable, Equatable, Sendable {
    public var books: [BookRecord]
    public var preferences: ReaderPreferences
    public var collections: [Collection]
    public var unknownFields: [String: JSONValue]

    public init(
        books: [BookRecord] = [],
        preferences: ReaderPreferences = .default(),
        collections: [Collection] = [],
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.books = books
        self.preferences = preferences
        self.collections = collections
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case books
        case preferences
        case collections
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.books = (try? c.decodeIfPresent([BookRecord].self, forKey: .books)) ?? []
        if let partialPrefs = try? c.decodeIfPresent(PartialReaderPreferences.self, forKey: .preferences) {
            self.preferences = PreferencesMigrator.normalize(PreferencesMigrator.migrate(partialPrefs))
        } else {
            self.preferences = .default()
        }
        self.collections = (try? c.decodeIfPresent([Collection].self, forKey: .collections)) ?? []
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(books, forKey: .books)
        try c.encode(preferences, forKey: .preferences)
        try c.encode(collections, forKey: .collections)
        try encodeUnknownFields(unknownFields, to: encoder)
    }
}

/// Root schema of `natsu-sessions.json`.
public struct SessionsStoreFile: Codable, Equatable, Sendable {
    public var sessions: [String: [ReadingSession]]
    public var unknownFields: [String: JSONValue]

    public init(
        sessions: [String: [ReadingSession]] = [:],
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.sessions = sessions
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case sessions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.sessions = (try? c.decodeIfPresent([String: [ReadingSession]].self, forKey: .sessions)) ?? [:]
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(sessions, forKey: .sessions)
        try encodeUnknownFields(unknownFields, to: encoder)
    }
}

/// Backup JSON schema compatible with Electron backup version 1 plus optional `collections`.
public struct LibraryBackup: Codable, Equatable, Sendable {
    public var version: Int
    public var books: [BackupBookRecord]
    public var preferences: PartialReaderPreferences?
    public var collections: [Collection]?
    public var unknownFields: [String: JSONValue]

    public init(
        version: Int = 1,
        books: [BackupBookRecord] = [],
        preferences: PartialReaderPreferences? = nil,
        collections: [Collection]? = nil,
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.version = version
        self.books = books
        self.preferences = preferences
        self.collections = collections
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case version
        case books
        case preferences
        case collections
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        self.books = (try? c.decodeIfPresent([BackupBookRecord].self, forKey: .books)) ?? []
        self.preferences = try? c.decodeIfPresent(PartialReaderPreferences.self, forKey: .preferences)
        self.collections = try? c.decodeIfPresent([Collection].self, forKey: .collections)
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(books, forKey: .books)
        try c.encodeIfPresent(preferences, forKey: .preferences)
        try c.encodeIfPresent(collections, forKey: .collections)
        try encodeUnknownFields(unknownFields, to: encoder)
    }
}
