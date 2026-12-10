import CoreGraphics
import Foundation
import ImageIO

/// Pure aspect-preserving thumbnail sizing and eviction math.
/// Mirrors `src/reader/comicThumbnail.ts:L5-L19`, `src/reader/useComicThumbnails.ts:L5-L83`,
/// and `src/reader/ComicScrubber.tsx` / `src/reader/comicScrubberKeyboard.ts`.
public enum ComicThumbnailSizing {
    public static let maxWidth: Int = 160
    public static let maxHeight: Int = 220
    public static let cacheCapacity: Int = 48

    /// Aspect-preserving downscale target for a thumbnail.
    /// Never upscales: a page smaller than the box keeps its natural size.
    public static func thumbDimensions(
        naturalWidth: Int,
        naturalHeight: Int,
        maxWidth: Int = ComicThumbnailSizing.maxWidth,
        maxHeight: Int = ComicThumbnailSizing.maxHeight
    ) -> (width: Int, height: Int) {
        guard naturalWidth > 0, naturalHeight > 0 else {
            return (maxWidth, maxHeight)
        }
        let scale = min(
            1.0,
            Double(maxWidth) / Double(naturalWidth),
            Double(maxHeight) / Double(naturalHeight)
        )
        return (
            width: max(1, Int((Double(naturalWidth) * scale).rounded())),
            height: max(1, Int((Double(naturalHeight) * scale).rounded()))
        )
    }

    /// Selects the cached page index farthest from `requestedPage` for eviction when the
    /// cache exceeds `cacheCapacity`. Mirrors `src/reader/useComicThumbnails.ts:L68-L83`.
    public static func farthestPageIndex(in cachedKeys: [Int], from requestedPage: Int) -> Int? {
        var farKey: Int?
        var farDist = -1
        for key in cachedKeys where key != requestedPage {
            let distance = abs(key - requestedPage)
            if distance > farDist || (distance == farDist && (farKey == nil || key < farKey!)) {
                farDist = distance
                farKey = key
            }
        }
        return farKey
    }
}

/// Pure scrubber ratio and RTL keyboard navigation helpers.
/// Mirrors `src/reader/ComicScrubber.tsx:L31-L84` and `src/reader/comicScrubberKeyboard.ts:L1-L30`.
public enum ComicScrubberMath {
    public enum NavigationKey: Equatable, Sendable {
        case arrowLeft
        case arrowRight
        case arrowUp
        case arrowDown
        case home
        case end
    }

    public static func pageIndex(forNormalizedX ratio: Double, pageCount: Int, rtl: Bool) -> Int {
        guard pageCount > 1 else { return 0 }
        let clamped = max(0.0, min(1.0, ratio))
        let seekRatio = rtl ? (1.0 - clamped) : clamped
        let page = Int((seekRatio * Double(pageCount - 1)).rounded())
        return max(0, min(pageCount - 1, page))
    }

    public static func fillRatio(forPage currentPage: Int, pageCount: Int, rtl: Bool) -> Double {
        guard pageCount > 1 else { return 0 }
        let clamped = max(0, min(pageCount - 1, currentPage))
        let ratio = Double(clamped) / Double(pageCount - 1)
        return rtl ? (1.0 - ratio) : ratio
    }

    public static func resolveKeyPage(
        key: NavigationKey,
        currentPage: Int,
        pageCount: Int,
        rtl: Bool
    ) -> Int? {
        guard pageCount > 1 else { return nil }
        let maxPage = pageCount - 1
        let clamp: (Int) -> Int = { max(0, min(maxPage, $0)) }
        switch key {
        case .arrowRight:
            return clamp(rtl ? currentPage - 1 : currentPage + 1)
        case .arrowLeft:
            return clamp(rtl ? currentPage + 1 : currentPage - 1)
        case .arrowDown:
            return clamp(currentPage + 1)
        case .arrowUp:
            return clamp(currentPage - 1)
        case .home:
            return 0
        case .end:
            return maxPage
        }
    }
}

