import CLibUnrar
import CoreGraphics
import Foundation
import ImageIO
import ZIPFoundation

#if canImport(UnrarKit)
import UnrarKit
#endif

public enum ArchivePageEngineError: Error, LocalizedError, Equatable, Sendable {
    case unsupportedFormat(BookFormat)
    case invalidArchive(String)
    case pageIndexOutOfRange(Int)
    case extractionFailed(Int, String)
    case imageDecodeFailed(Int)
    case disposed

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let format):
            return "Unsupported comic archive format: \(format.rawValue)."
        case .invalidArchive(let detail):
            return "Unable to open comic archive: \(detail)"
        case .pageIndexOutOfRange(let index):
            return "Comic page index \(index) is out of range."
        case .extractionFailed(let index, let reason):
            return "Failed to extract comic page \(index): \(reason)"
        case .imageDecodeFailed(let index):
            return "Failed to decode image for comic page \(index)."
        case .disposed:
            return "ArchivePageEngine has been disposed."
        }
    }
}

/// Decoded full-resolution comic page image and natural dimensions.
public struct DecodedComicPage: @unchecked Sendable {
    public let index: Int
    public let image: CGImage
    public let naturalWidth: Int
    public let naturalHeight: Int

    public var aspectRatio: Double {
        guard naturalHeight > 0 else { return 0.7 }
        return Double(naturalWidth) / Double(naturalHeight)
    }

    public var isWidePage: Bool {
        ComicLayoutEngine.isWidePage(naturalWidth: naturalWidth, naturalHeight: naturalHeight)
    }

    public init(index: Int, image: CGImage) {
        self.index = index
        self.image = image
        self.naturalWidth = image.width
        self.naturalHeight = image.height
    }
}

// MARK: - Archive Backends

private protocol ComicArchiveStorage: AnyObject {
    var entries: [ComicPageEntry] { get }
    func readRawBytes(at pageIndex: Int) throws -> Data
    func close()
}

/// Random-access CBZ / ZIP storage backed by `ZIPFoundation`.
private final class ZipComicArchiveStorage: ComicArchiveStorage {
    private var archive: Archive?
    private let sortedZipEntries: [Entry]
    let entries: [ComicPageEntry]

    init(fileURL: URL) throws {
        guard let archive = Archive(url: fileURL, accessMode: .read) else {
            throw ArchivePageEngineError.invalidArchive("Cannot open ZIP/CBZ file at \(fileURL.lastPathComponent).")
        }
        self.archive = archive
        let imageEntries = archive
            .filter { $0.type == .file && ComicLayoutEngine.isSupportedImageFilename($0.path) }
            .sorted { ComicLayoutEngine.naturalCompare($0.path, $1.path) == .orderedAscending }
        self.sortedZipEntries = imageEntries
        self.entries = imageEntries.enumerated().map { idx, entry in
            ComicPageEntry(index: idx, name: entry.path)
        }
    }

    init(data: Data) throws {
        guard let archive = Archive(data: data, accessMode: .read) else {
            throw ArchivePageEngineError.invalidArchive("Cannot open in-memory ZIP/CBZ archive.")
        }
        self.archive = archive
        let imageEntries = archive
            .filter { $0.type == .file && ComicLayoutEngine.isSupportedImageFilename($0.path) }
            .sorted { ComicLayoutEngine.naturalCompare($0.path, $1.path) == .orderedAscending }
        self.sortedZipEntries = imageEntries
        self.entries = imageEntries.enumerated().map { idx, entry in
            ComicPageEntry(index: idx, name: entry.path)
        }
    }

    func readRawBytes(at pageIndex: Int) throws -> Data {
        guard let archive else {
            throw ArchivePageEngineError.disposed
        }
        guard pageIndex >= 0, pageIndex < sortedZipEntries.count else {
            throw ArchivePageEngineError.pageIndexOutOfRange(pageIndex)
        }
        let entry = sortedZipEntries[pageIndex]
        var output = Data()
        output.reserveCapacity(Int(entry.uncompressedSize))
        do {
            _ = try archive.extract(entry) { chunk in
                output.append(chunk)
            }
        } catch {
            throw ArchivePageEngineError.extractionFailed(pageIndex, error.localizedDescription)
        }
        return output
    }

    func close() {
        archive = nil
    }
}

/// File-backed CBR / RAR storage using `CLibUnrar` C-interop (with optional `UnrarKit` fallback).
private final class RarComicArchiveStorage: ComicArchiveStorage {
    private var handle: OpaquePointer?
    private let entryIndexMap: [Int]
    let entries: [ComicPageEntry]

    #if canImport(UnrarKit)
    private var unrarKitArchive: URKArchive?
    #endif

