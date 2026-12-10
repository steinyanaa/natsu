import Foundation

/// Dynamic coding key used to decode and preserve unknown JSON keys.
public struct DynamicCodingKey: CodingKey, Hashable, Sendable {
    public let stringValue: String
    public let intValue: Int?

    public init?(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    public init?(intValue: Int) {
        self.stringValue = String(intValue)
        self.intValue = intValue
    }

    public init(_ string: String) {
        self.stringValue = string
        self.intValue = nil
    }
}

/// Lossless JSON value representation used to preserve unknown future keys across load/save cycles.
public enum JSONValue: Codable, Equatable, Hashable, Sendable {
    case string(String)
    case integer(Int64)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let boolValue = try? container.decode(Bool.self) {
            self = .bool(boolValue)
        } else if let intValue = try? container.decode(Int64.self) {
            self = .integer(intValue)
        } else if let doubleValue = try? container.decode(Double.self) {
            self = .number(doubleValue)
        } else if let stringValue = try? container.decode(String.self) {
            self = .string(stringValue)
        } else if let arrayValue = try? container.decode([JSONValue].self) {
            self = .array(arrayValue)
        } else if let objectValue = try? container.decode([String: JSONValue].self) {
            self = .object(objectValue)
        } else {
            self = .null
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value):
            try container.encode(value)
        case .integer(let value):
            try container.encode(value)
        case .number(let value):
            try container.encode(value)
        case .bool(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
    }
}

/// Helper to decode unknown keys from a keyed container into a dictionary.
func decodeUnknownFields(
    from decoder: Decoder,
    knownKeys: Set<String>
) -> [String: JSONValue] {
    guard let container = try? decoder.container(keyedBy: DynamicCodingKey.self) else {
        return [:]
    }
    var unknown: [String: JSONValue] = [:]
    for key in container.allKeys where !knownKeys.contains(key.stringValue) {
        if let value = try? container.decode(JSONValue.self, forKey: key) {
            unknown[key.stringValue] = value
        }
    }
    return unknown
}

/// Helper to encode preserved unknown keys back into a keyed container.
func encodeUnknownFields(
    _ unknownFields: [String: JSONValue],
    to encoder: Encoder,
    excluding excludedKeys: Set<String> = []
) throws {
    guard !unknownFields.isEmpty else { return }
    var container = encoder.container(keyedBy: DynamicCodingKey.self)
    for (key, value) in unknownFields where !excludedKeys.contains(key) {
        try container.encode(value, forKey: DynamicCodingKey(key))
    }
}

/// ISO-8601 timestamp helper matching JavaScript's `new Date().toISOString()`.
public enum NatsuDateFormatter {
    public static func iso8601String(from date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}
