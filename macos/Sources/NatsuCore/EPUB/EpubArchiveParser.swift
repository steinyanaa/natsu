import Foundation
import ZIPFoundation

public enum EpubParserError: Error, LocalizedError, Equatable {
    case invalidArchive
    case missingContainer
    case missingRootfile
    case missingEntry(String)
    case drmProtected
    case invalidPath(String)

    public var errorDescription: String? {
        switch self {
        case .invalidArchive: return "Unable to open EPUB ZIP archive."
        case .missingContainer: return "EPUB archive is missing META-INF/container.xml."
        case .missingRootfile: return "EPUB container.xml does not specify an OPF rootfile."
        case .missingEntry(let path): return "Missing EPUB archive entry: \(path)"
        case .drmProtected: return "DRM-protected EPUBs (Adobe ADEPT / Readium LCP) are not supported."
        case .invalidPath(let path): return "Rejected unsafe EPUB archive path: \(path)"
        }
    }
}

public struct EpubArchiveIndex: Equatable, Sendable {
    public let bookId: String
    public let title: String
    public let author: String?
    public let opfPath: String
    public let coverArchivePath: String?
    public let chapters: [EpubSpineChapterDescriptor]
    public let toc: [TocItem]
    public let isMangaEpub: Bool
}

/// Random-access streaming EPUB 2 & EPUB 3 parser backed by `ZIPFoundation`.
/// Indexes the archive without eagerly unpacking or decoding images/fonts at open time.
/// Mirrors `src/readers/epub.ts:L590-L799`.
public final class EpubArchiveParser: @unchecked Sendable {
    public let bookId: String
    private let archive: Archive
    private let lock = NSLock()
    private let entryMap: [String: Entry]
    private let availablePaths: Set<String>
    private let fallbackTitle: String

    private var cachedIndex: EpubArchiveIndex?
    private var cachedStylesheets: [String: String] = [:]
    private var cachedChapters: [Int: TextChapter] = [:]
    private var chapterIndexByDomId: [String: Int] = [:]

    public init(fileURL: URL, bookId: String = UUID().uuidString.lowercased(), fallbackTitle: String? = nil) throws {
        guard let archive = Archive(url: fileURL, accessMode: .read) else {
            throw EpubParserError.invalidArchive
        }
        self.bookId = bookId
        self.archive = archive
        self.fallbackTitle = fallbackTitle ?? fileURL.deletingPathExtension().lastPathComponent

        var map: [String: Entry] = [:]
        for entry in archive where entry.type == .file {
            map[EpubPaths.normalizePath(entry.path)] = entry
        }
        self.entryMap = map
        self.availablePaths = Set(map.keys)
    }

    public init(data: Data, bookId: String = UUID().uuidString.lowercased(), fallbackTitle: String = "Untitled") throws {
        guard let archive = Archive(data: data, accessMode: .read) else {
            throw EpubParserError.invalidArchive
        }
        self.bookId = bookId
        self.archive = archive
        self.fallbackTitle = fallbackTitle

        var map: [String: Entry] = [:]
        for entry in archive where entry.type == .file {
            map[EpubPaths.normalizePath(entry.path)] = entry
        }
        self.entryMap = map
        self.availablePaths = Set(map.keys)
    }

    // MARK: - Random-access asset streaming (for WKURLSchemeHandler)

    public func readAsset(at rawPath: String) throws -> (data: Data, mimeType: String) {
        let normalized = EpubPaths.normalizePath(rawPath)
        guard !normalized.isEmpty, !normalized.contains(".."), !normalized.contains("\\") else {
            throw EpubParserError.invalidPath(rawPath)
        }
        let data = try readEntryData(normalized)
        let mime = EpubPaths.mimeFromPath(normalized)
        return (data, mime)
    }

    public func hasAsset(at archivePath: String) -> Bool {
        availablePaths.contains(EpubPaths.normalizePath(archivePath))
    }

    // MARK: - Indexing (Container -> OPF -> Manifest -> Spine -> Nav/NCX)