    init(fileURL: URL) throws {
        var rawArchive: OpaquePointer?
        let status = fileURL.path.withCString { cPath in
            natsu_unrar_open(cPath, &rawArchive)
        }
        guard status == NATSU_UNRAR_SUCCESS, let archive = rawArchive else {
            throw ArchivePageEngineError.invalidArchive("CLibUnrar failed to open RAR/CBR (status \(status.rawValue)).")
        }
        self.handle = archive

        let total = natsu_unrar_entry_count(archive)
        var rawItems: [(rawIndex: Int, name: String)] = []
        rawItems.reserveCapacity(total)

        for i in 0..<total {
            if natsu_unrar_entry_is_dir(archive, i) {
                continue
            }
            guard let cName = natsu_unrar_entry_name(archive, i) else { continue }
            let name = String(cString: cName)
            guard ComicLayoutEngine.isSupportedImageFilename(name) else { continue }
            rawItems.append((rawIndex: i, name: name))
        }

        rawItems.sort { ComicLayoutEngine.naturalCompare($0.name, $1.name) == .orderedAscending }
        self.entryIndexMap = rawItems.map(\.rawIndex)
        self.entries = rawItems.enumerated().map { idx, item in
            ComicPageEntry(index: idx, name: item.name)
        }

        #if canImport(UnrarKit)
        self.unrarKitArchive = try? URKArchive(url: fileURL)
        #endif
    }

    deinit {
        close()
    }

    func readRawBytes(at pageIndex: Int) throws -> Data {
        guard let archive = handle else {
            throw ArchivePageEngineError.disposed
        }
        guard pageIndex >= 0, pageIndex < entryIndexMap.count else {
            throw ArchivePageEngineError.pageIndexOutOfRange(pageIndex)
        }

        let rawIndex = entryIndexMap[pageIndex]
        var buffer = NatsuUnrarBuffer(data: nil, size: 0)
        let status = natsu_unrar_extract_entry(archive, rawIndex, &buffer)
        if status == NATSU_UNRAR_SUCCESS {
            defer { natsu_unrar_free_buffer(&buffer) }
            guard let ptr = buffer.data, buffer.size > 0 else {
                return Data()
            }
            return Data(bytes: ptr, count: buffer.size)
        }

        #if canImport(UnrarKit)
        if let urk = unrarKitArchive {
            do {
                return try urk.extractDataFromFile(entries[pageIndex].name)
            } catch {
                throw ArchivePageEngineError.extractionFailed(pageIndex, error.localizedDescription)
            }
        }
        #endif

        throw ArchivePageEngineError.extractionFailed(
            pageIndex,
            "CLibUnrar extraction failed with status \(status.rawValue)."
        )
    }

    func close() {
        if let archive = handle {
            natsu_unrar_close(archive)
            handle = nil
        }
        #if canImport(UnrarKit)
        unrarKitArchive = nil
        #endif
    }
}

// MARK: - ArchivePageEngine Actor

