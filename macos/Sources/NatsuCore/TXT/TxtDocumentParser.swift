import CoreFoundation
import Foundation

/// Native Swift TXT decoder with BOM detection, UTF-8 / GB18030 fallback at 1% replacement threshold,
/// and CJK/English chapter splitting. Mirrors `src/readers/text.ts:L3-L141`.
public enum TxtDocumentParser {
    public static let replacementThreshold: Double = 0.01
    public static let maxHeadingLength: Int = 80

    private static let chapterRegex: NSRegularExpression = {
        let pattern = #"^(?:第\s*[一二三四五六七八九十百千万零〇两\d]+\s*[章节卷回部篇].*|chapter\s+\d+.*|prologue|epilogue|序章|终章|終章).*"#
        return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()

    public static func decodeText(_ data: Data) -> String {
        let bytes = [UInt8](data)

        // UTF-8 BOM: EF BB BF
        if bytes.count >= 3, bytes[0] == 0xEF, bytes[1] == 0xBB, bytes[2] == 0xBF {
            return decodeUTF8Lossy(Data(bytes.dropFirst(3)))
        }

        // UTF-16LE BOM: FF FE
        if bytes.count >= 2, bytes[0] == 0xFF, bytes[1] == 0xFE {
            let payload = Data(bytes.dropFirst(2))
            if let decoded = String(data: payload, encoding: .utf16LittleEndian) {
                return decoded
            }
        }

        // UTF-16BE BOM: FE FF
        if bytes.count >= 2, bytes[0] == 0xFE, bytes[1] == 0xFF {
            let payload = Data(bytes.dropFirst(2))
            if let decoded = String(data: payload, encoding: .utf16BigEndian) {
                return decoded
            }
        }

        let utf8 = decodeUTF8Lossy(data)
        if replacementScore(utf8) < replacementThreshold {
            return utf8
        }

        let gbEncoding = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
            )
        )
        if let gbDecoded = String(data: data, encoding: gbEncoding) {
            return gbDecoded
        }

        return utf8
    }

    public static func parse(data: Data, title: String) -> ParsedTextDocument {
        let raw = decodeText(data)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\0", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if raw.isEmpty {
            let emptyChapter = TextChapter(
                id: "chapter-1",
                title: title,
                html: "<p></p>",
                plainText: ""
            )
            return ParsedTextDocument(
                format: .txt,
                title: title,
                chapters: [emptyChapter],
                toc: [TocItem(id: "chapter-1", label: title)]
            )
        }

        let lines = raw.components(separatedBy: "\n")
        var chapterStarts: [Int] = []

        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count <= maxHeadingLength && matchesChapterPattern(trimmed) {
                chapterStarts.append(index)
            }
        }

        if chapterStarts.count < 2 {
            let single = TextChapter(
                id: "chapter-1",
                title: title,
                html: paragraphHtml(raw),
                plainText: raw
            )
            return ParsedTextDocument(
                format: .txt,
                title: title,
                chapters: [single],
                toc: [TocItem(id: single.id, label: title)]
            )
        }

        var chapters: [TextChapter] = []
        chapters.reserveCapacity(chapterStarts.count)

        for (idx, start) in chapterStarts.enumerated() {
            let end = (idx + 1 < chapterStarts.count) ? chapterStarts[idx + 1] : lines.count
            let titleLine = lines[start].trimmingCharacters(in: .whitespacesAndNewlines)
            let bodyLines = (start + 1 < end) ? Array(lines[(start + 1)..<end]) : []
            let body = bodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)

            chapters.append(
                TextChapter(
                    id: "chapter-\(idx + 1)",
                    title: titleLine,
                    html: paragraphHtml(body),
                    plainText: body
                )
            )
        }

        let toc = chapters.map { TocItem(id: $0.id, label: $0.title) }
        return ParsedTextDocument(
            format: .txt,
            title: title,
            chapters: chapters,
            toc: toc
        )
    }

    public static func parse(fileURL: URL) throws -> ParsedTextDocument {
        let data = try Data(contentsOf: fileURL)
        let title = fileURL.deletingPathExtension().lastPathComponent
        return parse(data: data, title: title.isEmpty ? "Untitled" : title)
    }

    static func replacementScore(_ text: String) -> Double {
        guard !text.isEmpty else { return 1.0 }
        var replacements = 0
        var total = 0
        for scalar in text.unicodeScalars {
            total += 1
            if scalar.value == 0xFFFD {
                replacements += 1
            }
        }
        return total == 0 ? 1.0 : Double(replacements) / Double(total)
    }

    private static func decodeUTF8Lossy(_ data: Data) -> String {
        String(decoding: data, as: UTF8.self)
    }

    private static func matchesChapterPattern(_ line: String) -> Bool {
        guard !line.isEmpty else { return false }
        let ns = line as NSString
        return chapterRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil
    }

    private static func escapeHtml(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func paragraphHtml(_ text: String) -> String {
        guard let splitRegex = try? NSRegularExpression(pattern: #"\n{2,}"#, options: []) else {
            return "<p>\(escapeHtml(text))</p>"
        }
        let ns = text as NSString
        let matches = splitRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))

        var parts: [String] = []
        var cursor = 0
        for match in matches {
            let chunk = ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !chunk.isEmpty {
                parts.append(chunk)
            }
            cursor = match.range.upperBound
        }
        if cursor <= ns.length {
            let tail = ns.substring(from: cursor).trimmingCharacters(in: .whitespacesAndNewlines)
            if !tail.isEmpty {
                parts.append(tail)
            }
        }

        if parts.isEmpty {
            return "<p>\(escapeHtml(text))</p>"
        }

        return parts
            .map { "<p>\(escapeHtml($0).replacingOccurrences(of: "\n", with: "<br />"))</p>" }
            .joined()
    }
}