    public func buildIndex() throws -> EpubArchiveIndex {
        if let existing = cachedIndex {
            return existing
        }

        try verifyNotDRMProtected()

        guard let containerXml = try? readEntryText("META-INF/container.xml") else {
            throw EpubParserError.missingContainer
        }
        let opfPath = try Self.parseContainer(xml: containerXml)
        let opfXml = try readEntryText(opfPath)
        let opf = Self.parseOpf(xml: opfXml)

        let coverPath = Self.findCoverArchivePath(
            opfPath: opfPath,
            manifest: opf.manifest,
            coverId: opf.coverId,
            availablePaths: availablePaths
        )

        // Locate EPUB3 nav or EPUB2 ncx table of contents
        let tocManifestItem =
            opf.manifest.values.first(where: { $0.properties.contains("nav") }) ??
            opf.manifest[opf.tocId] ??
            opf.manifest.values.first(where: { $0.mediaType.lowercased().contains("ncx") })

        var rawToc: [TocItem] = []
        var tocBasePath = opfPath
        if let tocItem = tocManifestItem {
            let tocPath = EpubPaths.resolvePath(basePath: opfPath, href: tocItem.href)
            if let tocText = try? readEntryText(tocPath) {
                tocBasePath = tocPath
                if tocItem.mediaType.lowercased().contains("ncx") {
                    rawToc = Self.parseNcx(xml: tocText)
                } else {
                    rawToc = Self.parseNavDocument(html: tocText)
                }
            }
        }

        var tocLabelByPath: [String: String] = [:]
        for item in rawToc {
            if let href = item.href {
                let resolved = EpubPaths.resolvePath(basePath: tocBasePath, href: href)
                if tocLabelByPath[resolved] == nil {
                    tocLabelByPath[resolved] = item.label
                }
            }
        }

        let linearSpine = opf.spine.filter(\.linear)
        let activeSpine = linearSpine.isEmpty ? opf.spine : linearSpine

        var descriptors: [EpubSpineChapterDescriptor] = []
        var chapterIds: Set<String> = []
        var domIdIndex: [String: Int] = [:]

        for spineItem in activeSpine {
            guard let manifestItem = opf.manifest[spineItem.idref] else { continue }
            let lowerMedia = manifestItem.mediaType.lowercased()
            guard lowerMedia.contains("html") || lowerMedia.contains("xml") || lowerMedia.isEmpty else {
                continue
            }

            let chapterPath = EpubPaths.resolvePath(basePath: opfPath, href: manifestItem.href)
            guard availablePaths.contains(chapterPath) else { continue }

            // Lightweight layout inspection of XHTML source without decoding any images or fonts
            let chapterSource = (try? readEntryText(chapterPath)) ?? ""
            let viewport = EpubSanitizer.extractViewportMeta(from: chapterSource)
            let htmlOpen = firstMatch(in: chapterSource, pattern: #"<html\b[^>]*>"#) ?? ""
            let bodyOpen = firstMatch(in: chapterSource, pattern: #"<body\b[^>]*>"#) ?? ""
            let layout = EpubSanitizer.detectChapterLayout(
                htmlClass: attr("class", in: htmlOpen) ?? "",
                bodyClass: attr("class", in: bodyOpen) ?? "",
                htmlStyle: attr("style", in: htmlOpen) ?? "",
                bodyStyle: attr("style", in: bodyOpen) ?? "",
                bodyHtml: chapterSource,
                viewport: viewport,
                spineProperties: spineItem.properties
            )

            let domId = EpubPaths.chapterDomId(chapterPath)
            let title = tocLabelByPath[chapterPath] ?? "Chapter \(descriptors.count + 1)"

            domIdIndex[domId] = descriptors.count
            chapterIds.insert(domId)
            descriptors.append(
                EpubSpineChapterDescriptor(
                    id: domId,
                    title: title,
                    archivePath: chapterPath,
                    spineProperties: spineItem.properties,
                    layout: layout,
                    viewport: viewport ?? (layout == .fixed ? ChapterViewport(width: 768, height: 1024) : nil)
                )
            )
        }

        let resolvedToc = Self.resolveTocItems(basePath: tocBasePath, toc: rawToc, chapterIds: chapterIds)
        let fallbackToc = descriptors.map { TocItem(id: $0.id, label: $0.title) }
        let isManga = MangaEpubLayoutEngine.isMangaEpub(format: .epub, layouts: descriptors.map(\.layout))

        let index = EpubArchiveIndex(
            bookId: bookId,
            title: opf.title.isEmpty ? fallbackTitle : opf.title,
            author: opf.author.isEmpty ? nil : opf.author,
            opfPath: opfPath,
            coverArchivePath: coverPath,
            chapters: descriptors,
            toc: resolvedToc.isEmpty ? fallbackToc : resolvedToc,
            isMangaEpub: isManga
        )

        self.chapterIndexByDomId = domIdIndex
        self.cachedIndex = index
        return index
    }

    // MARK: - On-Demand Chapter Loading & Footnote Resolution

    public func loadChapter(at index: Int) throws -> TextChapter {
        let epubIndex = try buildIndex()
        guard index >= 0 && index < epubIndex.chapters.count else {
            throw EpubParserError.missingEntry("chapter[\(index)]")
        }

        lock.lock()
        if let cached = cachedChapters[index] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let descriptor = epubIndex.chapters[index]
        let rawHtml = try readEntryText(descriptor.archivePath)
        let sanitized = EpubSanitizer.sanitizeChapter(
            rawHtml: rawHtml,
            chapterPath: descriptor.archivePath,
            bookId: bookId,
            availablePaths: availablePaths,
            stylesheetLoader: { [weak self] cssPath in
                self?.loadStylesheet(at: cssPath)
            },
            spineProperties: descriptor.spineProperties
        )

        let title = !descriptor.title.hasPrefix("Chapter ")
            ? descriptor.title
            : (!sanitized.title.isEmpty ? sanitized.title : descriptor.title)

        let chapter = TextChapter(
            id: descriptor.id,
            title: title,
            archivePath: descriptor.archivePath,
            html: sanitized.html,
            plainText: sanitized.plainText,
            layout: sanitized.layout,
            viewport: sanitized.viewport,
            embeddedFonts: sanitized.embeddedFonts
        )

        lock.lock()
        cachedChapters[index] = chapter
        lock.unlock()
        return chapter
    }

    /// Resolves a footnote target HTML directly from the archive even when the target chapter is unmounted.
    public func resolveFootnote(targetId: String) -> String? {
        guard let index = try? buildIndex() else { return nil }
        let chapterDomId: String
        if let range = targetId.range(of: "__") {
            chapterDomId = String(targetId[..<range.lowerBound])
        } else {
            chapterDomId = targetId
        }

        guard let chapterIdx = chapterIndexByDomId[chapterDomId],
              chapterIdx < index.chapters.count,
              let chapter = try? loadChapter(at: chapterIdx) else {
            return nil
        }

        return EpubSanitizer.extractFootnoteHtml(from: chapter.html, targetId: targetId)
    }

    /// Builds a `ParsedTextDocument` that only sanitizes chapters within `initialMountRadius`
    /// at open time, leaving distant chapters as lightweight placeholders to be loaded on demand
    /// via `loadChapter(at:)` and `readAsset(at:)`.
    public func buildLazyDocument(initialMountRadius: Int = MangaEpubLayoutEngine.defaultLazyRadius) throws -> ParsedTextDocument {
        let index = try buildIndex()
        var chapters: [TextChapter] = []
        chapters.reserveCapacity(index.chapters.count)

        for (i, descriptor) in index.chapters.enumerated() {
            if i <= initialMountRadius {
                chapters.append(try loadChapter(at: i))
            } else {
                chapters.append(
                    TextChapter(
                        id: descriptor.id,
                        title: descriptor.title,
                        archivePath: descriptor.archivePath,
                        html: "",
                        plainText: "",
                        layout: descriptor.layout,
                        viewport: descriptor.viewport,
                        embeddedFonts: []
                    )
                )
            }
        }

        if chapters.isEmpty {
            chapters = [
                TextChapter(id: "epub-empty", title: index.title, html: "<p></p>", plainText: "")
            ]
        }

        return ParsedTextDocument(
            bookId: bookId,
            format: .epub,
            title: index.title,
            author: index.author,
            coverArchivePath: index.coverArchivePath,
            chapters: chapters,
            toc: index.toc
        )
    }

    /// Convenience helper producing a full `ParsedTextDocument` (text/HTML only; images/fonts stay lazy on `natsu-book://`).
    public func parseDocument() throws -> ParsedTextDocument {
        let index = try buildIndex()
        var chapters: [TextChapter] = []
        chapters.reserveCapacity(index.chapters.count)

        for i in index.chapters.indices {
            chapters.append(try loadChapter(at: i))
        }

        if chapters.isEmpty {
            chapters = [
                TextChapter(id: "epub-empty", title: index.title, html: "<p></p>", plainText: "")
            ]
        }

        return ParsedTextDocument(
            bookId: bookId,
            format: .epub,
            title: index.title,
            author: index.author,
            coverArchivePath: index.coverArchivePath,
            chapters: chapters,
            toc: index.toc
        )
    }

    // MARK: - Static XML / HTML Parsers (Testable Pure Functions)

    public static func parseContainer(xml: String) throws -> String {
        let parser = SimpleXMLParser(xml: xml)
        let root = parser.parse()
        guard let rootfile = root.firstDescendant(localName: "rootfile"),
              let fullPath = rootfile.attributes["full-path"],
              !fullPath.isEmpty else {
            throw EpubParserError.missingRootfile
        }
        return EpubPaths.normalizePath(fullPath)
    }

    public struct ParsedOpf {
        public let title: String
        public let author: String
        public let manifest: [String: EpubManifestItem]
        public let spine: [EpubSpineItem]
        public let tocId: String
        public let coverId: String
    }

    public static func parseOpf(xml: String) -> ParsedOpf {
        let root = SimpleXMLParser(xml: xml).parse()
        let title = root.firstDescendant(localName: "title")?.textContent.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let author = root.firstDescendant(localName: "creator")?.textContent.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let coverId = root.descendants(localName: "meta")
            .first(where: { $0.attributes["name"]?.lowercased() == "cover" })?
            .attributes["content"] ?? ""

        var manifest: [String: EpubManifestItem] = [:]
        for item in root.descendants(localName: "item") {
            guard let id = item.attributes["id"], !id.isEmpty,
                  let href = item.attributes["href"], !href.isEmpty else {
                continue
            }
            manifest[id] = EpubManifestItem(
                id: id,
                href: href,
                mediaType: item.attributes["media-type"] ?? "",
                properties: item.attributes["properties"] ?? ""
            )
        }

        let spineElement = root.firstDescendant(localName: "spine")
        let tocId = spineElement?.attributes["toc"] ?? ""
        let spine: [EpubSpineItem] = root.descendants(localName: "itemref").compactMap { item in
            guard let idref = item.attributes["idref"], !idref.isEmpty else { return nil }
            return EpubSpineItem(
                idref: idref,
                linear: item.attributes["linear"]?.lowercased() != "no",
                properties: item.attributes["properties"] ?? ""
            )
        }

        return ParsedOpf(
            title: title,
            author: author,
            manifest: manifest,
            spine: spine,
            tocId: tocId,
            coverId: coverId
        )
    }

    public static func parseNavDocument(html: String) -> [TocItem] {
        // Prefer <nav epub:type="toc"> or <nav type="toc">, else first <nav>
        let navBlocks = allMatches(in: html, pattern: #"<nav\b[^>]*>[\s\S]*?</nav>"#)
        let chosenNav = navBlocks.first { block in
            let lower = block.lowercased()
            return lower.contains("epub:type=\"toc\"") ||
                lower.contains("epub:type='toc'") ||
                lower.contains("type=\"toc\"") ||
                lower.contains("type='toc'") ||
                lower.contains("toc")
        } ?? navBlocks.first

        guard let nav = chosenNav else { return [] }

        guard let anchorRegex = try? NSRegularExpression(
            pattern: #"<a\b([^>]*)>([\s\S]*?)</a>"#,
            options: [.caseInsensitive]
        ) else {
            return []
        }

        let ns = nav as NSString
        var items: [TocItem] = []
        for (idx, match) in anchorRegex.matches(in: nav, range: NSRange(location: 0, length: ns.length)).enumerated() {
            let attrs = ns.substring(with: match.range(at: 1))
            let inner = ns.substring(with: match.range(at: 2))
            let href = attr("href", in: attrs)
            let label = EpubSanitizer.stripTags(inner).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty else { continue }
            items.append(TocItem(id: href ?? "toc-\(idx + 1)", label: label, href: href))
        }
        return items
    }

    public static func parseNcx(xml: String) -> [TocItem] {
        let root = SimpleXMLParser(xml: xml).parse()
        return root.descendants(localName: "navPoint").enumerated().map { index, point in
            let id = point.attributes["id"] ?? "toc-\(index + 1)"
            let href = point.firstDescendant(localName: "content")?.attributes["src"]
            let rawLabel = point.firstDescendant(localName: "text")?.textContent
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let label = rawLabel.isEmpty ? "Chapter \(index + 1)" : rawLabel
            return TocItem(id: id, label: label, href: href)
        }
    }

    public static func resolveTocItems(basePath: String, toc: [TocItem], chapterIds: Set<String>) -> [TocItem] {
        toc.enumerated().compactMap { index, item in
            guard !item.label.isEmpty else { return nil }
            let resolvedId: String
            if let href = item.href, !href.isEmpty {
                let parts = EpubPaths.splitHref(href)
                let targetPath = (!parts.path.isEmpty || parts.fragment != nil)
                    ? EpubPaths.resolvePath(basePath: basePath, href: href)
                    : ""
                if !targetPath.isEmpty {
                    resolvedId = parts.fragment.map {
                        EpubPaths.anchorDomId(chapterPath: targetPath, anchorId: $0)
                    } ?? EpubPaths.chapterDomId(targetPath)
                } else {
                    resolvedId = item.id.isEmpty ? "toc-\(index + 1)" : item.id
                }
            } else {
                resolvedId = item.id.isEmpty ? "toc-\(index + 1)" : item.id
            }

            let targetChapterId: String
            if let range = resolvedId.range(of: "__") {
                targetChapterId = String(resolvedId[..<range.lowerBound])
            } else {
                targetChapterId = resolvedId
            }

            guard chapterIds.contains(targetChapterId) else { return nil }
            return TocItem(id: resolvedId, label: item.label, href: item.href, children: item.children)
        }
    }

    // MARK: - Private Archive Helpers

    private func verifyNotDRMProtected() throws {
        guard availablePaths.contains("META-INF/encryption.xml"),
              let xml = try? readEntryText("META-INF/encryption.xml") else {
            return
        }
        let lower = xml.lowercased()
        // Allow standard EPUB font obfuscation; reject Adobe ADEPT and Readium LCP DRM
        let hasFontObfuscationOnly =
            (lower.contains("http://www.idpf.org/2008/embedding") || lower.contains("http://ns.adobe.com/pdf/enc#rc")) &&
            !lower.contains("http://www.w3.org/2001/04/xmlenc#aes") &&
            !lower.contains("adept") &&
            !lower.contains("readium.org/lcp")

        if !hasFontObfuscationOnly &&
            (lower.contains("adept") || lower.contains("readium") || lower.contains("xmlenc#aes")) {
            throw EpubParserError.drmProtected
        }
    }

    private func loadStylesheet(at path: String) -> String? {
        let normalized = EpubPaths.normalizePath(path)
        lock.lock()
        if let cached = cachedStylesheets[normalized] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let text = try? readEntryText(normalized) else {
            return nil
        }

        lock.lock()
        cachedStylesheets[normalized] = text
        lock.unlock()
        return text
    }

    private func readEntryText(_ path: String) throws -> String {
        let data = try readEntryData(path)
        return String(decoding: data, as: UTF8.self)
    }

    private func readEntryData(_ path: String) throws -> Data {
        let normalized = EpubPaths.normalizePath(path)
        guard let entry = entryMap[normalized] else {
            throw EpubParserError.missingEntry(normalized)
        }

        lock.lock()
        defer { lock.unlock() }

        var data = Data()
        data.reserveCapacity(Int(entry.uncompressedSize))
        _ = try archive.extract(entry) { chunk in
            data.append(chunk)
        }
        return data
    }

    private static func findCoverArchivePath(
        opfPath: String,
        manifest: [String: EpubManifestItem],
        coverId: String,
        availablePaths: Set<String>
    ) -> String? {
        let coverItem =
            manifest[coverId] ??
            manifest.values.first(where: { $0.properties.contains("cover-image") }) ??
            manifest.values.first(where: {
                $0.mediaType.lowercased().hasPrefix("image/") &&
                ($0.id.lowercased().contains("cover") || $0.id.lowercased().contains("front"))
            }) ??
            manifest.values.first(where: {
                $0.mediaType.lowercased().hasPrefix("image/") &&
                ($0.href.lowercased().contains("cover") || $0.href.lowercased().contains("front"))
            })

        if let coverItem {
            let resolved = EpubPaths.resolvePath(basePath: opfPath, href: coverItem.href)
            if availablePaths.contains(resolved) {
                return resolved
            }
        }
        return nil
    }

    private static func firstMatch(in text: String, pattern: String) -> String? {
        allMatches(in: text, pattern: pattern).first
    }

    private static func allMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            ns.substring(with: $0.range)
        }
    }

    private static func attr(_ name: String, in tag: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        let pattern = #"(?:^|[\s<])\#(escaped)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>"']+))"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: tag, range: NSRange(location: 0, length: (tag as NSString).length)) else {
            return nil
        }
        let ns = tag as NSString
        for idx in 1...3 {
            let r = match.range(at: idx)
            if r.location != NSNotFound {
                return ns.substring(with: r)
            }
        }
        return nil
    }
}

