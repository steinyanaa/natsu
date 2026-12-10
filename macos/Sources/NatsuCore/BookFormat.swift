import Foundation

public enum BookCategory: String, Codable, Hashable, Sendable {
    case ebook
    case comic
    case document
}

public enum DocumentHandlerRank: String, Codable, Hashable, Sendable {
    case `default` = "Default"
    case alternate = "Alternate"
}

public enum BookFormat: String, CaseIterable, Codable, Hashable, Sendable {
    case epub
    case txt
    case mobi
    case azw3
    case pdf
    case cbz
    case zip
    case cbr
    case rar

    public static var supportedExtensions: [String] {
        allCases.map(\.rawValue)
    }

    public var displayName: String {
        switch self {
        case .epub: return "EPUB eBook"
        case .txt: return "Plain Text Book"
        case .mobi: return "Mobipocket eBook"
        case .azw3: return "Kindle Format 8 eBook"
        case .pdf: return "PDF Document"
        case .cbz: return "Comic Book ZIP Archive"
        case .zip: return "ZIP Archive"
        case .cbr: return "Comic Book RAR Archive"
        case .rar: return "RAR Archive"
        }
    }

    public var category: BookCategory {
        switch self {
        case .epub, .txt, .mobi, .azw3:
            return .ebook
        case .cbz, .zip, .cbr, .rar:
            return .comic
        case .pdf:
            return .document
        }
    }

    public var utTypeIdentifier: String {
        switch self {
        case .epub: return "org.idpf.epub-container"
        case .txt: return "public.plain-text"
        case .mobi: return "com.amazon.mobipocket-ebook"
        case .azw3: return "com.amazon.azw3-ebook"
        case .pdf: return "com.adobe.pdf"
        case .cbz: return "cx.c3.cbz-archive"
        case .zip: return "public.zip-archive"
        case .cbr: return "cx.c3.cbr-archive"
        case .rar: return "com.rarlab.rar-archive"
        }
    }

    public var handlerRank: DocumentHandlerRank {
        switch self {
        case .txt, .pdf, .zip, .rar, .epub:
            return .alternate
        case .mobi, .azw3, .cbz, .cbr:
            return .default
        }
    }

    public static func from(fileURL: URL) -> BookFormat? {
        from(extension: fileURL.pathExtension)
    }

    public static func from(path: String) -> BookFormat? {
        let ext = URL(fileURLWithPath: path).pathExtension
        return from(extension: ext)
    }

    public static func from(extension rawExtension: String) -> BookFormat? {
        let normalized = rawExtension.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        return BookFormat(rawValue: normalized)
    }

    public static func from(url: URL, explicitFormat: BookFormat? = nil) -> BookFormat? {
        if let explicitFormat {
            return explicitFormat
        }
        return from(extension: url.pathExtension)
    }

    public static func titleFromFile(_ path: String) -> String {
        let fileName = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        return fileName
            .replacingOccurrences(of: "[_-]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func titleFromURL(_ url: URL) -> String {
        let rawName = url.lastPathComponent
        guard !rawName.isEmpty, rawName != "/" else {
            return "Online book"
        }
        let decoded = rawName.removingPercentEncoding ?? rawName
        let title = titleFromFile(decoded)
        return title.isEmpty ? "Online book" : title
    }

    public static func sanitizeFileName(_ value: String) -> String {
        let forbidden = CharacterSet(charactersIn: "<>:\"/\\|?*")
            .union(.controlCharacters)
        let replaced = value.unicodeScalars.map { forbidden.contains($0) ? " " : String($0) }.joined()
        let collapsed = replaced
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(collapsed.prefix(96))
    }
}
