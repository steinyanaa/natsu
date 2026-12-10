import Foundation

/// Resolves Natsu storage directories and native `file://` URLs without Electron dependencies.
public struct NatsuPaths: Equatable, Hashable, Sendable {
    public let baseDirectory: URL

    public init(baseDirectory: URL) {
        self.baseDirectory = baseDirectory.standardizedFileURL
    }

    /// Default macOS Application Support directory (`~/Library/Application Support/Natsu`).
    public static func defaultApplicationSupport(appName: String = "Natsu") throws -> NatsuPaths {
        let fm = FileManager.default
        if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            return NatsuPaths(baseDirectory: appSupport.appendingPathComponent(appName, isDirectory: true))
        }
        let fallback = fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent(appName, isDirectory: true)
        return NatsuPaths(baseDirectory: fallback)
    }

    public var storeFileURL: URL {
        baseDirectory.appendingPathComponent("natsu.json", isDirectory: false)
    }

    public var sessionsFileURL: URL {
        baseDirectory.appendingPathComponent("natsu-sessions.json", isDirectory: false)
    }

    public var libraryDirectoryURL: URL {
        baseDirectory.appendingPathComponent("library", isDirectory: true)
    }

    public var coversDirectoryURL: URL {
        baseDirectory.appendingPathComponent("covers", isDirectory: true)
    }

    public func ensureBaseDirectory() throws -> URL {
        try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        return baseDirectory
    }

    public func ensureLibraryDirectory() throws -> URL {
        try FileManager.default.createDirectory(at: libraryDirectoryURL, withIntermediateDirectories: true)
        return libraryDirectoryURL
    }

    public func ensureCoversDirectory() throws -> URL {
        try FileManager.default.createDirectory(at: coversDirectoryURL, withIntermediateDirectories: true)
        return coversDirectoryURL
    }

    /// Stored book file URL matching `library/<id>.<format>`.
    public func libraryFileURL(id: String, format: BookFormat) -> URL {
        libraryDirectoryURL.appendingPathComponent("\(id).\(format.rawValue)", isDirectory: false)
    }

    /// Sanitizes a book ID for cover filenames matching `electron/paths.ts:L28-L31`
    /// (`bookId.replace(/[^a-zA-Z0-9_-]/g, "_")`).
    public static func safeCoverId(_ bookId: String) -> String {
        var result = String()
        result.reserveCapacity(bookId.count)
        for scalar in bookId.unicodeScalars {
            let v = scalar.value
            let isASCIIAlphaNum =
                (v >= 0x30 && v <= 0x39) || // 0-9
                (v >= 0x41 && v <= 0x5A) || // A-Z
                (v >= 0x61 && v <= 0x7A)    // a-z
            if isASCIIAlphaNum || v == 0x5F || v == 0x2D { // _ or -
                result.unicodeScalars.append(scalar)
            } else {
                result.append("_")
            }
        }
        return result
    }

    /// Native `file://` URL for a book's cover image (`covers/<safe>.jpg`).
    public func coverFileURL(for bookId: String) -> URL {
        let safe = Self.safeCoverId(bookId)
        return coversDirectoryURL.appendingPathComponent("\(safe).jpg", isDirectory: false)
    }

    /// Resolves a native `file://` URL for a book record.
    /// Prefers `library/<id>.<format>` inside `baseDirectory` so migrated Electron folders
    /// (including Windows paths in `filePath`) resolve directly to the local file.
    public func resolveBookFileURL(for book: BookRecord) -> URL {
        let expectedLibraryURL = libraryFileURL(id: book.id, format: book.format)
        let fm = FileManager.default
        if fm.fileExists(atPath: expectedLibraryURL.path) {
            return expectedLibraryURL
        }
        if let rawPath = book.filePath, !rawPath.isEmpty {
            let candidate = URL(fileURLWithPath: rawPath).standardizedFileURL
            if fm.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return expectedLibraryURL
    }
}
