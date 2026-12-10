import CLibUnrar
import Foundation
import ZIPFoundation

public enum ArchivePageEngineError: Error, LocalizedError, Equatable, Sendable {
    case unsupportedFormat(String)
    case invalidArchive(String)
    case pageOutOfRange(Int)
    case extractionFailed(String)
    case archiveClosed

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let ext):
            return "Unsupported comic archive format: \(ext)"
        case .invalidArchive(let detail):
            return "Unable to open comic archive: \(detail)"
        case .pageOutOfRange(let index):
            return "Comic page index out of range: \(index)"
        case .extractionFailed(let detail):
            return "Failed to extract comic page: \(detail)"
        case .archiveClosed:
            return "Comic archive has been closed."
        }
    }
}

public struct ArchivePageEntry: Identifiable, Equatable, Sendable {
    public let id: Int
    public let index: Int
    public let name: String
    public let mimeType: String
    public let uncompressedSize: UInt64

    public init(index: Int, name: String, mimeType: String, uncompressedSize: UInt64 = 0) {
        self.id = index
        self.index = index
        self.name = name
        self.mimeType = mimeType
        self.uncompressedSize = uncompressedSize
    }
}

/// Streaming archive page decoder actor supporting CBZ/ZIP via `ZIPFoundation`
/// and file-backed C-interop `CLibUnrar` for CBR/RAR archives.
/// Matches entry filtering and natural sorting in `src/readers/comic.ts:L27-L31`.
public actor ArchivePageEngine {
    public static let supportedImageExtensions: Set<String> = [
        "avif", "bmp", "gif", "jpeg", "jpg", "png", "webp"
    ]

    private enum Backend {
        case zip(archive: Archive, entries: [Entry])
        case rar(handle: OpaquePointer, entryIndices: [Int])
        case closed
    }

    private var backend: Backend
    private let entries: [ArchivePageEntry]
    private var cachedPages: [Int: Data] = [:]
    private var inFlightExtractions: [Int: Task<Data, Error>] = [:]
    private var disposed: Bool = false

    // MARK: - Initialization

    public init(fileURL: URL, format: BookFormat? = nil) throws {
        let resolvedFormat = format ?? BookFormat.from(fileURL: fileURL)
        guard let resolvedFormat else {
            throw ArchivePageEngineError.unsupportedFormat(fileURL.pathExtension)
        }

        switch resolvedFormat {
        case .cbz, .zip:
            guard let archive = Archive(url: fileURL, accessMode: .read) else {
                throw ArchivePageEngineError.invalidArchive(fileURL.lastPathComponent)
            }
            let imageEntries = archive
                .filter { entry in
                    entry.type == .file && Self.isSupportedImagePath(entry.path)
                }
                .sorted { lhs, rhs in
                    Self.naturalCompare(lhs.path, rhs.path) == .orderedAscending
                }
            self.backend = .zip(archive: archive, entries: imageEntries)
            self.entries = imageEntries.enumerated().map { idx, entry in
                ArchivePageEntry(
                    index: idx,
                    name: entry.path,
                    mimeType: Self.mimeType(for: entry.path),
                    uncompressedSize: entry.uncompressedSize
                )
            }

        case .cbr, .rar:
            var rawHandle: OpaquePointer?
            let status = fileURL.path.withCString { cPath in
                natsu_unrar_open_file(cPath, &rawHandle)
            }
            guard status == NATSU_UNRAR_SUCCESS, let handle = rawHandle else {
                throw ArchivePageEngineError.invalidArchive("RAR open failed (status \(status.rawValue))")
            }

            let totalCount = natsu_unrar_entry_count(handle)
            var matched: [(rawIndex: Int, name: String, size: UInt64)] = []
            matched.reserveCapacity(totalCount)

            for rawIndex in 0..<totalCount {
                var info = NatsuUnrarEntryInfo()
                if natsu_unrar_entry_info(handle, rawIndex, &info) == NATSU_UNRAR_SUCCESS,
                   !info.is_directory,
                   let cName = info.name {
                    let name = String(cString: cName)
                    if Self.isSupportedImagePath(name) {
                        matched.append((rawIndex: rawIndex, name: name, size: info.unpacked_size))
                    }
                }
            }

            matched.sort { lhs, rhs in
                Self.naturalCompare(lhs.name, rhs.name) == .orderedAscending
            }

            self.backend = .rar(handle: handle, entryIndices: matched.map(\.rawIndex))
            self.entries = matched.enumerated().map { idx, item in
                ArchivePageEntry(
                    index: idx,
                    name: item.name,
                    mimeType: Self.mimeType(for: item.name),
                    uncompressedSize: item.size
                )
            }

        default:
            throw ArchivePageEngineError.unsupportedFormat(resolvedFormat.rawValue)
        }
    }

    /// Opens an in-memory ZIP/CBZ archive (primarily for unit testing).
    public init(zipData: Data) throws {
        guard let archive = Archive(data: zipData, accessMode: .read) else {
            throw ArchivePageEngineError.invalidArchive("Invalid in-memory ZIP data")
        }
        let imageEntries = archive
            .filter { entry in
                entry.type == .file && Self.isSupportedImagePath(entry.path)
            }
            .sorted { lhs, rhs in
                Self.naturalCompare(lhs.path, rhs.path) == .orderedAscending
            }
        self.backend = .zip(archive: archive, entries: imageEntries)
        self.entries = imageEntries.enumerated().map { idx, entry in
            ArchivePageEntry(
                index: idx,
                name: entry.path,
                mimeType: Self.mimeType(for: entry.path),
                uncompressedSize: entry.uncompressedSize
            )
        }
    }

    deinit {
        if case .rar(let handle, _) = backend {
            natsu_unrar_close(handle)
        }
    }

    // MARK: - Static Entry Filtering & Natural Sorting

    /// Matches `/\.(?:avif|bmp|gif|jpe?g|png|webp)$/i` from `src/readers/comic.ts:L27`.
    public static func isSupportedImagePath(_ path: String) -> Bool {
        let lower = path.lowercased()
        guard let dotIndex = lower.lastIndex(of: ".") else {
            return false
        }
        let ext = String(lower[lower.index(after: dotIndex)...])
        return supportedImageExtensions.contains(ext)
    }

    /// Natural numeric, case-insensitive string comparison matching
    /// `a.localeCompare(b, undefined, { numeric: true, sensitivity: "base" })`
    /// from `src/readers/comic.ts:L29-L31`.
    public static func naturalCompare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        lhs.compare(rhs, options: [.numeric, .caseInsensitive, .diacriticInsensitive])
    }

    public static func mimeType(for name: String) -> String {
        let lower = name.lowercased()
        if lower.hasSuffix(".png") { return "image/png" }
        if lower.hasSuffix(".webp") { return "image/webp" }
        if lower.hasSuffix(".gif") { return "image/gif" }
        if lower.hasSuffix(".avif") { return "image/avif" }
        if lower.hasSuffix(".bmp") { return "image/bmp" }
        return "image/jpeg"
    }

    // MARK: - Public Metadata

    public var pageCount: Int {
        entries.count
    }

    public var pageEntries: [ArchivePageEntry] {
        entries
    }

    public var isDisposed: Bool {
        disposed
    }

    public var cachedPageCount: Int {
        cachedPages.count
    }

    // MARK: - Page Extraction & Lifecycle

    /// Extracts and caches raw image bytes for `index`, deduplicating concurrent requests.
    public func extractPageData(at index: Int) async throws -> Data {
        guard !disposed else {
            throw ArchivePageEngineError.archiveClosed
        }
        guard index >= 0, index < entries.count else {
            throw ArchivePageEngineError.pageOutOfRange(index)
        }
        if let existing = cachedPages[index] {
            return existing
        }
        if let existingTask = inFlightExtractions[index] {
            return try await existingTask.value
        }

        let task = Task<Data, Error> {
            try self.readRawEntryBytes(at: index)
        }
        inFlightExtractions[index] = task

        do {
            let data = try await task.value
            inFlightExtractions.removeValue(forKey: index)
            if !disposed {
                cachedPages[index] = data
            }
            return data
        } catch {
            inFlightExtractions.removeValue(forKey: index)
            throw error
        }
    }

    /// Reads raw bytes for thumbnail generation WITHOUT mutating the main page cache,
    /// mirroring `ComicSource.getPageBlob` in `src/readers/comic.ts:L16-L20`.
    public func getPageDataForThumbnail(at index: Int) async throws -> Data {
        guard !disposed else {
            throw ArchivePageEngineError.archiveClosed
        }
        guard index >= 0, index < entries.count else {
            throw ArchivePageEngineError.pageOutOfRange(index)
        }
        if let existing = cachedPages[index] {
            return existing
        }
        return try readRawEntryBytes(at: index)
    }

    /// Releases cached bytes for a single page so it can be re-extracted later.
    public func releasePage(at index: Int) {
        cachedPages.removeValue(forKey: index)
        inFlightExtractions[index]?.cancel()
        inFlightExtractions.removeValue(forKey: index)
    }

    /// Releases all cached bytes and closes underlying archive file handles immediately.
    public func dispose() {
        guard !disposed else { return }
        disposed = true
        for (_, task) in inFlightExtractions {
            task.cancel()
        }
        inFlightExtractions.removeAll()
        cachedPages.removeAll()
        if case .rar(let handle, _) = backend {
            natsu_unrar_close(handle)
        }
        backend = .closed
    }

    // MARK: - Private Backend Extraction

    private func readRawEntryBytes(at index: Int) throws -> Data {
        switch backend {
        case .closed:
            throw ArchivePageEngineError.archiveClosed

        case .zip(let archive, let zipEntries):
            guard index >= 0, index < zipEntries.count else {
                throw ArchivePageEngineError.pageOutOfRange(index)
            }
            let entry = zipEntries[index]
            var result = Data()
            result.reserveCapacity(Int(min(entry.uncompressedSize, UInt64(Int.max))))
            _ = try archive.extract(entry) { chunk in
                result.append(chunk)
            }
            return result

        case .rar(let handle, let entryIndices):
            guard index >= 0, index < entryIndices.count else {
                throw ArchivePageEngineError.pageOutOfRange(index)
            }
            let rawIndex = entryIndices[index]
            var rawPtr: UnsafeMutablePointer<UInt8>?
            var rawLen: Int = 0
            let status = natsu_unrar_extract_entry(handle, rawIndex, &rawPtr, &rawLen)
            guard status == NATSU_UNRAR_SUCCESS else {
                throw ArchivePageEngineError.extractionFailed("RAR extract failed (status \(status.rawValue))")
            }
            defer {
                if let ptr = rawPtr {
                    natsu_unrar_free_buffer(ptr)
                }
            }
            guard let ptr = rawPtr, rawLen > 0 else {
                return Data()
            }
            return Data(bytes: ptr, count: rawLen)
        }
    }
}
