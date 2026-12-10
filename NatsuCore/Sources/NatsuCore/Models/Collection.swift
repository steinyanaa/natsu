import Foundation

public struct Collection: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var bookIds: [String]
    public var color: String?
    public var createdAt: String
    public var unknownFields: [String: JSONValue]

    public init(
        id: String,
        name: String,
        bookIds: [String] = [],
        color: String? = nil,
        createdAt: String = NatsuDateFormatter.iso8601String(),
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.id = id
        self.name = name
        self.bookIds = bookIds
        self.color = color
        self.createdAt = createdAt
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case name
        case bookIds
        case color
        case createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedId = (try? container.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        self.id = decodedId
        self.name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? decodedId
        self.bookIds = (try? container.decodeIfPresent([String].self, forKey: .bookIds)) ?? []
        self.color = try? container.decodeIfPresent(String.self, forKey: .color)
        self.createdAt = (try? container.decodeIfPresent(String.self, forKey: .createdAt)) ?? ""
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(bookIds, forKey: .bookIds)
        try container.encodeIfPresent(color, forKey: .color)
        try container.encode(createdAt, forKey: .createdAt)
        try encodeUnknownFields(unknownFields, to: encoder)
    }
}
