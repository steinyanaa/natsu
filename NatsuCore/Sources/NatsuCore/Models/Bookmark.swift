import Foundation

public struct Bookmark: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var progress: ReaderProgress
    public var createdAt: String
    public var note: String?
    public var unknownFields: [String: JSONValue]

    public init(
        id: String,
        label: String,
        progress: ReaderProgress,
        createdAt: String = NatsuDateFormatter.iso8601String(),
        note: String? = nil,
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.id = id
        self.label = label
        self.progress = progress
        self.createdAt = createdAt
        self.note = note
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case label
        case progress
        case createdAt
        case note
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        self.label = (try? container.decodeIfPresent(String.self, forKey: .label)) ?? ""
        self.progress = (try? container.decodeIfPresent(ReaderProgress.self, forKey: .progress)) ?? ReaderProgress()
        self.createdAt = (try? container.decodeIfPresent(String.self, forKey: .createdAt)) ?? ""
        self.note = try? container.decodeIfPresent(String.self, forKey: .note)
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(label, forKey: .label)
        try container.encode(progress, forKey: .progress)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(note, forKey: .note)
        try encodeUnknownFields(unknownFields, to: encoder)
    }
}