// MARK: - Lightweight Namespace-Aware XML DOM (Foundation XMLParser)

private final class XMLNode {
    let localName: String
    let attributes: [String: String]
    var text: String = ""
    var children: [XMLNode] = []

    init(localName: String, attributes: [String: String]) {
        self.localName = localName
        self.attributes = attributes
    }

    var textContent: String {
        if children.isEmpty {
            return text
        }
        return text + children.map(\.textContent).joined()
    }

    func descendants(localName target: String) -> [XMLNode] {
        var result: [XMLNode] = []
        for child in children {
            if child.localName == target {
                result.append(child)
            }
            result.append(contentsOf: child.descendants(localName: target))
        }
        return result
    }

    func firstDescendant(localName target: String) -> XMLNode? {
        for child in children {
            if child.localName == target {
                return child
            }
            if let found = child.firstDescendant(localName: target) {
                return found
            }
        }
        return nil
    }
}

private final class SimpleXMLParser: NSObject, XMLParserDelegate {
    private let xmlData: Data
    private let root = XMLNode(localName: "#document", attributes: [:])
    private var stack: [XMLNode] = []

    init(xml: String) {
        self.xmlData = Data(xml.utf8)
        super.init()
    }

    func parse() -> XMLNode {
        stack = [root]
        let parser = XMLParser(data: xmlData)
        parser.shouldProcessNamespaces = true
        parser.delegate = self
        parser.parse()
        return root
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String]
    ) {
        let local = elementName.split(separator: ":").last.map(String.init) ?? elementName
        let node = XMLNode(localName: local, attributes: attributeDict)
        stack.last?.children.append(node)
        stack.append(node)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        stack.last?.text += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if stack.count > 1 {
            stack.removeLast()
        }
    }
}
