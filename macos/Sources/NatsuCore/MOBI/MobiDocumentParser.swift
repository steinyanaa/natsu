import CLibMobi
import Foundation

public enum MobiParserError: Error, LocalizedError, Equatable {
    case emptyInput
    case drmProtected
    case corruptArchive
    case allocationFailed

    public var errorDescription: String? {
        switch self {
        case .emptyInput: return "MOBI/AZW3 file is empty."
        case .drmProtected: return "DRM-encrypted Kindle files are not supported."
        case .corruptArchive: return "Unable to parse MOBI/AZW3 container."
        case .allocationFailed: return "Out of memory while parsing MOBI/AZW3 container."
        }
    }
}

/// Native Swift MOBI / AZW3 parser wrapping the static `CLibMobi` C target.
/// Tries KF8 parsing before falling back to PalmDOC/MOBI7 and sanitizes chapter HTML
/// strictly to `allowedTags` while preserving `<ruby>`, `<rt>`, and `<rp>`.
/// Mirrors `src/readers/mobi.ts:L4-L107`.
public enum MobiDocumentParser {
    public static let allowedTags: Set<String> = [
        "p", "div", "span", "br", "hr", "a", "img", "em", "strong", "b", "i", "u", "s",
        "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "pre", "code", "ul", "ol", "li",
        "table", "thead", "tbody", "tr", "th", "td", "caption", "col", "colgroup",
        "figure", "figcaption", "ruby", "rt", "rp", "sup", "sub"
    ]

    public static let allowedAttributes: [String: Set<String>] = [
        "a": ["href", "title"],
        "img": ["src", "alt", "width", "height"],
        "*": ["class", "id", "style", "lang", "dir"]
    ]

    private static let voidTags: Set<String> = ["br", "hr", "img", "col"]

    public static func parse(
        data: Data,
        fallbackTitle: String,
        formatHint: BookFormat = .mobi
    ) throws -> ParsedTextDocument {
        guard !data.isEmpty else {
            throw MobiParserError.emptyInput
        }

        guard let docPtr = natsu_mobi_init() else {
            throw MobiParserError.allocationFailed
        }
        defer { natsu_mobi_free(docPtr) }

        let status: NatsuMobiStatus = data.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.bindMemory(to: UInt8.self).baseAddress else {
                return NATSU_MOBI_ERROR_INVALID_ARGS
            }
            let kf8Status = natsu_mobi_parse_kf8_buffer(base, data.count, docPtr)
            if kf8Status == NATSU_MOBI_SUCCESS || kf8Status == NATSU_MOBI_ERROR_DRM_UNSUPPORTED {
                return kf8Status
            }
            return natsu_mobi_parse_palmdoc_buffer(base, data.count, docPtr)
        }

        switch status {
        case NATSU_MOBI_SUCCESS:
            break
        case NATSU_MOBI_ERROR_DRM_UNSUPPORTED:
            throw MobiParserError.drmProtected
        case NATSU_MOBI_ERROR_OOM:
            throw MobiParserError.allocationFailed
        default:
            throw MobiParserError.corruptArchive
        }

        let rawDoc = docPtr.pointee
        let title = rawDoc.title.map { String(cString: $0) }
            .flatMap { $0.isEmpty ? nil : $0 } ?? fallbackTitle
        let author = rawDoc.author.map { String(cString: $0) }
            .flatMap { $0.isEmpty ? nil : $0 }

        let resolvedFormat: BookFormat = rawDoc.format == NATSU_MOBI_FORMAT_KF8 ? .azw3 : formatHint

        var chapters: [TextChapter] = []
        if let rawChapters = rawDoc.chapters, rawDoc.chapter_count > 0 {
            for index in 0..<rawDoc.chapter_count {
                let cChapter = rawChapters[index]
                let id = cChapter.id.map { String(cString: $0) } ?? "mobi-\(index + 1)"
                let chapterTitle = cChapter.title.map { String(cString: $0) } ?? "Chapter \(index + 1)"
                let rawHtml = cChapter.html.map { String(cString: $0) } ?? "<p></p>"
                let clean = sanitizeHtml(rawHtml)
                let plain = EpubSanitizer.stripTags(clean)
                    .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                chapters.append(
                    TextChapter(
                        id: id,
                        title: chapterTitle,
                        html: clean.isEmpty ? "<p></p>" : clean,
                        plainText: plain
                    )
                )
            }
        }

        if chapters.isEmpty {
            chapters = [
                TextChapter(id: "mobi-empty", title: title, html: "<p></p>", plainText: "")
            ]
        }

        var toc: [TocItem] = []
        if let rawToc = rawDoc.toc, rawDoc.toc_count > 0 {
            for index in 0..<rawDoc.toc_count {
                let entry = rawToc[index]
                let id = entry.id.map { String(cString: $0) } ?? "mobi-\(index + 1)"
                let label = entry.label.map { String(cString: $0) } ?? "Chapter \(index + 1)"
                let href = entry.href.map { String(cString: $0) }
                toc.append(TocItem(id: id, label: label, href: href))
            }
        }
        if toc.isEmpty {
            toc = chapters.map { TocItem(id: $0.id, label: $0.title) }
        }

