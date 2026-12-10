import Foundation
#if canImport(Compression)
import Compression
#endif

/// Minimal, zero-dependency ZIP archive reader for extracting cover images from EPUB and CBZ/ZIP archives.
/// Supports Stored (method 0) on all platforms and Deflate (method 8) via Apple `Compression`.
public struct ZipArchiveReader: Sendable {
    public struct Entry: Sendable, Equatable {
        public let path: String
        public let compressionMethod: UInt16
        public let compressedSize: Int
        public let uncompressedSize: Int
        public let localHeaderOffset: Int
    }

    public enum ZipError: Error, Sendable, Equatable {
        case invalidArchive
        case unsupportedCompressionMethod(UInt16)
        case decompressionFailed
        case entryNotFound(String)
    }

    private let data: Data
    public let entries: [Entry]

    public init(data: Data) throws {
        self.data = data
        self.entries = try Self.parseCentralDirectory(in: data)
    }

    public init(url: URL) throws {
        let data = try Data(contentsOf: url)
        try self.init(data: data)
    }

    public func extractEntry(named path: String) throws -> Data {
        let normalizedTarget = Self.normalizePath(path)
        guard let entry = entries.first(where: { Self.normalizePath($0.path) == normalizedTarget }) else {
            throw ZipError.entryNotFound(path)
        }
        return try extract(entry)
    }

    public func extract(_ entry: Entry) throws -> Data {
        let offset = entry.localHeaderOffset
        guard offset >= 0, offset + 30 <= data.count else {
            throw ZipError.invalidArchive
        }
        guard Self.readUInt32(data, offset: offset) == 0x04034b50 else {
            throw ZipError.invalidArchive
        }

        let nameLen = Int(Self.readUInt16(data, offset: offset + 26))
        let extraLen = Int(Self.readUInt16(data, offset: offset + 28))
        let dataStart = offset + 30 + nameLen + extraLen
        let dataEnd = dataStart + entry.compressedSize
        guard dataStart >= 0, dataEnd <= data.count else {
            throw ZipError.invalidArchive
        }

        let compressed = data.subdata(in: dataStart..<dataEnd)
        switch entry.compressionMethod {
        case 0:
            return compressed
        case 8:
            #if canImport(Compression)
            return try Self.inflateDeflate(compressed, expectedSize: entry.uncompressedSize)
            #else
            throw ZipError.unsupportedCompressionMethod(8)
            #endif
        default:
            throw ZipError.unsupportedCompressionMethod(entry.compressionMethod)
        }
    }

    // MARK: - EPUB & CBZ Cover Resolution

