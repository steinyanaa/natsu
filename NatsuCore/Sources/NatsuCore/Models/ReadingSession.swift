import Foundation

public struct ReadingSession: Codable, Equatable, Hashable, Sendable {
    public var bookId: String
    public var start: String
    public var end: String
    public var charsRead: Int
    public var unknownFields: [String: JSONValue]

    public init(
        bookId: String,
        start: String,
        end: String,
        charsRead: Int = 0,
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.bookId = bookId
        self.start = start
        self.end = end
        self.charsRead = charsRead
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case bookId
        case start
        case end
        case charsRead
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.bookId = (try? container.decodeIfPresent(String.self, forKey: .bookId)) ?? ""
        self.start = (try? container.decodeIfPresent(String.self, forKey: .start)) ?? ""
        self.end = (try? container.decodeIfPresent(String.self, forKey: .end)) ?? ""
        if let intVal = try? container.decodeIfPresent(Int.self, forKey: .charsRead) {
            self.charsRead = intVal
        } else if let doubleVal = try? container.decodeIfPresent(Double.self, forKey: .charsRead) {
            self.charsRead = Int(doubleVal)
        } else {
            self.charsRead = 0
        }
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(bookId, forKey: .bookId)
        try container.encode(start, forKey: .start)
        try container.encode(end, forKey: .end)
        try container.encode(charsRead, forKey: .charsRead)
        try encodeUnknownFields(unknownFields, to: encoder)
    }
}
