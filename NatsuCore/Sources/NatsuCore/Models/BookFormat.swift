import Foundation

public enum BookFormat: String, Codable, CaseIterable, Hashable, Sendable {
    case epub
    case txt
    case mobi
    case azw3
    case pdf
    case cbz
    case zip
    case cbr
    case rar

    public static func from(fileURL: URL) -> BookFormat? {
        let ext = fileURL.pathExtension.lowercased()
        return BookFormat(rawValue: ext)
    }

    public static func from(path: String) -> BookFormat? {
        let ext = (path as NSString).pathExtension.lowercased()
        return BookFormat(rawValue: ext)
    }

    public static func title(from fileURL: URL) -> String {
        let stem = fileURL.deletingPathExtension().lastPathComponent
        return stem.replacingOccurrences(of: "[_-]+", with: " ", options: .regularExpression)
    }
}
