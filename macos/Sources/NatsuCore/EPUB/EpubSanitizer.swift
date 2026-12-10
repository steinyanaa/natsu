import Foundation

/// HTML/CSS sanitizer, layout detector, `@font-face` extractor, and footnote rewriter for EPUB chapters.
/// Mirrors `src/readers/epub.ts:L41-L588` using native Foundation/regex processing without browser DOM dependencies.
public enum EpubSanitizer {
    public struct SanitizedChapterResult: Equatable, Sendable {
        public let title: String
        public let html: String
        public let plainText: String
        public let layout: ChapterLayout
        public let viewport: ChapterViewport?
        public let embeddedFonts: [String]
    }

    // MARK: - @font-face extraction (src/readers/epub.ts:L41-L54)

    public static func extractFontFamilyNames(from css: String) -> [String] {
        var names: [String] = []
        let blockPattern = #"@font-face\s*\{[^}]*\}"#
        let familyPattern = #"font-family\s*:\s*(['"]?)([^;'"}\s]+(?:\s+[^;'"}\s]+)*)\1"#

        for block in matches(in: css, pattern: blockPattern, options: [.caseInsensitive]) {
            if let familyMatch = firstCapture(in: block, pattern: familyPattern, group: 2, options: [.caseInsensitive]) {
                let name = familyMatch.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty && !names.contains(name) {
                    names.append(name)
                }
            }
        }
        return names
    }

    // MARK: - CSS sanitization, URL rewriting, and scoping (src/readers/epub.ts:L105-L240)

    public static func stripCssImports(_ css: String) -> String {
        replacing(
            in: css,
            pattern: #"@import\s+(?:url\([^)]*\)|["'][^"']+["']|[^;]+)(?:\s+[^;]+)?;"#,
            with: "",
            options: [.caseInsensitive]
        )
    }

    public static func rewriteReaderCssUrls(
        _ style: String,
        basePath: String,
        bookId: String,
        availablePaths: Set<String>
    ) -> String {
        let stripped = stripCssImports(style)
        let pattern = #"url\(\s*(['"]?)(.*?)\1\s*\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return stripped
        }

        let ns = stripped as NSString
        let allMatches = regex.matches(in: stripped, range: NSRange(location: 0, length: ns.length))
        var result = stripped

        for match in allMatches.reversed() {
            let href = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            let replacement: String
            if href.isEmpty || EpubPaths.isExternalResource(href) {
                replacement = #"url("")"#
            } else {
                let resolved = EpubPaths.resolvePath(basePath: basePath, href: href)
                if availablePaths.contains(resolved) {
                    replacement = #"url("\#(EpubPaths.bookURL(bookId: bookId, archivePath: resolved))")"#
                } else {
                    replacement = #"url("")"#
                }
            }
            if let range = Range(match.range, in: result) {
                result.replaceSubrange(range, with: replacement)
            }
        }

