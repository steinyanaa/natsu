import Foundation

/// Pure path, href, DOM id, and MIME helpers for the EPUB streaming engine.
/// Mirrors `src/readers/epubPaths.ts:L1-L72` plus traversal guards for `natsu-book://`.
public enum EpubPaths {
    public static let scheme = "natsu-book"

    private static let resourceExtensions: Set<String> = [
        "avif", "bmp", "gif", "jpg", "jpeg", "png", "svg", "webp",
        "otf", "ttf", "woff", "woff2"
    ]

    public static func isEmbeddableResourcePath(_ path: String) -> Bool {
        let clean = path.split(separator: "#", maxSplits: 1).first.map(String.init) ?? path
        let ext = (clean as NSString).pathExtension.lowercased()
        return resourceExtensions.contains(ext)
    }

    public static func normalizePath(_ value: String) -> String {
        var result = value
        while result.hasPrefix("/") {
            result.removeFirst()
        }
        return result
    }

    public static func dirname(_ value: String) -> String {
        guard let slashIndex = value.lastIndex(of: "/") else {
            return ""
        }
        return String(value[...slashIndex])
    }

    /// Resolves a relative href against a base archive path and normalizes `.` and `..`.
    /// Rejects traversal attempts that would escape the archive root by clamping at root
    /// during relative resolution, and `isSafeArchivePath` validates raw scheme requests.
    public static func resolvePath(basePath: String, href: String) -> String {
        let cleanHref = href.split(separator: "#", maxSplits: 1).first.map(String.init) ?? ""
        if cleanHref.isEmpty {
            return normalizePath(basePath)
        }

        let baseDir = dirname(normalizePath(basePath))
        let combined = cleanHref.hasPrefix("/") ? normalizePath(cleanHref) : baseDir + cleanHref
        let decoded = combined.removingPercentEncoding ?? combined

        var segments: [String] = []
        for part in decoded.split(separator: "/", omittingEmptySubsequences: true) {
            if part == "." {
                continue
            }
            if part == ".." {
                if !segments.isEmpty {
                    segments.removeLast()
                }
                continue
            }
            segments.append(String(part))
        }

        return segments.joined(separator: "/")
    }

    /// Strictly validates a raw path from a `natsu-book://` request before archive lookup.
    /// Rejects external schemes, null bytes, backslashes, and `..` traversal components.
    public static func safeArchivePath(from requestURL: URL) -> String? {
        guard requestURL.scheme?.lowercased() == scheme else {
            return nil
        }

        let rawPath = requestURL.path
        let decoded = rawPath.removingPercentEncoding ?? rawPath

        if decoded.contains("\0") || decoded.contains("\\") {
            return nil
        }

        let trimmed = normalizePath(decoded)
        if trimmed.isEmpty {
            return nil
        }

        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("file://") {
            return nil
        }

        let parts = trimmed.split(separator: "/", omittingEmptySubsequences: false)
        for part in parts {
            if part == ".." {
                return nil
            }
        }

        let normalized = parts
            .filter { !$0.isEmpty && $0 != "." }
            .map(String.init)
            .joined(separator: "/")

        return normalized.isEmpty ? nil : normalized
    }

    public static func bookURL(bookId: String, archivePath: String) -> String {
        let normalized = normalizePath(archivePath)
        let encodedPath = normalized
            .split(separator: "/", omittingEmptySubsequences: false)
            .map { segment -> String in
                String(segment).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String(segment)
            }
            .joined(separator: "/")
        return "\(scheme)://\(bookId)/\(encodedPath)"
    }

    public static func decodeFragment(_ value: String) -> String {
        value.removingPercentEncoding ?? value
    }

    public static func splitHref(_ href: String) -> (path: String, fragment: String?) {
        guard let hashIndex = href.firstIndex(of: "#") else {
            return (href, nil)
        }
        let path = String(href[..<hashIndex])
        let rawFragment = String(href[href.index(after: hashIndex)...])
        return (path, rawFragment.isEmpty ? nil : decodeFragment(rawFragment))
    }

    /// Produces a collision-safe DOM id matching `chapterDomId` in `src/readers/epubPaths.ts:L42-L44`.
    public static func chapterDomId(_ chapterPath: String) -> String {
        "epub-chapter-\(jsEncodeURIComponent(normalizePath(chapterPath)).replacingOccurrences(of: "%", with: "_"))"
    }

    /// Produces a collision-safe anchor DOM id matching `anchorDomId` in `src/readers/epubPaths.ts:L46-L48`.
    public static func anchorDomId(chapterPath: String, anchorId: String) -> String {
        "\(chapterDomId(chapterPath))__\(jsEncodeURIComponent(anchorId).replacingOccurrences(of: "%", with: "_"))"
    }

    public static func isExternalResource(_ href: String) -> Bool {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("#") {
            return true
        }
        return matchesSchemePrefix(trimmed)
    }

    public static func isExternalLink(_ href: String) -> Bool {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("//") {
            return true
        }
        return matchesSchemePrefix(trimmed)
    }

    public static func mimeFromPath(_ path: String, fallback: String = "application/octet-stream") -> String {
        let lower = path.lowercased()
        if lower.hasSuffix(".avif") { return "image/avif" }
        if lower.hasSuffix(".bmp") { return "image/bmp" }
        if lower.hasSuffix(".gif") { return "image/gif" }
        if lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") { return "image/jpeg" }
        if lower.hasSuffix(".png") { return "image/png" }
        if lower.hasSuffix(".svg") { return "image/svg+xml" }
        if lower.hasSuffix(".webp") { return "image/webp" }
        if lower.hasSuffix(".otf") { return "font/otf" }
        if lower.hasSuffix(".ttf") { return "font/ttf" }
        if lower.hasSuffix(".woff") { return "font/woff" }
        if lower.hasSuffix(".woff2") { return "font/woff2" }
        if lower.hasSuffix(".css") { return "text/css; charset=utf-8" }
        if lower.hasSuffix(".xhtml") { return "application/xhtml+xml; charset=utf-8" }
        if lower.hasSuffix(".html") || lower.hasSuffix(".htm") { return "text/html; charset=utf-8" }
        if lower.hasSuffix(".xml") || lower.hasSuffix(".ncx") || lower.hasSuffix(".opf") {
            return "application/xml; charset=utf-8"
        }
        return fallback
    }

    private static func matchesSchemePrefix(_ value: String) -> Bool {
        guard let colonIndex = value.firstIndex(of: ":"), colonIndex > value.startIndex else {
            return false
        }
        let prefix = value[..<colonIndex]
        return prefix.allSatisfy { ch in
            ("a"..."z").contains(ch) || ("A"..."Z").contains(ch)
        }
    }

    /// Matches JavaScript `encodeURIComponent` unreserved characters: A-Z a-z 0-9 - _ . ! ~ * ' ( )
    private static func jsEncodeURIComponent(_ value: String) -> String {
        var allowed = CharacterSet()
        allowed.insert(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