        return ParsedTextDocument(
            format: resolvedFormat,
            title: title,
            author: author,
            chapters: chapters,
            toc: toc
        )
    }

    public static func parse(fileURL: URL) throws -> ParsedTextDocument {
        let data = try Data(contentsOf: fileURL)
        let title = fileURL.deletingPathExtension().lastPathComponent
        let hint: BookFormat = fileURL.pathExtension.lowercased() == "azw3" ? .azw3 : .mobi
        return try parse(data: data, fallbackTitle: title.isEmpty ? "Untitled" : title, formatHint: hint)
    }

    /// Whitelist HTML sanitizer matching `src/readers/mobi.ts:L4-L46`.
    /// Removes disallowed tags (and entire subtrees for script/style/iframe/object/svg/form/etc.),
    /// strips disallowed attributes and `javascript:` / `data:` URLs, and preserves `<ruby>`, `<rt>`, `<rp>`.
    public static func sanitizeHtml(_ html: String) -> String {
        var working = html

        // Strip dangerous container elements along with their content first
        for dangerous in ["script", "style", "iframe", "object", "embed", "noscript", "head", "title"] {
            if let regex = try? NSRegularExpression(
                pattern: #"<\#(dangerous)\b[^>]*>[\s\S]*?</\#(dangerous)>"#,
                options: [.caseInsensitive]
            ) {
                working = regex.stringByReplacingMatches(
                    in: working,
                    range: NSRange(location: 0, length: (working as NSString).length),
                    withTemplate: ""
                )
            }
        }

        // Remove HTML comments
        if let commentRegex = try? NSRegularExpression(pattern: #"<!--[\s\S]*?-->"#, options: []) {
            working = commentRegex.stringByReplacingMatches(
                in: working,
                range: NSRange(location: 0, length: (working as NSString).length),
                withTemplate: ""
            )
        }

        // Filter remaining tags against allowedTags and allowedAttributes
        guard let tagRegex = try? NSRegularExpression(
            pattern: #"<(/?)([a-zA-Z][a-zA-Z0-9:-]*)([^>]*)>"#,
            options: []
        ) else {
            return working
        }

        let ns = working as NSString
        let matches = tagRegex.matches(in: working, range: NSRange(location: 0, length: ns.length))
        var output = ""
        var lastIndex = 0
        var droppedTagStack: [String] = []

        for match in matches {
            let textRange = NSRange(location: lastIndex, length: match.range.location - lastIndex)
            if droppedTagStack.isEmpty && textRange.length > 0 {
                output += ns.substring(with: textRange)
            }
            lastIndex = match.range.upperBound

            let isClosing = ns.substring(with: match.range(at: 1)) == "/"
            let rawTag = ns.substring(with: match.range(at: 2))
            let tag = rawTag.lowercased()
            let rawAttrs = ns.substring(with: match.range(at: 3))
            let isSelfClosing = rawAttrs.trimmingCharacters(in: .whitespaces).hasSuffix("/")

            if !allowedTags.contains(tag) {
                // Keep body/html inner text while dropping truly disallowed non-document elements
                if tag == "html" || tag == "body" {
                    continue
                }
                if isClosing {
                    if let idx = droppedTagStack.lastIndex(of: tag) {
                        droppedTagStack.removeSubrange(idx...)
                    }
                } else if !isSelfClosing && !voidTags.contains(tag) {
                    droppedTagStack.append(tag)
                }
                continue
            }

            guard droppedTagStack.isEmpty else {
                continue
            }

            if isClosing {
                if !voidTags.contains(tag) {
                    output += "</\(tag)>"
                }
                continue
            }

            let sanitizedAttrs = sanitizeAttributes(rawAttrs, forTag: tag)
            let suffix = (isSelfClosing || voidTags.contains(tag)) ? " />" : ">"
            output += "<\(tag)\(sanitizedAttrs)\(suffix)"
        }

        if droppedTagStack.isEmpty && lastIndex < ns.length {
            output += ns.substring(from: lastIndex)
        }

        return output
    }

    private static func sanitizeAttributes(_ rawAttrs: String, forTag tag: String) -> String {
        guard let attrRegex = try? NSRegularExpression(
            pattern: #"([a-zA-Z_:][a-zA-Z0-9_.:-]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>"'/]+))"#,
            options: []
        ) else {
            return ""
        }

        let tagAllowed = allowedAttributes[tag] ?? []
        let globalAllowed = allowedAttributes["*"] ?? []
        let ns = rawAttrs as NSString
        var kept: [String] = []

        for match in attrRegex.matches(in: rawAttrs, range: NSRange(location: 0, length: ns.length)) {
            let name = ns.substring(with: match.range(at: 1)).lowercased()
            guard tagAllowed.contains(name) || globalAllowed.contains(name) else {
                continue
            }

            var value = ""
            for idx in 2...4 {
                let r = match.range(at: idx)
                if r.location != NSNotFound {
                    value = ns.substring(with: r)
                    break
                }
            }

            if name == "href" || name == "src" {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if trimmed.hasPrefix("javascript:") || trimmed.hasPrefix("data:") {
                    continue
                }
            }

            let escaped = value
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            kept.append(#" \#(name)="\#(escaped)""#)
        }

        return kept.joined()
    }
}