        return result
    }

    public static func scopeCss(_ css: String, scopeSelector: String) -> String {
        var normalized = replacing(in: css, pattern: #"\.(/\*[\s\S]*?\*/)"#, with: "$1", options: [])
        normalized = replacing(in: normalized, pattern: #"/\*[\s\S]*?\*/"#, with: "", options: [])

        let pattern = #"(^|\})\s*([^@{}][^{]+)\{"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return normalized
        }

        let ns = normalized as NSString
        let allMatches = regex.matches(in: normalized, range: NSRange(location: 0, length: ns.length))
        var result = normalized

        for match in allMatches.reversed() {
            let prefix = ns.substring(with: match.range(at: 1))
            let selectors = ns.substring(with: match.range(at: 2))
            let scoped = splitSelectorList(selectors)
                .map { scopeSingleSelector($0, scopeSelector: scopeSelector) }
                .joined(separator: ", ")
            let replacement = "\(prefix) \(scoped) {"
            if let range = Range(match.range, in: result) {
                result.replaceSubrange(range, with: replacement)
            }
        }

        return result
    }

    private static func splitSelectorList(_ selectors: String) -> [String] {
        var result: [String] = []
        var current = ""
        var depth = 0
        var quote: Character?

        for ch in selectors {
            if let activeQuote = quote {
                current.append(ch)
                if ch == activeQuote {
                    quote = nil
                }
                continue
            }

            if ch == "\"" || ch == "'" {
                quote = ch
                current.append(ch)
                continue
            }

            if ch == "(" || ch == "[" { depth += 1 }
            if ch == ")" || ch == "]" { depth = max(0, depth - 1) }

            if ch == "," && depth == 0 {
                let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    result.append(trimmed)
                }
                current = ""
            } else {
                current.append(ch)
            }
        }

        let tail = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty {
            result.append(tail)
        }
        return result
    }

    private static func scopeSingleSelector(_ selector: String, scopeSelector: String) -> String {
        let trimmed = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }

        var rest = trimmed
        var scopeSuffix = ""
        var consumedDocumentElement = false
        let docRootPattern = #"^(?:html|body|:root)((?:[#.][\w-]+|\[[^\]]+\]|:[\w-]+(?:\([^)]*\))?)*)\s*"#

        while let regex = try? NSRegularExpression(pattern: docRootPattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: rest, range: NSRange(location: 0, length: (rest as NSString).length)) {
            consumedDocumentElement = true
            let ns = rest as NSString
            if match.range(at: 1).location != NSNotFound {
                scopeSuffix += ns.substring(with: match.range(at: 1))
            }
            let after = ns.substring(from: match.range.upperBound)
            rest = after.trimmingCharacters(in: .whitespaces)
        }

        if consumedDocumentElement {
            return rest.isEmpty ? "\(scopeSelector)\(scopeSuffix)" : "\(scopeSelector)\(scopeSuffix) \(rest)"
        }
        return "\(scopeSelector) \(trimmed)"
    }

    // MARK: - HTML Source Sanitization (src/readers/epub.ts:L109-L118, L242-L293)

    public static func sanitizeReaderHtmlSource(_ html: String) -> String {
        var result = html

        // Strip @import inside <style> blocks
        if let styleRegex = try? NSRegularExpression(
            pattern: #"<style\b([^>]*)>([\s\S]*?)</style>"#,
            options: [.caseInsensitive]
        ) {
            let ns = result as NSString
            let all = styleRegex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            for match in all.reversed() {
                let attrs = ns.substring(with: match.range(at: 1))
                let css = ns.substring(with: match.range(at: 2))
                let replacement = "<style\(attrs)>\(stripCssImports(css))</style>"
                if let range = Range(match.range, in: result) {
                    result.replaceSubrange(range, with: replacement)
                }
            }
        }

        // Remove <meta http-equiv="refresh" ...>
        result = replacing(
            in: result,
            pattern: #"<meta\b(?=[^>]*http-equiv\s*=\s*["']?refresh\b)[^>]*>"#,
            with: "",
            options: [.caseInsensitive]
        )

        // Unwrap <form> tags while preserving readable children
        result = replacing(in: result, pattern: #"</?form\b[^>]*>"#, with: "", options: [.caseInsensitive])

        // Remove active / form / embedded container elements and their contents
        result = replacing(
            in: result,
            pattern: #"<(script|iframe|object|embed|button|textarea|select|foreignObject)\b[^>]*>[\s\S]*?</\1>"#,
            with: "",
            options: [.caseInsensitive]
        )

        // Remove standalone or self-closing disallowed elements
        result = replacing(
            in: result,
            pattern: #"<(script|iframe|object|embed|button|textarea|select|input|animate|animateTransform|animateMotion|set|foreignObject)\b[^>]*\/?>"#,
            with: "",
            options: [.caseInsensitive]
        )

        // Strip all inline on* event handler attributes (quoted or unquoted)
        result = replacing(
            in: result,
            pattern: #"\s+on[a-z]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)"#,
            with: "",
            options: [.caseInsensitive]
        )

        return result
    }

    // MARK: - Viewport & Chapter Layout Detection (src/readers/epub.ts:L478-L520)

    public static func parseViewport(_ content: String?) -> ChapterViewport? {
        guard let content, !content.isEmpty else { return nil }
        guard let wStr = firstCapture(in: content, pattern: #"(?:^|,|\s)width\s*=\s*([0-9.]+)"#, group: 1, options: [.caseInsensitive]),
              let hStr = firstCapture(in: content, pattern: #"(?:^|,|\s)height\s*=\s*([0-9.]+)"#, group: 1, options: [.caseInsensitive]),
              let width = Double(wStr),
              let height = Double(hStr),
              width.isFinite, height.isFinite, width > 0, height > 0 else {
            return nil
        }
        return ChapterViewport(width: width, height: height)
    }

    public static func extractViewportMeta(from html: String) -> ChapterViewport? {
        let metaPattern = #"<meta\b[^>]*\bname\s*=\s*["']viewport["'][^>]*>"#
        guard let metaTag = matches(in: html, pattern: metaPattern, options: [.caseInsensitive]).first,
              let content = attributeValue(named: "content", in: metaTag) else {
            return nil
        }
        return parseViewport(content)
    }

    public static func detectChapterLayout(
        htmlClass: String,
        bodyClass: String,
        htmlStyle: String,
        bodyStyle: String,
        bodyHtml: String,
        viewport: ChapterViewport?,
        spineProperties: String
    ) -> ChapterLayout {
        let classText = "\(htmlClass) \(bodyClass)"

        if viewport != nil ||
            matchesRegex(
                classText,
                pattern: #"(?:^|\s)(?:cov|cov2|cov3|duokan-image-single|duokan-page-fullscreen|duokan-page-fitwindow)(?:\s|$)"#
            ) ||
            matchesRegex(
                spineProperties,
                pattern: #"(?:duokan-page-fullscreen|duokan-page-fitwindow|rendition:layout-pre-paginated)"#
            ) ||
            matchesRegex(bodyHtml, pattern: #"<svg[\s\S]+viewBox="#) {
            return .fixed
        }

        let combinedStyle = "\(htmlStyle);\(bodyStyle);\(bodyHtml)"
        if matchesRegex(classText, pattern: #"(?:^|\s)vrtl(?:\s|$)"#) ||
            matchesRegex(combinedStyle, pattern: #"(?:-epub-)?writing-mode\s*:\s*(?:vertical-rl|tb-rl)"#) {
            return .vertical
        }

        return .reflow
    }

    // MARK: - Internal Anchor & Footnote Rewriting (src/readers/epub.ts:L295-L393)

    private static let noteReferenceTypes: Set<String> = ["noteref"]
    private static let noteTargetTypes: Set<String> = ["footnote", "endnote"]
    private static let noteReferenceRoles: Set<String> = ["doc-noteref"]
    private static let noteTargetRoles: Set<String> = ["doc-footnote", "doc-endnote"]
    private static let noteReferenceClasses: Set<String> = [
        "noteref", "footnote-ref", "footnoteref", "note-ref", "notelink",
        "fn", "fnref", "fn-ref", "endnote-ref", "endnoteref",
        "sdfootnote", "duokan-footnote"
    ]
    private static let noteTargetClasses: Set<String> = [
        "footnote", "endnote", "fn", "fntext", "footnote-item", "endnote-item"
    ]

    public static func looksLikeNoteMarker(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 8 else { return false }
        let markerPattern = #"^[\s\[\(（【]*[*†‡§¶※]?\d{0,4}[*†‡§¶※]?[\s\]\)）】]*$"#
        let symbolPattern = #"[\d*†‡§¶※]"#
        return matchesRegex(trimmed, pattern: markerPattern) && matchesRegex(trimmed, pattern: symbolPattern)
    }

    public static func rewriteInternalAnchorsAndFootnotes(_ html: String, chapterPath: String) -> String {
        var result = html
        var referencedNoteTargetIds: Set<String> = []

        // 1. Rewrite all id="..." attributes to collision-safe anchorDomId and mark semantic note targets
        if let tagRegex = try? NSRegularExpression(pattern: #"<([a-zA-Z][a-zA-Z0-9:-]*)\b([^>]*)>"#, options: []) {
            let ns = result as NSString
            let all = tagRegex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            for match in all.reversed() {
                let tagName = ns.substring(with: match.range(at: 1))
                var attrs = ns.substring(with: match.range(at: 2))
                let isSelfClosing = attrs.trimmingCharacters(in: .whitespaces).hasSuffix("/")
                if isSelfClosing {
                    attrs = String(attrs.trimmingCharacters(in: .whitespaces).dropLast())
                }

                var rewrittenId: String?
                if let currentId = attributeValue(named: "id", in: attrs), !currentId.isEmpty {
                    let mapped = EpubPaths.anchorDomId(chapterPath: chapterPath, anchorId: currentId)
                    attrs = setAttribute(named: "id", value: mapped, in: attrs)
                    rewrittenId = mapped
                } else if tagName.lowercased() == "a",
                          let currentName = attributeValue(named: "name", in: attrs), !currentName.isEmpty {
                    let mapped = EpubPaths.anchorDomId(chapterPath: chapterPath, anchorId: currentName)
                    attrs = setAttribute(named: "id", value: mapped, in: attrs)
                    rewrittenId = mapped
                }

                let isSemanticTarget =
                    hasToken(attributeValue(named: "epub:type", in: attrs), in: noteTargetTypes) ||
                    hasToken(attributeValue(named: "role", in: attrs), in: noteTargetRoles) ||
                    hasToken(attributeValue(named: "class", in: attrs), in: noteTargetClasses)

                if isSemanticTarget {
                    attrs = setAttribute(named: "data-epub-note-target", value: "true", in: attrs)
                    if let rewrittenId {
                        attrs = setAttribute(named: "data-epub-note-id", value: rewrittenId, in: attrs)
                    }
                }

                let closing = isSelfClosing ? " />" : ">"
                let rebuilt = "<\(tagName)\(attrs)\(closing)"
                if let range = Range(match.range, in: result) {
                    result.replaceSubrange(range, with: rebuilt)
                }
            }
        }

        // 2. Rewrite <a href="..."> elements and tag semantic / <sup> / heuristic footnote references
        if let anchorRegex = try? NSRegularExpression(
            pattern: #"<a\b([^>]*)>([\s\S]*?)</a>"#,
            options: [.caseInsensitive]
        ) {
            let ns = result as NSString
            let all = anchorRegex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            for match in all.reversed() {
                var attrs = ns.substring(with: match.range(at: 1))
                let innerHtml = ns.substring(with: match.range(at: 2))

                guard let rawHref = attributeValue(named: "href", in: attrs)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                      !rawHref.isEmpty else {
                    continue
                }

                let lowerHref = rawHref.lowercased()
                if lowerHref.hasPrefix("javascript:") || lowerHref.hasPrefix("data:") {
                    attrs = removeAttribute(named: "href", in: attrs)
                } else if EpubPaths.isExternalLink(rawHref) {
                    attrs = setAttribute(named: "target", value: "_blank", in: attrs)
                    attrs = setAttribute(named: "rel", value: "noreferrer noopener", in: attrs)
                } else {
                    let parts = EpubPaths.splitHref(rawHref)
                    let targetPath = parts.path.isEmpty
                        ? EpubPaths.normalizePath(chapterPath)
                        : EpubPaths.resolvePath(basePath: chapterPath, href: rawHref)
                    let targetId = parts.fragment.map {
                        EpubPaths.anchorDomId(chapterPath: targetPath, anchorId: $0)
                    } ?? EpubPaths.chapterDomId(targetPath)

                    attrs = setAttribute(named: "href", value: "#\(targetId)", in: attrs)

                    if parts.fragment != nil {
                        let isSemanticRef =
                            hasToken(attributeValue(named: "epub:type", in: attrs), in: noteReferenceTypes) ||
                            hasToken(attributeValue(named: "role", in: attrs), in: noteReferenceRoles) ||
                            hasToken(attributeValue(named: "class", in: attrs), in: noteReferenceClasses)

                        let prefixText = ns.substring(to: match.range.location)
                        let isInsideSup = isInsideOpenTag("sup", inPrefix: prefixText)
                        let isInsideNav = isInsideOpenTag("nav", inPrefix: prefixText)
                        let plainInner = stripTags(innerHtml)
                        let isHeuristicRef = !isInsideNav && looksLikeNoteMarker(plainInner)

                        if isSemanticRef || isInsideSup || isHeuristicRef {
                            attrs = setAttribute(named: "data-epub-note-ref", value: "true", in: attrs)
                            attrs = setAttribute(named: "data-epub-note-target-id", value: targetId, in: attrs)
                            referencedNoteTargetIds.insert(targetId)
                        }
                    }
                }

                let rebuilt = "<a\(attrs)>\(innerHtml)</a>"
                if let range = Range(match.range, in: result) {
                    result.replaceSubrange(range, with: rebuilt)
                }
            }
        }

        // 3. Mark same-chapter elements referenced by note links as data-epub-note-target="true"
        for targetId in referencedNoteTargetIds {
            let escapedId = NSRegularExpression.escapedPattern(for: targetId)
            let pattern = #"<([a-zA-Z][a-zA-Z0-9:-]*)\b([^>]*\bid\s*=\s*["']\#(escapedId)["'][^>]*)>"#
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                let ns = result as NSString
                let all = regex.matches(in: result, range: NSRange(location: 0, length: ns.length))
                for match in all.reversed() {
                    let tagName = ns.substring(with: match.range(at: 1))
                    var attrs = ns.substring(with: match.range(at: 2))
                    attrs = setAttribute(named: "data-epub-note-target", value: "true", in: attrs)
                    attrs = setAttribute(named: "data-epub-note-id", value: targetId, in: attrs)
                    let rebuilt = "<\(tagName)\(attrs)>"
                    if let range = Range(match.range, in: result) {
                        result.replaceSubrange(range, with: rebuilt)
                    }
                }
            }
        }

        return result
    }

    // MARK: - Media URL Rewriting to natsu-book://

    public static func rewriteMediaUrls(
        _ html: String,
        chapterPath: String,
        bookId: String,
        availablePaths: Set<String>
    ) -> String {
        var result = html

        // Rewrite src, poster, href (on <image>), xlink:href, srcset, and inline style url(...)
        let mediaTagPattern = #"<(img|video|audio|source|image)\b([^>]*)>"#
        if let regex = try? NSRegularExpression(pattern: mediaTagPattern, options: [.caseInsensitive]) {
            let ns = result as NSString
            let all = regex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            for match in all.reversed() {
                let tagName = ns.substring(with: match.range(at: 1))
                let lowerTag = tagName.lowercased()
                var attrs = ns.substring(with: match.range(at: 2))
                let isSelfClosing = attrs.trimmingCharacters(in: .whitespaces).hasSuffix("/")
                if isSelfClosing {
                    attrs = String(attrs.trimmingCharacters(in: .whitespaces).dropLast())
                }

                let urlAttrs: [String] = lowerTag == "image" ? ["href", "xlink:href"] : ["src", "poster"]
                for attr in urlAttrs {
                    if let raw = attributeValue(named: attr, in: attrs) {
                        if let mapped = resolveBookResourceUrl(
                            raw,
                            basePath: chapterPath,
                            bookId: bookId,
                            availablePaths: availablePaths
                        ) {
                            attrs = setAttribute(named: attr, value: mapped, in: attrs)
                        } else {
                            attrs = removeAttribute(named: attr, in: attrs)
                        }
                    }
                }

                if let srcset = attributeValue(named: "srcset", in: attrs) {
                    let rewritten = rewriteSrcset(
                        srcset,
                        basePath: chapterPath,
                        bookId: bookId,
                        availablePaths: availablePaths
                    )
                    attrs = setAttribute(named: "srcset", value: rewritten, in: attrs)
                }

                let closing = isSelfClosing ? " />" : ">"
                let rebuilt = "<\(tagName)\(attrs)\(closing)"
                if let range = Range(match.range, in: result) {
                    result.replaceSubrange(range, with: rebuilt)
                }
            }
        }

        // Rewrite inline style="..." url(...) references
        let styleAttrPattern = #"\bstyle\s*=\s*(["'])([\s\S]*?)\1"#
        if let regex = try? NSRegularExpression(pattern: styleAttrPattern, options: [.caseInsensitive]) {
            let ns = result as NSString
            let all = regex.matches(in: result, range: NSRange(location: 0, length: ns.length))
            for match in all.reversed() {
                let quote = ns.substring(with: match.range(at: 1))
                let styleVal = ns.substring(with: match.range(at: 2))
                let rewritten = rewriteReaderCssUrls(
                    styleVal,
                    basePath: chapterPath,
                    bookId: bookId,
                    availablePaths: availablePaths
                )
                let rebuilt = "style=\(quote)\(rewritten)\(quote)"
                if let range = Range(match.range, in: result) {
                    result.replaceSubrange(range, with: rebuilt)
                }
            }
        }

        return result
    }

    // MARK: - Complete Chapter Sanitization Pipeline

    public static func sanitizeChapter(
        rawHtml: String,
        chapterPath: String,
        bookId: String,
        availablePaths: Set<String>,
        stylesheetLoader: (String) -> String?,
        spineProperties: String
    ) -> SanitizedChapterResult {
        let safeSource = sanitizeReaderHtmlSource(rawHtml)
        let scopeSelector = "#\(EpubPaths.chapterDomId(chapterPath)) .epub-chapter-body"

        let htmlOpenTag = matches(in: safeSource, pattern: #"<html\b[^>]*>"#, options: [.caseInsensitive]).first ?? ""
        let bodyOpenTag = matches(in: safeSource, pattern: #"<body\b[^>]*>"#, options: [.caseInsensitive]).first ?? ""
        let bodyInner = extractBodyInnerHtml(from: safeSource)

        let htmlClass = attributeValue(named: "class", in: htmlOpenTag) ?? ""
        let bodyClass = attributeValue(named: "class", in: bodyOpenTag) ?? ""
        let htmlStyle = attributeValue(named: "style", in: htmlOpenTag) ?? ""
        let bodyStyle = attributeValue(named: "style", in: bodyOpenTag) ?? ""

        let viewport = extractViewportMeta(from: safeSource)
        let layout = detectChapterLayout(
            htmlClass: htmlClass,
            bodyClass: bodyClass,
            htmlStyle: htmlStyle,
            bodyStyle: bodyStyle,
            bodyHtml: bodyInner,
            viewport: viewport,
            spineProperties: spineProperties
        )

        var scopedStyles: [String] = []
        var embeddedFonts: [String] = []

        // External <link rel="stylesheet" href="...">
        for linkTag in matches(in: safeSource, pattern: #"<link\b[^>]*>"#, options: [.caseInsensitive]) {
            let rel = attributeValue(named: "rel", in: linkTag) ?? ""
            guard matchesRegex(rel, pattern: #"\bstylesheet\b"#),
                  let href = attributeValue(named: "href", in: linkTag),
                  !EpubPaths.isExternalResource(href) else {
                continue
            }
            let cssPath = EpubPaths.resolvePath(basePath: chapterPath, href: href)
            if let css = stylesheetLoader(cssPath) {
                let rewritten = rewriteReaderCssUrls(
                    stripCssImports(css),
                    basePath: cssPath,
                    bookId: bookId,
                    availablePaths: availablePaths
                )
                scopedStyles.append(scopeCss(rewritten, scopeSelector: scopeSelector))
                for font in extractFontFamilyNames(from: css) where !embeddedFonts.contains(font) {
                    embeddedFonts.append(font)
                }
            }
        }

        // Inline <style> blocks
        if let styleRegex = try? NSRegularExpression(pattern: #"<style\b[^>]*>([\s\S]*?)</style>"#, options: [.caseInsensitive]) {
            let ns = safeSource as NSString
            for match in styleRegex.matches(in: safeSource, range: NSRange(location: 0, length: ns.length)) {
                let css = ns.substring(with: match.range(at: 1))
                if !css.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let rewritten = rewriteReaderCssUrls(
                        css,
                        basePath: chapterPath,
                        bookId: bookId,
                        availablePaths: availablePaths
                    )
                    scopedStyles.append(scopeCss(rewritten, scopeSelector: scopeSelector))
                    for font in extractFontFamilyNames(from: css) where !embeddedFonts.contains(font) {
                        embeddedFonts.append(font)
                    }
                }
            }
        }

        // Strip <style> and <link> tags from body content after hoisting
        var cleanedBody = replacing(in: bodyInner, pattern: #"<style\b[^>]*>[\s\S]*?</style>"#, with: "", options: [.caseInsensitive])
        cleanedBody = replacing(in: cleanedBody, pattern: #"<link\b[^>]*>"#, with: "", options: [.caseInsensitive])
        cleanedBody = rewriteMediaUrls(cleanedBody, chapterPath: chapterPath, bookId: bookId, availablePaths: availablePaths)
        cleanedBody = rewriteInternalAnchorsAndFootnotes(cleanedBody, chapterPath: chapterPath)

        let bodyAttrs = buildEpubBodyAttributes(
            htmlOpenTag: htmlOpenTag,
            bodyOpenTag: bodyOpenTag,
            chapterPath: chapterPath,
            bookId: bookId,
            availablePaths: availablePaths
        )

        let stylesHtml = scopedStyles.map { "<style>\($0)</style>" }.joined()
        let finalBody = cleanedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "<p></p>" : cleanedBody
        let finalHtml = "\(stylesHtml)<div \(bodyAttrs)>\(finalBody)</div>"

        let title = extractChapterTitle(from: safeSource)
        let plainText = stripTags(cleanedBody)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let resolvedViewport = viewport ?? (layout == .fixed ? ChapterViewport(width: 768, height: 1024) : nil)

        return SanitizedChapterResult(
            title: title,
            html: finalHtml,
            plainText: plainText,
            layout: layout,
            viewport: resolvedViewport,
            embeddedFonts: embeddedFonts
        )
    }

    /// Extracts footnote HTML directly from sanitized chapter HTML by rewritten `targetId`,
    /// enabling SwiftUI footnote popovers even when the target chapter is unmounted.
    public static func extractFootnoteHtml(from chapterHtml: String, targetId: String) -> String? {
        let escapedId = NSRegularExpression.escapedPattern(for: targetId)
        let blockPattern = #"<(aside|li|p|dd|div|section|blockquote|td)\b[^>]*\bid\s*=\s*["']\#(escapedId)["'][^>]*>([\s\S]*?)</\1>"#
        if let content = firstCapture(in: chapterHtml, pattern: blockPattern, group: 2, options: [.caseInsensitive]) {
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }

        // Inline anchor inside a parent block (e.g., <p><a id="..."/>Note text</p>)
        let containerPattern = #"<(p|li|dd|aside|section|blockquote|td|div)\b[^>]*>([\s\S]*?\bid\s*=\s*["']\#(escapedId)["'][\s\S]*?)</\1>"#
        if let content = firstCapture(in: chapterHtml, pattern: containerPattern, group: 2, options: [.caseInsensitive]) {
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }

        return nil
    }

    // MARK: - Private Helpers

    private static func resolveBookResourceUrl(
        _ href: String,
        basePath: String,
        bookId: String,
        availablePaths: Set<String>
    ) -> String? {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !EpubPaths.isExternalResource(trimmed) else {
            return nil
        }
        let resolved = EpubPaths.resolvePath(basePath: basePath, href: trimmed)
        guard availablePaths.contains(resolved) else {
            return nil
        }
        return EpubPaths.bookURL(bookId: bookId, archivePath: resolved)
    }

    private static func rewriteSrcset(
        _ srcset: String,
        basePath: String,
        bookId: String,
        availablePaths: Set<String>
    ) -> String {
        srcset
            .split(separator: ",")
            .map { candidate -> String in
                let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                let parts = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
                guard let href = parts.first, !href.isEmpty, !EpubPaths.isExternalResource(href) else {
                    return trimmed
                }
                if let mapped = resolveBookResourceUrl(
                    href,
                    basePath: basePath,
                    bookId: bookId,
                    availablePaths: availablePaths
                ) {
                    return ([mapped] + parts.dropFirst()).joined(separator: " ")
                }
                return trimmed
            }
            .joined(separator: ", ")
    }

    private static func buildEpubBodyAttributes(
        htmlOpenTag: String,
        bodyOpenTag: String,
        chapterPath: String,
        bookId: String,
        availablePaths: Set<String>
    ) -> String {
        let classes = [
            attributeValue(named: "class", in: htmlOpenTag),
            attributeValue(named: "class", in: bodyOpenTag)
        ]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        let id = attributeValue(named: "id", in: bodyOpenTag) ?? attributeValue(named: "id", in: htmlOpenTag)
        let lang = attributeValue(named: "lang", in: bodyOpenTag)
            ?? attributeValue(named: "lang", in: htmlOpenTag)
            ?? attributeValue(named: "xml:lang", in: bodyOpenTag)
            ?? attributeValue(named: "xml:lang", in: htmlOpenTag)
        let dir = attributeValue(named: "dir", in: bodyOpenTag) ?? attributeValue(named: "dir", in: htmlOpenTag)
        let styles = [
            attributeValue(named: "style", in: htmlOpenTag),
            attributeValue(named: "style", in: bodyOpenTag)
        ]
            .compactMap { $0 }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { rewriteReaderCssUrls($0, basePath: chapterPath, bookId: bookId, availablePaths: availablePaths) }
            .joined(separator: "; ")

        var parts: [String] = []
        let classAttr = classes.isEmpty ? "epub-chapter-body" : "epub-chapter-body \(escapeHtmlAttribute(classes))"
        parts.append(#"class="\#(classAttr)""#)

        if let id, !id.isEmpty {
            parts.append(#"data-epub-body-id="\#(escapeHtmlAttribute(id))""#)
        }
        if let lang, !lang.isEmpty {
            parts.append(#"lang="\#(escapeHtmlAttribute(lang))""#)
        }
        if let dir, !dir.isEmpty {
            parts.append(#"dir="\#(escapeHtmlAttribute(dir))""#)
        }
        if !styles.isEmpty {
            parts.append(#"style="\#(escapeHtmlAttribute(styles))""#)
        }
        return parts.joined(separator: " ")
    }

    private static func extractBodyInnerHtml(from html: String) -> String {
        if let body = firstCapture(in: html, pattern: #"<body\b[^>]*>([\s\S]*?)</body>"#, group: 1, options: [.caseInsensitive]) {
            return body
        }
        return html
    }

    private static func extractChapterTitle(from html: String) -> String {
        for tag in ["h1", "h2", "h3", "title"] {
            if let raw = firstCapture(in: html, pattern: #"<\#(tag)\b[^>]*>([\s\S]*?)</\#(tag)>"#, group: 1, options: [.caseInsensitive]) {
                let text = stripTags(raw).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    return text
                }
            }
        }
        return ""
    }

    private static func hasToken(_ value: String?, in tokens: Set<String>) -> Bool {
        guard let value else { return false }
        return value
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .contains { tokens.contains(String($0)) }
    }

    private static func isInsideOpenTag(_ tagName: String, inPrefix prefix: String) -> Bool {
        let openCount = matches(in: prefix, pattern: #"<\#(tagName)\b[^>]*>"#, options: [.caseInsensitive]).count
        let closeCount = matches(in: prefix, pattern: #"</\#(tagName)\s*>"#, options: [.caseInsensitive]).count
        return openCount > closeCount
    }

    private static func escapeHtmlAttribute(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    public static func stripTags(_ html: String) -> String {
        replacing(in: html, pattern: #"<[^>]+>"#, with: " ", options: [])
    }

    private static func attributeValue(named name: String, in tagOrAttrs: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        let pattern = #"(?:^|[\s<])\#(escaped)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>"']+))"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: tagOrAttrs, range: NSRange(location: 0, length: (tagOrAttrs as NSString).length)) else {
            return nil
        }
        let ns = tagOrAttrs as NSString
        for idx in 1...3 {
            let r = match.range(at: idx)
            if r.location != NSNotFound {
                return ns.substring(with: r)
            }
        }
        return nil
    }

    private static func setAttribute(named name: String, value: String, in attrs: String) -> String {
        let cleaned = removeAttribute(named: name, in: attrs)
        return #"\#(cleaned) \#(name)="\#(escapeHtmlAttribute(value))""#
    }

    private static func removeAttribute(named name: String, in attrs: String) -> String {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        return replacing(
            in: attrs,
            pattern: #"\s+\#(escaped)\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>"']+)"#,
            with: "",
            options: [.caseInsensitive]
        )
    }

    private static func matchesRegex(_ text: String, pattern: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return false
        }
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    private static func matches(
        in text: String,
        pattern: String,
        options: NSRegularExpression.Options
    ) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return []
        }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            ns.substring(with: $0.range)
        }
    }

    private static func firstCapture(
        in text: String,
        pattern: String,
        group: Int,
        options: NSRegularExpression.Options
    ) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options),
              let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
              match.numberOfRanges > group,
              match.range(at: group).location != NSNotFound else {
            return nil
        }
        return (text as NSString).substring(with: match.range(at: group))
    }

    private static func replacing(
        in text: String,
        pattern: String,
        with template: String,
        options: NSRegularExpression.Options
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return text
        }
        return regex.stringByReplacingMatches(
            in: text,
            range: NSRange(location: 0, length: (text as NSString).length),
            withTemplate: template
        )
    }
}
