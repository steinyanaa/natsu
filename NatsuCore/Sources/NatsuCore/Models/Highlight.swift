import Foundation

public struct Highlight: Codable, Equatable, Hashable, Identifiable, Sendable {
    public enum Color: String, Codable, Equatable, Hashable, Sendable {
        case yellow
        case green
        case blue
        case pink
    }

    public var id: String
    public var chapterId: String
    public var selectedText: String
    public var contextBefore: String
    public var contextAfter: String
    public var color: Color
    public var note: String?
    public var createdAt: String
    public var unknownFields: [String: JSONValue]

    public init(
        id: String,
        chapterId: String,
        selectedText: String,
        contextBefore: String = "",
        contextAfter: String = "",
        color: Color = .yellow,
        note: String? = nil,
        createdAt: String = NatsuDateFormatter.iso8601String(),
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.id = id
        self.chapterId = chapterId
        self.selectedText = selectedText
        self.contextBefore = contextBefore
        self.contextAfter = contextAfter
        self.color = color
        self.note = note
        self.createdAt = createdAt
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case chapterId
        case selectedText
        case contextBefore
        case contextAfter
        case color
        case note
        case createdAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        self.chapterId = (try? container.decodeIfPresent(String.self, forKey: .chapterId)) ?? ""
        self.selectedText = (try? container.decodeIfPresent(String.self, forKey: .selectedText)) ?? ""
        self.contextBefore = (try? container.decodeIfPresent(String.self, forKey: .contextBefore)) ?? ""
        self.contextAfter = (try? container.decodeIfPresent(String.self, forKey: .contextAfter)) ?? ""
        let rawColor = (try? container.decodeIfPresent(String.self, forKey: .color)) ?? "yellow"
        self.color = Color(rawValue: rawColor) ?? .yellow
        self.note = try? container.decodeIfPresent(String.self, forKey: .note)
        self.createdAt = (try? container.decodeIfPresent(String.self, forKey: .createdAt)) ?? ""
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(chapterId, forKey: .chapterId)
        try container.encode(selectedText, forKey: .selectedText)
        try container.encode(contextBefore, forKey: .contextBefore)
        try container.encode(contextAfter, forKey: .contextAfter)
        try container.encode(color, forKey: .color)
        try container.encodeIfPresent(note, forKey: .note)
        try container.encode(createdAt, forKey: .createdAt)
        try encodeUnknownFields(unknownFields, to: encoder)
    }
}
