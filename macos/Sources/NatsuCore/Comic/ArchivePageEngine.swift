import CoreGraphics
import Dispatch
import Foundation
import ImageIO

/// Decoded full-resolution comic page produced off `@MainActor` by `ArchivePageEngine`.
public struct DecodedComicPage: @unchecked Sendable {
    public let pageIndex: Int
    public let image: CGImage
    public let naturalWidth: Int
    public let naturalHeight: Int

    public var isWideSpread: Bool {
        ComicSpreadLayout.isWidePage(naturalWidth: naturalWidth, naturalHeight: naturalHeight)
    }

    public init(pageIndex: Int, image: CGImage) {
        self.pageIndex = pageIndex
        self.image = image
        self.naturalWidth = image.width
        self.naturalHeight = image.height
    }
}

/// Swift actor that indexes CBZ/ZIP (via random-access `ZIPFoundation`) and CBR/RAR
/// (via file-descriptor-backed `CLibUnrar`), decodes pages off `@MainActor` with ImageIO
/// `CGImageSource`, deduplicates in-flight decode tasks, cancels stale tasks, bounds memory
/// by `retainPages`, and responds to macOS memory pressure notifications.
public actor ArchivePageEngine {
    public let fileURL: URL
    public let format: BookFormat
    public let entries: [ComicArchiveEntry]

    private let backend: ComicArchiveBackend
    private var decodedCache: [Int: DecodedComicPage] = [:]
    private var inFlightTasks: [Int: Task<DecodedComicPage, Error>] = [:]
    private var isDisposed: Bool = false
    private var memoryPressureSource: DispatchSourceMemoryPressure?
    private var visiblePageIndices: Set<Int> = []

    public init(fileURL: URL, format: BookFormat? = nil) throws {
        let resolvedFormat = format ?? BookFormat.from(fileURL: fileURL) ?? .cbz
        self.fileURL = fileURL
        self.format = resolvedFormat

        let backend: ComicArchiveBackend
        switch resolvedFormat {
        case .cbz, .zip:
            backend = try ZipComicArchiveBackend(fileURL: fileURL)
        case .cbr, .rar:
            backend = try RarComicArchiveBackend(fileURL: fileURL)
        default:
            throw ComicArchiveError.unsupportedFormat(resolvedFormat)
        }

        self.backend = backend
        self.entries = backend.entries
    }

    deinit {
        memoryPressureSource?.cancel()
    }

    public var pageCount: Int {
        entries.count
    }

    /// Number of currently retained full-resolution `CGImage` pages in memory.
    public var cachedPageCount: Int {
        decodedCache.count
    }

    /// Set of page indices currently retained in the decoded cache.
    public var cachedPageIndices: Set<Int> {
        Set(decodedCache.keys)
    }

    /// Number of currently running deduplicated decode tasks.
    public var inFlightCount: Int {
        inFlightTasks.count
    }

    /// Whether the underlying archive file handle is still open.
    public var isArchiveOpen: Bool {
        !isDisposed && backend.isOpen
    }

    /// Returns the open POSIX file descriptor for RAR/CBR backends (-1 when closed or ZIP).
    public var rarFileDescriptor: Int32 {
        (backend as? RarComicArchiveBackend)?.fileDescriptor ?? -1
    }

    /// Starts listening to macOS virtual-memory pressure notifications and trims non-visible
    /// cached pages automatically under `.warning` or `.critical` pressure.
    public func installMemoryPressureMonitor() {
        guard memoryPressureSource == nil, !isDisposed else { return }
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            guard let self else { return }
            Task {
                await self.handleMemoryPressure()
            }
        }
        source.resume()
        self.memoryPressureSource = source
    }

    /// Updates the set of currently visible page indices so memory pressure eviction
    /// preserves visible pages first.
    public func setVisiblePages(_ pages: Set<Int>) {
        visiblePageIndices = pages
    }

    /// Returns a cached decoded page synchronously within the actor if already decoded.
    public func cachedPage(at index: Int) -> DecodedComicPage? {
        decodedCache[index]
    }

    /// Extracts and decodes a page off `@MainActor` via `CGImageSourceCreateImageAtIndex`.
    /// Concurrent requests for the same `index` share a single in-flight `Task`.
    public func decodePage(at index: Int, maxPixelSize: Int? = nil) async throws -> DecodedComicPage {
        guard !isDisposed else {
            throw ComicArchiveError.disposed
        }
        guard index >= 0, index < entries.count else {
            throw ComicArchiveError.entryOutOfRange(index)
        }
        if let cached = decodedCache[index] {
            return cached
        }
        if let existing = inFlightTasks[index] {
            return try await existing.value
        }

        let backendRef = self.backend
        let task = Task.detached(priority: .userInitiated) { () throws -> DecodedComicPage in
            try Task.checkCancellation()
            let rawData = try backendRef.readRawData(at: index)
            try Task.checkCancellation()
            let image = try Self.decodeCGImage(from: rawData, pageIndex: index, maxPixelSize: maxPixelSize)
            try Task.checkCancellation()
            return DecodedComicPage(pageIndex: index, image: image)
        }

        inFlightTasks[index] = task
        do {
            let decoded = try await task.value
            inFlightTasks.removeValue(forKey: index)
            guard !isDisposed else {
                throw ComicArchiveError.disposed
            }
            decodedCache[index] = decoded
            return decoded
        } catch {
            inFlightTasks.removeValue(forKey: index)
            throw error
        }
    }

    /// Reads raw compressed/encoded image bytes for `index` WITHOUT mutating `decodedCache`
    /// or `inFlightTasks`. Used by `ThumbnailCacheActor` so thumbnail decoding stays completely
    /// independent of full-page retention and eviction.
    public func readRawPageData(at index: Int) async throws -> Data {
        guard !isDisposed else {
            throw ComicArchiveError.disposed
        }
        guard index >= 0, index < entries.count else {
            throw ComicArchiveError.entryOutOfRange(index)
        }
        let backendRef = self.backend
        return try await Task.detached(priority: .utility) {
            try Task.checkCancellation()
            return try backendRef.readRawData(at: index)
        }.value
    }

    /// Cancels any in-flight decode task for `index` without touching already-cached pages.
    public func cancelDecode(for index: Int) {
        if let task = inFlightTasks.removeValue(forKey: index) {
            task.cancel()
        }
    }

    /// Releases a single decoded page and cancels any in-flight task for it.
    public func releasePage(_ index: Int) {
        decodedCache.removeValue(forKey: index)
        if let task = inFlightTasks.removeValue(forKey: index) {
            task.cancel()
        }
    }

    /// Releases a batch of pages that have drifted outside `retainPages`.
    public func releasePages(_ indices: [Int]) {
        for index in indices {
            releasePage(index)
        }
    }

    /// Cancels any in-flight decode tasks whose page index is not in `activePages`.
    public func cancelStaleTasks(keeping activePages: Set<Int>) {
        for (pageIndex, task) in inFlightTasks where !activePages.contains(pageIndex) {
            task.cancel()
            inFlightTasks.removeValue(forKey: pageIndex)
        }
    }

    /// Trims non-visible decoded pages first (used on macOS memory pressure events).
    /// Returns the number of evicted bitmaps.
    @discardableResult
    public func trimMemory(keepingVisiblePages visible: Set<Int>? = nil) -> Int {
        let protected = visible ?? visiblePageIndices
        var evicted = 0
        for key in Array(decodedCache.keys) where !protected.contains(key) {
            decodedCache.removeValue(forKey: key)
            evicted += 1
        }
        cancelStaleTasks(keeping: protected)
        return evicted
    }

    /// Releases all retained bitmaps, cancels all in-flight tasks, stops memory pressure
    /// monitoring, and closes the underlying ZIP/RAR file handles.
    public func dispose() {
        isDisposed = true
        memoryPressureSource?.cancel()
        memoryPressureSource = nil

        for task in inFlightTasks.values {
            task.cancel()
        }
        inFlightTasks.removeAll(keepingCapacity: false)
        decodedCache.removeAll(keepingCapacity: false)
        visiblePageIndices.removeAll(keepingCapacity: false)
        backend.close()
    }

    private func handleMemoryPressure() {
        _ = trimMemory(keepingVisiblePages: visiblePageIndices)
    }

    // MARK: - ImageIO Decoding (off MainActor)

    static func decodeCGImage(from data: Data, pageIndex: Int, maxPixelSize: Int?) throws -> CGImage {
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            throw ComicArchiveError.imageDecodeFailed(pageIndex)
        }

        if let maxPixelSize, maxPixelSize > 0 {
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
            ]
            if let thumbnail = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, thumbOptions as CFDictionary) {
                return thumbnail
            }
        }

        let decodeOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: true,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cgImage = CGImageSourceCreateImageAtIndex(imageSource, 0, decodeOptions as CFDictionary) else {
            throw ComicArchiveError.imageDecodeFailed(pageIndex)
        }
        return cgImage
    }
}
