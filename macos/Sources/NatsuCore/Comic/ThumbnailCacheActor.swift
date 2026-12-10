import CoreGraphics
import Foundation
import ImageIO

/// Independent, actor-backed 160x220 thumbnail cache capped at 48 entries with farthest-page eviction.
/// Mirrors `src/reader/comicThumbnail.ts:L5-L19` and `src/reader/useComicThumbnails.ts:L5-L96`.
public actor ThumbnailCacheActor {
    public static let maxWidth: Int = 160
    public static let maxHeight: Int = 220
    public static let cacheCapacity: Int = 48

    public typealias PageDataProvider = @Sendable (Int) async throws -> Data?

    private let maxWidth: Int
    private let maxHeight: Int
    private let capacity: Int
    private let pageDataProvider: PageDataProvider

    private var cache: [Int: CGImage] = [:]
    private var inFlight: [Int: Task<CGImage?, Never>] = [:]

    /// Aspect-preserving downscale target for a thumbnail. Never upscales.
    /// Exact port of `thumbDimensions` in `src/reader/comicThumbnail.ts:L5-L19`.
    public static func thumbDimensions(
        naturalWidth: Int,
        naturalHeight: Int,
        maxWidth: Int = ThumbnailCacheActor.maxWidth,
        maxHeight: Int = ThumbnailCacheActor.maxHeight
    ) -> (width: Int, height: Int) {
        guard naturalWidth > 0, naturalHeight > 0 else {
            return (maxWidth, maxHeight)
        }
        let scale = min(
            1.0,
            Double(maxWidth) / Double(naturalWidth),
            Double(maxHeight) / Double(naturalHeight)
        )
        let width = max(1, Int((Double(naturalWidth) * scale).rounded()))
        let height = max(1, Int((Double(naturalHeight) * scale).rounded()))
        return (width, height)
    }

    public init(
        engine: ArchivePageEngine,
        maxWidth: Int = ThumbnailCacheActor.maxWidth,
        maxHeight: Int = ThumbnailCacheActor.maxHeight,
        capacity: Int = ThumbnailCacheActor.cacheCapacity
    ) {
        self.maxWidth = max(1, maxWidth)
        self.maxHeight = max(1, maxHeight)
        self.capacity = max(1, capacity)
        self.pageDataProvider = { index in
            try await engine.readPageData(at: index)
        }
    }

    public init(
        maxWidth: Int = ThumbnailCacheActor.maxWidth,
        maxHeight: Int = ThumbnailCacheActor.maxHeight,
        capacity: Int = ThumbnailCacheActor.cacheCapacity,
        pageDataProvider: @escaping PageDataProvider
    ) {
        self.maxWidth = max(1, maxWidth)
        self.maxHeight = max(1, maxHeight)
        self.capacity = max(1, capacity)
        self.pageDataProvider = pageDataProvider
    }

    public var cachedCount: Int {
        cache.count
    }

    public var cachedIndices: Set<Int> {
        Set(cache.keys)
    }

    public func cachedThumbnail(at index: Int) -> CGImage? {
        cache[index]
    }

    /// Returns a cached 160x220 downscaled thumbnail or decodes it off `@MainActor` via ImageIO.
    /// Evicts the entry farthest from `index` whenever cache size exceeds `capacity` (48).
    public func thumbnail(at index: Int) async -> CGImage? {
        if let existing = cache[index] {
            return existing
        }
        if let task = inFlight[index] {
            return await task.value
        }

        let provider = self.pageDataProvider
        let targetMaxW = self.maxWidth
        let targetMaxH = self.maxHeight

        let task = Task.detached(priority: .utility) { () -> CGImage? in
            guard !Task.isCancelled else { return nil }
            guard let data = try? await provider(index), !data.isEmpty else {
                return nil
            }
            guard !Task.isCancelled else { return nil }
            return Self.decodeThumbnail(from: data, maxWidth: targetMaxW, maxHeight: targetMaxH)
        }

        inFlight[index] = task
        let image = await task.value
        inFlight.removeValue(forKey: index)

        guard let image, !Task.isCancelled else {
            return nil
        }

        store(image: image, forPage: index)
        return image
    }

    /// Inserts an already-decoded thumbnail and enforces farthest-page eviction if over capacity.
    public func insertForTesting(_ image: CGImage, at index: Int) {
        store(image: image, forPage: index)
    }

    public func clear() {
        for task in inFlight.values {
            task.cancel()
        }
        inFlight.removeAll()
        cache.removeAll()
    }

    // MARK: - Farthest-Page Eviction

    private func store(image: CGImage, forPage index: Int) {
        cache[index] = image

        while cache.count > capacity {
            var farKey = -1
            var farDist = -1
            for key in cache.keys {
                let dist = abs(key - index)
                if dist > farDist || (dist == farDist && key > farKey) {
                    farDist = dist
                    farKey = key
                }
            }
            if farKey >= 0, farKey != index {
                cache.removeValue(forKey: farKey)
            } else {
                break
            }
        }
    }

    private nonisolated static func decodeThumbnail(
        from data: Data,
        maxWidth: Int,
        maxHeight: Int
    ) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }

        var naturalW = 0
        var naturalH = 0
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            naturalW = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
            naturalH = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        }

        let target = thumbDimensions(
            naturalWidth: naturalW,
            naturalHeight: naturalH,
            maxWidth: maxWidth,
            maxHeight: maxHeight
        )
        let maxPixel = max(target.width, target.height)

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