    private static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "webp", "gif", "avif", "bmp"]

    /// Extracts the cover image bytes from an EPUB archive by resolving `META-INF/container.xml` -> OPF cover manifest.
    public func extractEpubCoverImage() -> Data? {
        if let containerData = try? extractEntry(named: "META-INF/container.xml"),
           let containerXML = String(data: containerData, encoding: .utf8),
           let opfPath = Self.extractAttribute(named: "full-path", in: containerXML),
           let opfData = try? extractEntry(named: opfPath),
           let opfXML = String(data: opfData, encoding: .utf8) {
            let opfDir = (opfPath as NSString).deletingLastPathComponent
            if let coverHref = Self.resolveCoverHref(fromOpfXML: opfXML) {
                let fullCoverPath = opfDir.isEmpty ? coverHref : "\(opfDir)/\(coverHref)"
                if let imageData = try? extractEntry(named: fullCoverPath) {
                    return imageData
                }
            }
        }

        // Fallback: look for any entry with "cover" in its filename, then first image entry.
        let imageEntries = sortedImageEntries()
        if let namedCover = imageEntries.first(where: { $0.path.lowercased().contains("cover") }),
           let imageData = try? extract(namedCover) {
            return imageData
        }
        if let first = imageEntries.first,
           let imageData = try? extract(first) {
            return imageData
        }
        return nil
    }

    /// Extracts the first naturally-sorted image page from a CBZ/ZIP comic archive.
    public func extractComicCoverImage() -> Data? {
        guard let first = sortedImageEntries().first else {
            return nil
        }
        return try? extract(first)
    }

    public func sortedImageEntries() -> [Entry] {
        entries
            .filter { entry in
                let lower = entry.path.lowercased()
                if lower.hasPrefix("__macosx/") || lower.hasSuffix("/") {
                    return false
                }
                let ext = (lower as NSString).pathExtension
                return Self.imageExtensions.contains(ext)
            }
            .sorted {
                $0.path.compare($1.path, options: [.numeric, .caseInsensitive]) == .orderedAscending
            }
    }

    // MARK: - XML Helpers

    private static func resolveCoverHref(fromOpfXML xml: String) -> String? {
        // Strategy 1: EPUB 3 `properties="cover-image"` on <item ...>
        if let itemTagRange = xml.range(of: #"<item[^>]*properties\s*=\s*["'][^"']*cover-image[^"']*["'][^>]*>"#, options: .regularExpression) {
            let tag = String(xml[itemTagRange])
            if let href = extractAttribute(named: "href", in: tag) {
                return href
            }
        }

        // Strategy 2: EPUB 2 `<meta name="cover" content="cover-id" />`
        if let metaRange = xml.range(of: #"<meta[^>]*name\s*=\s*["']cover["'][^>]*>"#, options: .regularExpression) {
            let metaTag = String(xml[metaRange])
            if let coverId = extractAttribute(named: "content", in: metaTag) {
                let escapedId = NSRegularExpression.escapedPattern(for: coverId)
                let itemPattern = #"<item[^>]*id\s*=\s*["']\#(escapedId)["'][^>]*>"#
                if let itemRange = xml.range(of: itemPattern, options: .regularExpression) {
                    let itemTag = String(xml[itemRange])
                    if let href = extractAttribute(named: "href", in: itemTag) {
                        return href
                    }
                }
            }
        }

        return nil
    }

    private static func extractAttribute(named attribute: String, in xml: String) -> String? {
        let pattern = #"\#(attribute)\s*=\s*["']([^"']+)["']"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let nsRange = NSRange(xml.startIndex..<xml.endIndex, in: xml)
        guard let match = regex.firstMatch(in: xml, options: [], range: nsRange),
              match.numberOfRanges >= 2,
              let valueRange = Range(match.range(at: 1), in: xml) else {
            return nil
        }
        return String(xml[valueRange])
    }

    private static func normalizePath(_ path: String) -> String {
        var parts: [String] = []
        for component in path.replacingOccurrences(of: "\\", with: "/").split(separator: "/") {
            if component == "." || component.isEmpty { continue }
            if component == ".." {
                _ = parts.popLast()
            } else {
                parts.append(String(component))
            }
        }
        return parts.joined(separator: "/")
    }

    // MARK: - Central Directory Parsing

    private static func parseCentralDirectory(in data: Data) throws -> [Entry] {
        guard data.count >= 22 else { throw ZipError.invalidArchive }

        // Locate End of Central Directory signature (0x06054b50) scanning backwards from end.
        let minOffset = max(0, data.count - 65_557)
        var eocdOffset: Int?
        var idx = data.count - 22
        while idx >= minOffset {
            if readUInt32(data, offset: idx) == 0x06054b50 {
                eocdOffset = idx
                break
            }
            idx -= 1
        }

        guard let eocd = eocdOffset else { throw ZipError.invalidArchive }
        let entryCount = Int(readUInt16(data, offset: eocd + 10))
        let cdOffset = Int(readUInt32(data, offset: eocd + 16))
        guard cdOffset >= 0, cdOffset <= data.count else { throw ZipError.invalidArchive }

        var entries: [Entry] = []
        entries.reserveCapacity(entryCount)
        var cursor = cdOffset

        for _ in 0..<entryCount {
            guard cursor + 46 <= data.count,
                  readUInt32(data, offset: cursor) == 0x02014b50 else {
                throw ZipError.invalidArchive
            }

            let method = readUInt16(data, offset: cursor + 10)
            let compressedSize = Int(readUInt32(data, offset: cursor + 20))
            let uncompressedSize = Int(readUInt32(data, offset: cursor + 24))
            let nameLen = Int(readUInt16(data, offset: cursor + 28))
            let extraLen = Int(readUInt16(data, offset: cursor + 30))
            let commentLen = Int(readUInt16(data, offset: cursor + 32))
            let localHeaderOffset = Int(readUInt32(data, offset: cursor + 42))

            let nameStart = cursor + 46
            let nameEnd = nameStart + nameLen
            guard nameEnd <= data.count else { throw ZipError.invalidArchive }

            let nameData = data.subdata(in: nameStart..<nameEnd)
            let path = String(data: nameData, encoding: .utf8) ?? String(decoding: nameData, as: UTF8.self)
            entries.append(
                Entry(
                    path: path,
                    compressionMethod: method,
                    compressedSize: compressedSize,
                    uncompressedSize: uncompressedSize,
                    localHeaderOffset: localHeaderOffset
                )
            )
            cursor = nameEnd + extraLen + commentLen
        }

        return entries
    }

    private static func readUInt16(_ data: Data, offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32(_ data: Data, offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }

    #if canImport(Compression)
    private static func inflateDeflate(_ compressed: Data, expectedSize: Int) throws -> Data {
        let capacity = max(expectedSize, compressed.count * 4, 4096)
        var output = Data(count: capacity)
        let decodedCount = output.withUnsafeMutableBytes { dstPtr in
            compressed.withUnsafeBytes { srcPtr in
                guard let dst = dstPtr.bindMemory(to: UInt8.self).baseAddress,
                      let src = srcPtr.bindMemory(to: UInt8.self).baseAddress else {
                    return 0
                }
                return compression_decode_buffer(
                    dst,
                    capacity,
                    src,
                    compressed.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }
        guard decodedCount > 0 else {
            throw ZipError.decompressionFailed
        }
        output.count = decodedCount
        return output
    }
    #endif
}