/// Actor-backed manga archive extraction and ImageIO `CGImageSource` decode cache.
///
/// - Uses `ZIPFoundation` for `.cbz` / `.zip` and file-backed `CLibUnrar` for `.cbr` / `.rar`.
/// - Runs all archive reads and `CGImageSource` decoding off `@MainActor`.
/// - Deduplicates concurrent decode requests per page index.
/// - Enforces `planComicWindow` (`retainPages` 18–48) eviction and `maxExtractPerTick` (6–16) throttling.
public actor ArchivePageEngine {
    public let format: BookFormat
    public let pageEntries: [ComicPageEntry]

    public var pageCount: Int { pageEntries.count }

    private var storage: ComicArchiveStorage?
    private var decodedPages: [Int: DecodedComicPage] = [:]
    private var inFlightTasks: [Int: Task<DecodedComicPage, Error>] = [:]
    private var failedInWindow: Set<Int> = []
    private var isDisposed = false

    public init(fileURL: URL, format: BookFormat? = nil) throws {
        let resolved = format ?? BookFormat.from(fileURL: fileURL)
        guard let resolved else {
            throw ArchivePageEngineError.invalidArchive("Unknown comic file extension: \(fileURL.pathExtension).")
        }
        self.format = resolved

        let backend: ComicArchiveStorage
        switch resolved {
        case .cbz, .zip:
            backend = try ZipComicArchiveStorage(fileURL: fileURL)
        case .cbr, .rar:
            backend = try RarComicArchiveStorage(fileURL: fileURL)
        default:
            throw ArchivePageEngineError.unsupportedFormat(resolved)
        }

        self.storage = backend
        self.pageEntries = backend.entries
    }

    /// Convenience initializer for in-memory ZIP/CBZ data (useful for unit and integration tests).
    public init(zipData: Data, format: BookFormat = .cbz) throws {
        guard format == .cbz || format == .zip else {
            throw ArchivePageEngineError.unsupportedFormat(format)
        }
        self.format = format
        let backend = try ZipComicArchiveStorage(data: zipData)
        self.storage = backend
        self.pageEntries = backend.entries
    }

    deinit {
        storage?.close()
    }

    // MARK: - Cache Inspection

    public var cachedPageCount: Int {
        decodedPages.count
    }

    public var cachedPageIndices: Set<Int> {
        Set(decodedPages.keys)
    }

    public var inFlightCount: Int {
        inFlightTasks.count
    }

    public func cachedPage(at index: Int) -> DecodedComicPage? {
        decodedPages[index]
    }

    // MARK: - Page Extraction & Deduplicated ImageIO Decode

    /// Extracts and decodes the page at `index` off `@MainActor`.
    /// Concurrent callers requesting the same `index` share a single in-flight decode task.
    public func extractPage(at index: Int) async throws -> DecodedComicPage {
        guard !isDisposed, let storage else {
            throw ArchivePageEngineError.disposed
        }
        guard index >= 0, index < pageEntries.count else {
            throw ArchivePageEngineError.pageIndexOutOfRange(index)
        }
        if let cached = decodedPages[index] {
            return cached
        }
        if let existingTask = inFlightTasks[index] {
            return try await existingTask.value
        }

        // Read raw archive bytes serialized on the actor, then decode via ImageIO off-actor.
        let rawData = try storage.readRawBytes(at: index)
        let decodeTask = Task.detached(priority: .userInitiated) { () throws -> DecodedComicPage in
            try Task.checkCancellation()
            guard let cgImage = Self.decodeImage(from: rawData) else {
                throw ArchivePageEngineError.imageDecodeFailed(index)
            }
            return DecodedComicPage(index: index, image: cgImage)
        }

        inFlightTasks[index] = decodeTask
        do {
            let decoded = try await decodeTask.value
            inFlightTasks.removeValue(forKey: index)
            guard !isDisposed else {
                throw ArchivePageEngineError.disposed
            }
            decodedPages[index] = decoded
            failedInWindow.remove(index)
            return decoded
        } catch {
            inFlightTasks.removeValue(forKey: index)
            if !(error is CancellationError) {
                failedInWindow.insert(index)
            }
            throw error
        }
    }

    /// Reads raw page bytes directly from the archive WITHOUT mutating the full-page decode cache.
    /// Mirrors `ComicSource.getPageBlob` in `src/readers/comic.ts:L15-L20` for independent thumbnail generation.
    public func readPageData(at index: Int) throws -> Data {
        guard !isDisposed, let storage else {
            throw ArchivePageEngineError.disposed
        }
        guard index >= 0, index < pageEntries.count else {
            throw ArchivePageEngineError.pageIndexOutOfRange(index)
        }
        return try storage.readRawBytes(at: index)
    }

    // MARK: - Window Planning, Throttling & RetainPages Eviction

    /// Resets per-window transient failure tracking when the active window moves.
    public func clearWindowFailures() {
        failedInWindow.removeAll()
    }

    /// Applies `planComicWindow` eviction and computes the next `maxExtractPerTick`-throttled extraction batch.
    public func planWindow(
        spreads: [[Int]],
        currentSpread: Int,
        prioritizedSpread: Int? = nil,
        visibleStart: Int,
        visibleEnd: Int,
        profile: AdaptivePreloadProfile
    ) -> (plan: ComicWindowPlan, batch: ComicExtractionBatch) {
        let plan = ComicLoadWindowPlanner.planComicWindow(
            ComicWindowParams(
                spreads: spreads,
                currentSpread: currentSpread,
                prioritizedSpread: prioritizedSpread ?? currentSpread,
                visibleStart: visibleStart,
                visibleEnd: visibleEnd,
                preloadWindow: profile.preloadWindow,
                retainPages: profile.retainPages,
                extracted: Set(decodedPages.keys)
            )
        )

        for index in plan.release {
            releasePage(at: index)
        }

        let requested = Set(decodedPages.keys).union(inFlightTasks.keys)
        let batch = ComicLoadWindowPlanner.selectComicExtractionBatch(
            ComicExtractionBatchParams(
                extract: plan.extract,
                requested: requested,
                inFlightCount: inFlightTasks.count,
                maxExtractPerTick: profile.maxExtractPerTick,
                skipped: failedInWindow
            )
        )

        return (plan, batch)
    }

    /// Releases a single page from the decode cache and cancels any in-flight decode for it.
    public func releasePage(at index: Int) {
        inFlightTasks.removeValue(forKey: index)?.cancel()
        decodedPages.removeValue(forKey: index)
    }

    /// Releases multiple pages from the decode cache.
    public func releasePages(_ indices: [Int]) {
        for index in indices {
            releasePage(at: index)
        }
    }

    /// Cancels all in-flight tasks, clears all cached `CGImage`s, and closes the archive handle.
    public func dispose() {
        isDisposed = true
        for task in inFlightTasks.values {
            task.cancel()
        }
        inFlightTasks.removeAll()
        decodedPages.removeAll()
        failedInWindow.removeAll()
        storage?.close()
        storage = nil
    }

    // MARK: - ImageIO Decode Helper

    private nonisolated static func decodeImage(from data: Data) -> CGImage? {
        guard !data.isEmpty else { return nil }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceShouldAllowFloat: false
        ]
        return CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary)
    }
}
