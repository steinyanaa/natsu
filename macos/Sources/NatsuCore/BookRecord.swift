import Foundation

public struct BookRecord: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var author: String?
    public var format: BookFormat
    public var filePath: String
    public var fileSize: Int64
    public var addedAt: Date
    public var lastOpenedAt: Date?
    public var progressPercent: Double

    public init(
        id: UUID = UUID(),
        title: String,
        author: String? = nil,
        format: BookFormat,
        filePath: String,
        fileSize: Int64 = 0,
        addedAt: Date = Date(),
        lastOpenedAt: Date? = nil,
        progressPercent: Double = 0
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.format = format
        self.filePath = filePath
        self.fileSize = fileSize
        self.addedAt = addedAt
        self.lastOpenedAt = lastOpenedAt
        self.progressPercent = min(max(progressPercent, 0), 100)
    }
}

public struct LibrarySnapshot: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var books: [BookRecord]

    public init(schemaVersion: Int = 1, books: [BookRecord] = []) {
        self.schemaVersion = schemaVersion
        self.books = books
    }
}
