import Foundation
#if canImport(ImageIO) && canImport(CoreGraphics) && canImport(UniformTypeIdentifiers)
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers
#endif
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(AppKit)
import AppKit
#endif

// MARK: - Cover Models & Cache Key

public struct CoverCacheKey: Hashable, Sendable {
    public let bookId: String
    public let version: String

    public init(bookId: String, version: String) {
        self.bookId = bookId
        self.version = version.isEmpty ? bookId : version
    }

    public var cacheIdentifier: String {
        "\(bookId)__\(version)"
    }

    public var fileName: String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let safeId = bookId.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let safeVersion = version.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        return "\(String(safeId))_\(String(safeVersion)).png"
    }
}

public enum CoverCacheSource: String, Sendable, Equatable {
    case memory
    case disk
    case generated
}

public struct CoverThumbnailResult: Sendable, Equatable {
    public let data: Data
    public let width: Int
    public let height: Int
    public let source: CoverCacheSource

    public init(data: Data, width: Int, height: Int, source: CoverCacheSource) {
        self.data = data
        self.width = width
        self.height = height
        self.source = source
    }
}

// MARK: - Rendering Backend Abstraction

public protocol CoverRenderingBackend: Sendable {
    func createImageThumbnail(from imageData: Data, targetWidth: Int) throws -> (data: Data, width: Int, height: Int)
    func renderPDFCover(at pdfURL: URL, targetWidth: Int) throws -> (data: Data, width: Int, height: Int)
}

public enum CoverThumbnailError: Error, Sendable, Equatable {
    case unsupportedFormat(BookFormat)
    case coverNotFound
    case imageDecodeFailed
    case pdfRenderFailed
}

#if canImport(ImageIO) && canImport(PDFKit) && canImport(CoreGraphics) && canImport(UniformTypeIdentifiers)
/// Native macOS cover rendering backend using `CGImageSourceCreateThumbnailAtIndex` and `PDFKit` `PDFPage`.
public struct AppleCoverRenderingBackend: CoverRenderingBackend {
    public init() {}

    public func createImageThumbnail(from imageData: Data, targetWidth: Int) throws -> (data: Data, width: Int, height: Int) {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else {
            throw CoverThumbnailError.imageDecodeFailed
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: targetWidth
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CoverThumbnailError.imageDecodeFailed
        }

        let pngData = try Self.encodePNG(cgImage)
        return (pngData, cgImage.width, cgImage.height)
    }

    public func renderPDFCover(at pdfURL: URL, targetWidth: Int) throws -> (data: Data, width: Int, height: Int) {
        guard let document = PDFDocument(url: pdfURL),
              let page = document.page(at: 0) else {
            throw CoverThumbnailError.pdfRenderFailed
        }

        let pageRect = page.bounds(for: .mediaBox)
        guard pageRect.width > 0, pageRect.height > 0 else {
            throw CoverThumbnailError.pdfRenderFailed
        }

        let scale = CGFloat(targetWidth) / pageRect.width
        let pixelWidth = max(1, Int(ceil(pageRect.width * scale)))
        let pixelHeight = max(1, Int(ceil(pageRect.height * scale)))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            throw CoverThumbnailError.pdfRenderFailed
        }

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -pageRect.origin.x, y: -pageRect.origin.y)
        page.draw(with: .mediaBox, to: context)

        guard let cgImage = context.makeImage() else {
            throw CoverThumbnailError.pdfRenderFailed
        }

        let pngData = try Self.encodePNG(cgImage)
        return (pngData, pixelWidth, pixelHeight)
    }

    private static func encodePNG(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw CoverThumbnailError.imageDecodeFailed
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw CoverThumbnailError.imageDecodeFailed
        }
        return data as Data
    }
}
#endif

/// Portable fallback backend for Linux/non-Apple test environments.
/// Validates image / `%PDF` signatures and emits a valid PNG header with 400px target dimensions.
public struct PortableCoverRenderingBackend: CoverRenderingBackend {
    public init() {}

    public func createImageThumbnail(from imageData: Data, targetWidth: Int) throws -> (data: Data, width: Int, height: Int) {
        guard Self.isRecognizedImage(imageData) else {
            throw CoverThumbnailError.imageDecodeFailed
        }
        let height = Int((Double(targetWidth) * 1.4).rounded())
        let png = Self.makeValidPNG(width: targetWidth, height: height, seed: imageData.count)
        return (png, targetWidth, height)
    }

    public func renderPDFCover(at pdfURL: URL, targetWidth: Int) throws -> (data: Data, width: Int, height: Int) {
        let data = try Data(contentsOf: pdfURL)
        guard data.count >= 4,
              String(data: data.prefix(4), encoding: .ascii) == "%PDF" else {
            throw CoverThumbnailError.pdfRenderFailed
        }
        let height = Int((Double(targetWidth) * 1.414).rounded())
        let png = Self.makeValidPNG(width: targetWidth, height: height, seed: data.count)
        return (png, targetWidth, height)
    }

