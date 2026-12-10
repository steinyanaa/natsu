import Foundation

public enum OnlineSourceKind: String, Codable, Equatable, Hashable, Sendable {
    case gutenberg
    case url
    case json
    case html
    case rss
}

public struct OnlineSource: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var enabled: Bool
    public var kind: OnlineSourceKind
    public var value: String
    public var unknownFields: [String: JSONValue]

    public init(
        id: String,
        name: String,
        enabled: Bool = true,
        kind: OnlineSourceKind,
        value: String = "",
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.kind = kind
        self.value = value
        self.unknownFields = unknownFields
    }

    public static func defaultGutenberg() -> OnlineSource {
        OnlineSource(
            id: "gutenberg",
            name: "Project Gutenberg",
            enabled: true,
            kind: .gutenberg,
            value: ""
        )
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id
        case name
        case enabled
        case kind
        case value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawKind = (try? container.decodeIfPresent(String.self, forKey: .kind)) ?? "url"
        let kind = OnlineSourceKind(rawValue: rawKind) ?? .url
        self.kind = kind
        self.id = (try? container.decodeIfPresent(String.self, forKey: .id)) ?? ""
        self.name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? ""
        self.enabled = (try? container.decodeIfPresent(Bool.self, forKey: .enabled)) ?? true
        self.value = (try? container.decodeIfPresent(String.self, forKey: .value)) ?? ""
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(enabled, forKey: .enabled)
        try container.encode(kind, forKey: .kind)
        try container.encode(value, forKey: .value)
        try encodeUnknownFields(unknownFields, to: encoder)
    }
}
