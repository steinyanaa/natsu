import Foundation

public struct ReaderProgress: Codable, Equatable, Hashable, Sendable {
    public enum Kind: String, Codable, Equatable, Hashable, Sendable {
        case text
        case page
        case epub
    }

    public var kind: Kind
    public var current: Double
    public var total: Double?
    public var percent: Double
    public var label: String?
    public var cfi: String?
    public var chapterId: String?
    public var chapterOffset: Double?
    public var pageIndex: Int?
    public var pageOffset: Double?
    public var updatedAt: String
    public var unknownFields: [String: JSONValue]

    public init(
        kind: Kind = .text,
        current: Double = 0,
        total: Double? = nil,
        percent: Double = 0,
        label: String? = nil,
        cfi: String? = nil,
        chapterId: String? = nil,
        chapterOffset: Double? = nil,
        pageIndex: Int? = nil,
        pageOffset: Double? = nil,
        updatedAt: String = NatsuDateFormatter.iso8601String(),
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.kind = kind
        self.current = current
        self.total = total
        self.percent = percent
        self.label = label
        self.cfi = cfi
        self.chapterId = chapterId
        self.chapterOffset = chapterOffset
        self.pageIndex = pageIndex
        self.pageOffset = pageOffset
        self.updatedAt = updatedAt
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case kind
        case current
        case total
        case percent
        case label
        case cfi
        case chapterId
        case chapterOffset
        case pageIndex
        case pageOffset
        case updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawKind = (try? container.decodeIfPresent(String.self, forKey: .kind)) ?? "text"
        self.kind = Kind(rawValue: rawKind) ?? .text
        self.current = (try? container.decodeIfPresent(Double.self, forKey: .current)) ?? 0
        self.total = try? container.decodeIfPresent(Double.self, forKey: .total)
        self.percent = (try? container.decodeIfPresent(Double.self, forKey: .percent)) ?? 0
        self.label = try? container.decodeIfPresent(String.self, forKey: .label)
        self.cfi = try? container.decodeIfPresent(String.self, forKey: .cfi)
        self.chapterId = try? container.decodeIfPresent(String.self, forKey: .chapterId)
        self.chapterOffset = try? container.decodeIfPresent(Double.self, forKey: .chapterOffset)
        self.pageIndex = try? container.decodeIfPresent(Int.self, forKey: .pageIndex)
        self.pageOffset = try? container.decodeIfPresent(Double.self, forKey: .pageOffset)
        self.updatedAt = (try? container.decodeIfPresent(String.self, forKey: .updatedAt)) ?? ""
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(current, forKey: .current)
        try container.encodeIfPresent(total, forKey: .total)
        try container.encode(percent, forKey: .percent)
        try container.encodeIfPresent(label, forKey: .label)
        try container.encodeIfPresent(cfi, forKey: .cfi)
        try container.encodeIfPresent(chapterId, forKey: .chapterId)
        try container.encodeIfPresent(chapterOffset, forKey: .chapterOffset)
        try container.encodeIfPresent(pageIndex, forKey: .pageIndex)
        try container.encodeIfPresent(pageOffset, forKey: .pageOffset)
        try container.encode(updatedAt, forKey: .updatedAt)
        try encodeUnknownFields(unknownFields, to: encoder)
    }
}