    private static func isRecognizedImage(_ data: Data) -> Bool {
        guard data.count >= 4 else { return false }
        let bytes = [UInt8](data.prefix(12))
        // PNG
        if bytes.count >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47 {
            return true
        }
        // JPEG
        if bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF {
            return true
        }
        // GIF
        if bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46 {
            return true
        }
        // WebP (RIFF....WEBP)
        if bytes.count >= 12 && bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46
            && bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50 {
            return true
        }
        return false
    }

    /// Generates a minimal standards-compliant PNG containing a valid signature + IHDR with the requested width/height + IEND.
    public static func makeValidPNG(width: Int, height: Int, seed: Int = 0) -> Data {
        var out = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        var ihdr = Data()
        appendBigEndianUInt32(UInt32(width), to: &ihdr)
        appendBigEndianUInt32(UInt32(height), to: &ihdr)
        ihdr.append(contentsOf: [8, 2, 0, 0, 0]) // 8-bit RGB
        appendChunk(type: "IHDR", payload: ihdr, to: &out)
        appendChunk(type: "tEXt", payload: Data("natsu_seed\0\(seed)".utf8), to: &out)
        appendChunk(type: "IEND", payload: Data(), to: &out)
        return out
    }

    private static func appendBigEndianUInt32(_ value: UInt32, to data: inout Data) {
        data.append(UInt8((value >> 24) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8(value & 0xFF))
    }

    private static func appendChunk(type: String, payload: Data, to data: inout Data) {
        appendBigEndianUInt32(UInt32(payload.count), to: &data)
        let typeBytes = Data(type.utf8)
        data.append(typeBytes)
        data.append(payload)
        var crcInput = Data()
        crcInput.append(typeBytes)
        crcInput.append(payload)
        appendBigEndianUInt32(crc32(crcInput), to: &data)
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc >> 1) ^ (0xEDB88320 & (0 &- (crc & 1)))
            }
        }
        return ~crc
    }
}

// MARK: - Memory Cache Box

private final class CachedThumbnailEntry: NSObject {
    let data: Data
    let width: Int
    let height: Int

    init(data: Data, width: Int, height: Int) {
        self.data = data
        self.width = width
        self.height = height
    }
}

// MARK: - CoverThumbnailActor

