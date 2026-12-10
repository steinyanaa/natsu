import CoreGraphics
import Foundation
import ImageIO

/// Downscaled scrubber thumbnail payload (independent of the main page texture cache).
public struct ComicThumbnail: Equatable, Sendable {
    public let pageIndex: Int
    public let width: Int
    public let height: Int
    /// Encoded JPEG/PNG preview bytes ready for `NSImage(data:)` or `CGImage`.
    public let data: Data

    public init(pageIndex: Int, width: Int, height: Int, data: Data) {
        self.pageIndex = pageIndex
        self.width = width
        self.height = height
        self.data = data
    }
}

/// Independent Swift actor managing a 48-entry cache of 160x220 scrubber previews.
/// Mirrors `src/reader/useComicThumbnails.ts:L5-L96` and `src/reader/comicThumbnail.ts:L5-L19`:
/// - Decodes raw archive bytes independently of the main page extract/release lifecycle.
/// - Never upscales pages smaller than 160x220.
/// - Evicts the cached entry farthest from the most recently requested page index.
public actor ThumbnailCacheActor {
    public static let maxWidth: Int = 160
    public static let maxHeight: Int = 220
    public static let cacheCapacity: Int = 48

    private var cache: [Int: ComicThumbnail] = [:]
    private var inFlight: [Int: Task<ComicThumbnail?, Never>] = [:]
    private let capacity: Int
    private let maxThumbWidth: Int
    private let maxThumbHeight: Int

    public init(
        capacity: Int = ThumbnailCacheActor.cacheCapacity,
        maxWidth: Int = ThumbnailCacheActor.maxWidth,
        maxHeight: Int = ThumbnailCacheActor.maxHeight
    ) {
        self.capacity = max(1, capacity)
        self.maxThumbWidth = max(1, maxWidth)
        self.maxThumbHeight = max(1, maxHeight)
    }

    /// Aspect-preserving downscale target. Never upscales.
    /// Exact parity with `thumbDimensions` in `src/reader/comicThumbnail.ts:L5-L19`.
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
            min(Double(maxWidth) / Double(naturalWidth), Double(maxHeight) / Double(naturalHeight))
        )
        return (
            width: max(1, Int((Double(naturalWidth) * scale).rounded())),
            height: max(1, Int((Double(naturalHeight) * scale).rounded()))
        )
    }

    /// Keyboard navigation parity with `resolveComicScrubberKeyPage` in
    /// `src/reader/comicScrubberKeyboard.ts:L1-L30`.
    public static func resolveScrubberKeyPage(
        key: String,
        currentPage: Int,
        pageCount: Int,
        rtl: Bool
    ) -> Int? {
        guard pageCount > 1 else { return nil }
        let maxPage = pageCount - 1
        func clamp(_ page: Int) -> Int { max(0, min(maxPage, page)) }

        switch key {
        case "ArrowRight":
            return clamp(rtl ? currentPage - 1 : currentPage + 1)
        case "ArrowLeft":
            return clamp(rtl ? currentPage + 1 : currentPage - 1)
        case "ArrowDown":
            return clamp(currentPage + 1)
        case "ArrowUp":
            return clamp(currentPage - 1)
        case "Home":
            return 0
        case "End":
            return maxPage
        default:
            return nil
        }
    }

    public var count: Int {
        cache.count
    }

    public var cachedPageIndices: Set<Int> {
        Set(cache.keys)
    }

    public func cachedThumbnail(for pageIndex: Int) -> ComicThumbnail? {
        cache[pageIndex]
    }

    /// Inserts a pre-built thumbnail and enforces the 48-entry farthest-page eviction policy.
    public func store(_ thumbnail: ComicThumbnail) {
        cache[thumbnail.pageIndex] = thumbnail
        evictFarthestIfNeeded(from: thumbnail.pageIndex)
    }

    /// Requests a 160x220 thumbnail for `pageIndex`, decoding via `CGImageSource` off `@MainActor`.
    public func thumbnail(
        for pageIndex: Int,
        from engine: ArchivePageEngine
    ) async -> ComicThumbnail? {
        if let existing = cache[pageIndex] {
            return existing
        }
        if let task = inFlight[pageIndex] {
            return await task.value
        }

        let maxW = maxThumbWidth
        let maxH = maxThumbHeight
        let task = Task<ComicThumbnail?, Never> {
            guard let rawData = try? await engine.getPageDataForThumbnail(at: pageIndex) else {
                return nil
            }
            return Self.decodeThumbnail(
                data: rawData,
                pageIndex: pageIndex,
                maxWidth: maxW,
                maxHeight: maxH
            )
        }
        inFlight[pageIndex] = task

        let result = await task.value
        inFlight.removeValue(forKey: pageIndex)
        if let result {
            cache[pageIndex] = result
            evictFarthestIfNeeded(from: pageIndex)
        }
        return result
    }

    /// Clears all cached thumbnails and cancels any in-flight thumbnail decodes.
    public func clear() {
        for (_, task) in inFlight {
            task.cancel()
        }
        inFlight.removeAll()
        cache.removeAll()
    }

    // MARK: - Private Eviction & ImageIO Decode

    private func evictFarthestIfNeeded(from anchorPage: Int) {
        while cache.count > capacity {
            var farKey: Int?
            var farDist: Int = -1
            for key in cache.keys where key != anchorPage {
                let d = abs(key - anchorPage)
                if d > farDist || (d == farDist && (farKey == nil || key > farKey!)) {
                    farDist = d
                    farKey = key
                }
            }
            if let evictKey = farKey {
                cache.removeValue(forKey: evictKey)
            } else {
                break
            }
        }
    }

    /// Downscales raw image bytes to fit within `maxWidth x maxHeight` using ImageIO.
    public static func decodeThumbnail(
        data: Data,
        pageIndex: Int,
        maxWidth: Int = ThumbnailCacheActor.maxWidth,
        maxHeight: Int = ThumbnailCacheActor.maxHeight
    ) -> ComicThumbnail? {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }

        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let natW = (properties?[kCGImagePropertyPixelWidth] as? Int) ?? maxWidth
        let natH = (properties?[kCGImagePropertyPixelHeight] as? Int) ?? maxHeight
        let target = thumbDimensions(
            naturalWidth: natW,
            naturalHeight: natH,
            maxWidth: maxWidth,
            maxHeight: maxHeight
        )
        let maxPixelSize = max(target.width, target.height)

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            outData as CFMutableData,
            "public.jpeg" as CFString,
            1,
            nil
        ) else {
            return ComicThumbnail(
                pageIndex: pageIndex,
                width: cgImage.width,
                height: cgImage.height,
                data: data
            )
        }

        let encodeProps: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.72
        ]
        CGImageDestinationAddImage(dest, cgImage, encodeProps as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return nil
        }

        return ComicThumbnail(
            pageIndex: pageIndex,
            width: cgImage.width,
            height: cgImage.height,
            data: outData as Data
        )
    }
}
