import CLibUnrar
import Foundation
import ZIPFoundation

public enum ComicArchiveError: Error, LocalizedError, Equatable {
    case unsupportedFormat(BookFormat)
    case invalidArchive(String)
    case entryOutOfRange(Int)
    case extractionFailed(String)
    case unsupportedCompression(String)
    case imageDecodeFailed(Int)
    case disposed

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let format):
            return "Unsupported comic archive format: \(format.rawValue)"
        case .invalidArchive(let detail):
            return "Unable to open comic archive: \(detail)"
        case .entryOutOfRange(let index):
            return "Comic page index out of range: \(index)"
        case .extractionFailed(let detail):
            return "Failed to extract comic page: \(detail)"
        case .unsupportedCompression(let name):
            return "Unsupported RAR compression for entry '\(name)' (libunrar.dylib unavailable)."
        case .imageDecodeFailed(let index):
            return "Unable to decode image for page \(index + 1)."
        case .disposed:
            return "Archive engine has already been disposed."
        }
    }
}

/// Metadata for a single image entry inside a comic archive.
public struct ComicArchiveEntry: Equatable, Sendable {
    public let index: Int
    public let name: String
    public let mimeType: String

    public init(index: Int, name: String, mimeType: String) {
        self.index = index
        self.name = name
        self.mimeType = mimeType
    }
}

/// Pure image-extension filter and natural-numeric filename comparator.
/// Mirrors `imagePattern`, `naturalCompare`, and `mimeFromName` in `src/readers/comic.ts:L27-L41`.
public enum ComicArchiveEntryFilter {
    public static let supportedImageExtensions: Set<String> = [
        "avif", "bmp", "gif", "jpg", "jpeg", "png", "webp"
    ]

    public static func isSupportedImageFilename(_ filename: String) -> Bool {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasSuffix("/") else { return false }
        let ext = URL(fileURLWithPath: trimmed).pathExtension.lowercased()
        return supportedImageExtensions.contains(ext)
    }

    /// Natural numeric sort matching `a.localeCompare(b, undefined, { numeric: true, sensitivity: "base" })`.
    public static func naturalCompare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        lhs.localizedStandardCompare(rhs)
    }

    public static func sortFilenamesNaturally(_ filenames: [String]) -> [String] {
        filenames.sorted { naturalCompare($0, $1) == .orderedAscending }
    }

    public static func filterAndSortImageFilenames(_ filenames: [String]) -> [String] {
        sortFilenamesNaturally(filenames.filter(isSupportedImageFilename))
    }

    public static func mimeType(for filename: String) -> String {
        switch URL(fileURLWithPath: filename).pathExtension.lowercased() {
        case "png": return "image/png"
        case "webp": return "image/webp"
        case "gif": return "image/gif"
        case "avif": return "image/avif"
        case "bmp": return "image/bmp"
        default: return "image/jpeg"
        }
    }
}

/// Internal random-access / file-descriptor-backed archive abstraction used by `ArchivePageEngine`.
protocol ComicArchiveBackend: Sendable {
    var entries: [ComicArchiveEntry] { get }
    var isOpen: Bool { get }
    func readRawData(at index: Int) throws -> Data
    func close()
}

// MARK: - Random-Access ZIP / CBZ Backend (ZIPFoundation)

final class ZipComicArchiveBackend: ComicArchiveBackend, @unchecked Sendable {
    let entries: [ComicArchiveEntry]
    private let lock = NSLock()
    private var archive: Archive?
    private let zipEntries: [Entry]

    var isOpen: Bool {
        lock.lock()
        defer { lock.unlock() }
        return archive != nil
    }

    init(fileURL: URL) throws {
        guard let archive = Archive(url: fileURL, accessMode: .read) else {
            throw ComicArchiveError.invalidArchive(fileURL.lastPathComponent)
        }

        let filtered = archive
            .filter { entry in
                entry.type == .file && ComicArchiveEntryFilter.isSupportedImageFilename(entry.path)
            }
            .sorted {
                ComicArchiveEntryFilter.naturalCompare($0.path, $1.path) == .orderedAscending
            }

        self.archive = archive
        self.zipEntries = filtered
        self.entries = filtered.enumerated().map { index, entry in
            ComicArchiveEntry(
                index: index,
                name: entry.path,
                mimeType: ComicArchiveEntryFilter.mimeType(for: entry.path)
            )
        }
    }