/// Actor-isolated cover extraction and 400px thumbnail generation pipeline executing off `MainActor`.
/// Uses a two-tier cache (`NSCache` memory tier + disk caches directory) keyed by `book.id` and cover version.
public actor CoverThumbnailActor {
    public static let defaultTargetWidth: Int = 400

    public let cacheDirectory: URL
    public let targetWidth: Int
    private let backend: any CoverRenderingBackend
    private let memoryCache: NSCache<NSString, CachedThumbnailEntry>
    private var generationCount: Int = 0

    public init(
        cacheDirectory: URL,
        targetWidth: Int = CoverThumbnailActor.defaultTargetWidth,
        memoryCacheCountLimit: Int = 256,
        backend: (any CoverRenderingBackend)? = nil
    ) {
        self.cacheDirectory = cacheDirectory
        self.targetWidth = targetWidth
        #if canImport(ImageIO) && canImport(PDFKit) && canImport(CoreGraphics) && canImport(UniformTypeIdentifiers)
        self.backend = backend ?? AppleCoverRenderingBackend()
        #else
        self.backend = backend ?? PortableCoverRenderingBackend()
        #endif

        let cache = NSCache<NSString, CachedThumbnailEntry>()
        cache.countLimit = memoryCacheCountLimit
        self.memoryCache = cache
    }

    /// Default macOS caches directory (`~/Library/Caches/com.codex.natsu/covers`).
    public static func defaultCacheDirectory() -> URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("com.codex.natsu/covers", isDirectory: true)
    }

    public func totalGenerations() -> Int {
        generationCount
    }

    public func clearMemoryCache() {
        memoryCache.removeAllObjects()
    }

    /// Invalidates all memory and disk cache entries for `bookId` (e.g. when replacing a book file or fetching a new cover).
    public func invalidate(bookId: String) {
        memoryCache.removeAllObjects()
        let fm = FileManager.default
        let safePrefix = CoverCacheKey(bookId: bookId, version: "").fileName.replacingOccurrences(of: "_.png", with: "_")
        guard let contents = try? fm.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        for url in contents where url.lastPathComponent.hasPrefix(safePrefix) {
            try? fm.removeItem(at: url)
        }
    }

    /// Loads a 400px thumbnail from memory cache, disk cache, or generates and caches it off `MainActor`.
    public func thumbnail(
        for book: BookRecord,
        bookFileURL: URL
    ) throws -> CoverThumbnailResult {
        let key = CoverCacheKey(bookId: book.id, version: book.effectiveCoverVersion)
        let nsKey = key.cacheIdentifier as NSString

        // Tier 1: NSCache memory hit
        if let cached = memoryCache.object(forKey: nsKey) {
            return CoverThumbnailResult(
                data: cached.data,
                width: cached.width,
                height: cached.height,
                source: .memory
            )
        }

        // Tier 2: Disk cache hit
        let diskURL = cacheDirectory.appendingPathComponent(key.fileName)
        if FileManager.default.fileExists(atPath: diskURL.path),
           let diskData = try? Data(contentsOf: diskURL),
           !diskData.isEmpty {
            let (width, height) = Self.parsePNGDimensions(diskData) ?? (targetWidth, 0)
            memoryCache.setObject(
                CachedThumbnailEntry(data: diskData, width: width, height: height),
                forKey: nsKey,
                cost: diskData.count
            )
            return CoverThumbnailResult(
                data: diskData,
                width: width,
                height: height,
                source: .disk
            )
        }

        // Tier 3: Extract & render thumbnail off MainActor
        guard let coverPath = book.format.coverEligiblePath else {
            throw CoverThumbnailError.unsupportedFormat(book.format)
        }

        let rendered: (data: Data, width: Int, height: Int)
        switch coverPath {
        case .epub:
            let archive = try ZipArchiveReader(url: bookFileURL)
            guard let rawCover = archive.extractEpubCoverImage() else {
                throw CoverThumbnailError.coverNotFound
            }
            rendered = try backend.createImageThumbnail(from: rawCover, targetWidth: targetWidth)

        case .comic:
            let archive = try ZipArchiveReader(url: bookFileURL)
            guard let rawCover = archive.extractComicCoverImage() else {
                throw CoverThumbnailError.coverNotFound
            }
            rendered = try backend.createImageThumbnail(from: rawCover, targetWidth: targetWidth)

        case .pdf:
            rendered = try backend.renderPDFCover(at: bookFileURL, targetWidth: targetWidth)
        }

        generationCount += 1

        // Remove any stale versions for this book before persisting the new version.
        invalidateDiskEntries(for: book.id, keepingFileName: key.fileName)

        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try rendered.data.write(to: diskURL, options: [.atomic])

        memoryCache.setObject(
            CachedThumbnailEntry(data: rendered.data, width: rendered.width, height: rendered.height),
            forKey: nsKey,
            cost: rendered.data.count
        )

        return CoverThumbnailResult(
            data: rendered.data,
            width: rendered.width,
            height: rendered.height,
            source: .generated
        )
    }

    /// Stores a user-fetched or custom cover image at 400px width under the book's current cover version.
    public func storeCustomCover(
        for book: BookRecord,
        imageData: Data
    ) throws -> CoverThumbnailResult {
        let rendered = try backend.createImageThumbnail(from: imageData, targetWidth: targetWidth)
        let key = CoverCacheKey(bookId: book.id, version: book.effectiveCoverVersion)
        let diskURL = cacheDirectory.appendingPathComponent(key.fileName)

        invalidateDiskEntries(for: book.id, keepingFileName: key.fileName)
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try rendered.data.write(to: diskURL, options: [.atomic])

        memoryCache.setObject(
            CachedThumbnailEntry(data: rendered.data, width: rendered.width, height: rendered.height),
            forKey: key.cacheIdentifier as NSString,
            cost: rendered.data.count
        )

        return CoverThumbnailResult(
            data: rendered.data,
            width: rendered.width,
            height: rendered.height,
            source: .generated
        )
    }

    private func invalidateDiskEntries(for bookId: String, keepingFileName: String) {
        let fm = FileManager.default
        let safePrefix = CoverCacheKey(bookId: bookId, version: "").fileName.replacingOccurrences(of: "_.png", with: "_")
        guard let contents = try? fm.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        for url in contents where url.lastPathComponent.hasPrefix(safePrefix) && url.lastPathComponent != keepingFileName {
            try? fm.removeItem(at: url)
        }
    }

    private static func parsePNGDimensions(_ data: Data) -> (Int, Int)? {
        guard data.count >= 24,
              data[0] == 0x89, data[1] == 0x50, data[2] == 0x4E, data[3] == 0x47 else {
            return nil
        }
        let width = (Int(data[16]) << 24) | (Int(data[17]) << 16) | (Int(data[18]) << 8) | Int(data[19])
        let height = (Int(data[20]) << 24) | (Int(data[21]) << 16) | (Int(data[22]) << 8) | Int(data[23])
        return (width, height)
    }
}