/// Independent 48-entry `160x220` thumbnail cache actor for the comic scrubber.
///
/// Reads raw archive bytes via `ArchivePageEngine.readRawPageData(at:)` without touching
/// the main full-resolution page cache, so evicting full pages never invalidates cached
/// thumbnails. Evicts the entry farthest from the most recently requested page once the
/// cache exceeds 48 entries.
public actor ThumbnailCacheActor {
    private let engine: ArchivePageEngine
    public let maxWidth: Int
    public let maxHeight: Int
    public let capacity: Int

    private var cache: [Int: CGImage] = [:]
    private var inFlight: [Int: Task<CGImage?, Never>] = [:]
    private var isDisposed: Bool = false

    public init(
        engine: ArchivePageEngine,
        maxWidth: Int = ComicThumbnailSizing.maxWidth,
        maxHeight: Int = ComicThumbnailSizing.maxHeight,
        capacity: Int = ComicThumbnailSizing.cacheCapacity
    ) {
        self.engine = engine
        self.maxWidth = max(1, maxWidth)
        self.maxHeight = max(1, maxHeight)
        self.capacity = max(1, capacity)
    }

    public var cachedCount: Int {
        cache.count
    }

    public var cachedPageIndices: Set<Int> {
        Set(cache.keys)
    }

    public func cachedThumbnail(for index: Int) -> CGImage? {
        cache[index]
    }

    /// Decodes (or returns cached) aspect-preserving thumbnail fitting within `160x220`
    /// without upscaling. Deduplicates concurrent requests for the same page index.
    public func thumbnail(for index: Int) async -> CGImage? {
        guard !isDisposed else { return nil }
        if let existing = cache[index] {
            return existing
        }
        if let pending = inFlight[index] {
            return await pending.value
        }

        let engineRef = self.engine
        let boxW = self.maxWidth
        let boxH = self.maxHeight

        let task = Task.detached(priority: .utility) { () -> CGImage? in
            guard !Task.isCancelled else { return nil }
            guard let rawData = try? await engineRef.readRawPageData(at: index), !rawData.isEmpty else {
                return nil
            }
            guard !Task.isCancelled else { return nil }
            return Self.decodeThumbnail(from: rawData, maxWidth: boxW, maxHeight: boxH)
        }

        inFlight[index] = task
        let decoded = await task.value
        inFlight.removeValue(forKey: index)

        guard !isDisposed, let image = decoded else {
            return nil
        }

        cache[index] = image
        evictIfNeeded(anchorPage: index)
        return image
    }

    /// Drops all cached thumbnails and cancels pending thumbnail decodes.
    public func dispose() {
        isDisposed = true
        for task in inFlight.values {
            task.cancel()
        }
        inFlight.removeAll(keepingCapacity: false)
        cache.removeAll(keepingCapacity: false)
    }

    private func evictIfNeeded(anchorPage: Int) {
        while cache.count > capacity {
            guard let farKey = ComicThumbnailSizing.farthestPageIndex(
                in: Array(cache.keys),
                from: anchorPage
            ) else {
                break
            }
            cache.removeValue(forKey: farKey)
        }
    }

    static func decodeThumbnail(from data: Data, maxWidth: Int, maxHeight: Int) -> CGImage? {
        let sourceOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOpts as CFDictionary) else {
            return nil
        }

        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let natW = (properties?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let natH = (properties?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        let target = ComicThumbnailSizing.thumbDimensions(
            naturalWidth: natW,
            naturalHeight: natH,
            maxWidth: maxWidth,
            maxHeight: maxHeight
        )
        let maxPixel = max(target.width, target.height)

        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOpts as CFDictionary) else {
            return nil
        }

        // If ImageIO returned a thumbnail exceeding either box dimension (for non-square aspect
        // ratios when maxPixel = max(width, height)), constrain cleanly to target dimensions.
        if thumb.width <= maxWidth && thumb.height <= maxHeight {
            return thumb
        }

        let constrained = ComicThumbnailSizing.thumbDimensions(
            naturalWidth: thumb.width,
            naturalHeight: thumb.height,
            maxWidth: maxWidth,
            maxHeight: maxHeight
        )
        let colorSpace = thumb.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: constrained.width,
            height: constrained.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return thumb
        }
        ctx.interpolationQuality = .high
        ctx.draw(thumb, in: CGRect(x: 0, y: 0, width: constrained.width, height: constrained.height))
        return ctx.makeImage() ?? thumb
    }
}