    deinit {
        close()
    }

    func readRawData(at index: Int) throws -> Data {
        lock.lock()
        defer { lock.unlock() }

        guard let archive else {
            throw ComicArchiveError.disposed
        }
        guard index >= 0, index < zipEntries.count else {
            throw ComicArchiveError.entryOutOfRange(index)
        }

        let entry = zipEntries[index]
        var output = Data()
        output.reserveCapacity(Int(min(entry.uncompressedSize, UInt64(16 * 1024 * 1024))))
        _ = try archive.extract(entry) { chunk in
            output.append(chunk)
        }
        return output
    }

    func close() {
        lock.lock()
        defer { lock.unlock() }
        archive = nil
    }
}

// MARK: - File-Descriptor-Backed RAR / CBR Backend (CLibUnrar)

final class RarComicArchiveBackend: ComicArchiveBackend, @unchecked Sendable {
    let entries: [ComicArchiveEntry]
    private let lock = NSLock()
    private var handle: OpaquePointer?
    private let rawEntryIndices: [Int]

    var isOpen: Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let handle else { return false }
        return natsu_unrar_file_descriptor(handle) >= 0
    }

    /// Exposed for integration tests verifying zero leaked file descriptors after `dispose()`.
    var fileDescriptor: Int32 {
        lock.lock()
        defer { lock.unlock() }
        guard let handle else { return -1 }
        return natsu_unrar_file_descriptor(handle)
    }

    init(fileURL: URL) throws {
        var opened: OpaquePointer?
        let status = fileURL.path.withCString { cPath in
            natsu_unrar_open(cPath, &opened)
        }
        guard status == NATSU_UNRAR_OK, let archiveHandle = opened else {
            throw ComicArchiveError.invalidArchive(fileURL.lastPathComponent)
        }

        let total = natsu_unrar_entry_count(archiveHandle)
        var matched: [(rawIndex: Int, name: String)] = []
        matched.reserveCapacity(total)

        for rawIndex in 0..<total {
            var info = NatsuUnrarEntryInfo()
            guard natsu_unrar_entry_info(archiveHandle, rawIndex, &info) == NATSU_UNRAR_OK else {
                continue
            }
            guard !info.is_directory, let cName = info.name else { continue }
            let name = String(cString: cName)
            if ComicArchiveEntryFilter.isSupportedImageFilename(name) {
                matched.append((rawIndex: rawIndex, name: name))
            }
        }

        matched.sort {
            ComicArchiveEntryFilter.naturalCompare($0.name, $1.name) == .orderedAscending
        }

        self.handle = archiveHandle
        self.rawEntryIndices = matched.map(\.rawIndex)
        self.entries = matched.enumerated().map { index, item in
            ComicArchiveEntry(
                index: index,
                name: item.name,
                mimeType: ComicArchiveEntryFilter.mimeType(for: item.name)
            )
        }
    }

    deinit {
        close()
    }

    func readRawData(at index: Int) throws -> Data {
        lock.lock()
        defer { lock.unlock() }

        guard let handle else {
            throw ComicArchiveError.disposed
        }
        guard index >= 0, index < rawEntryIndices.count else {
            throw ComicArchiveError.entryOutOfRange(index)
        }

        var buffer: UnsafeMutablePointer<UInt8>?
        var length: Int = 0
        let status = natsu_unrar_extract_entry(handle, rawEntryIndices[index], &buffer, &length)

        switch status {
        case NATSU_UNRAR_OK:
            defer { natsu_unrar_free_buffer(buffer) }
            guard let buffer, length > 0 else {
                return Data()
            }
            return Data(bytes: buffer, count: length)
        case NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION:
            throw ComicArchiveError.unsupportedCompression(entries[index].name)
        case NATSU_UNRAR_ERROR_CLOSED:
            throw ComicArchiveError.disposed
        default:
            throw ComicArchiveError.extractionFailed(entries[index].name)
        }
    }

    func close() {
        lock.lock()
        defer { lock.unlock() }
        if let handle {
            natsu_unrar_close(handle)
            self.handle = nil
        }
    }
}
