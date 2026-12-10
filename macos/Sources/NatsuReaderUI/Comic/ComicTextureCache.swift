import CoreGraphics
import Foundation
import ImageIO
import Metal
import NatsuCore

/// A single uploaded GPU texture tile belonging to a comic page.
public struct UploadedTextureTile: @unchecked Sendable {
    public let spec: TextureTileSpec
    public let texture: MTLTexture
    public let byteSize: Int

    public init(spec: TextureTileSpec, texture: MTLTexture, byteSize: Int) {
        self.spec = spec
        self.texture = texture
        self.byteSize = byteSize
    }
}

/// Complete GPU-resident representation of a decoded comic page (1 tile normally,
/// multiple tiles for ultra-tall webtoon strips exceeding GPU max texture dimension).
public struct UploadedComicPage: @unchecked Sendable {
    public let pageIndex: Int
    public let naturalSize: CGSize
    public let tiles: [UploadedTextureTile]
    public let totalBytes: Int

    public init(pageIndex: Int, naturalSize: CGSize, tiles: [UploadedTextureTile]) {
        self.pageIndex = pageIndex
        self.naturalSize = naturalSize
        self.tiles = tiles
        self.totalBytes = tiles.reduce(0) { $0 + $1.byteSize }
    }
}

/// Off-`@MainActor` ImageIO `CGImageSource` decoder and dedicated-queue Metal texture tile
/// uploader & cache with bounded `retainPages` eviction, memory-pressure purging,
/// and deterministic `MTLTexture` deallocation tracking.
public final class ComicTextureCache: @unchecked Sendable {
    public let device: MTLDevice
    private let uploadQueue: MTLCommandQueue
    private let maxTextureDimension: Int
    private let preferredTileDimension: Int
    private let targetColorSpace: CGColorSpace

    private let stateLock = NSLock()
    private var pages: [Int: UploadedComicPage] = [:]
    private var naturalSizes: [Int: CGSize] = [:]
    private var inFlightTasks: [Int: Task<UploadedComicPage?, Never>] = [:]
    private var isDisposed: Bool = false

    public init?(
        device: MTLDevice,
        useDisplayP3: Bool = true,
        preferredTileDimension: Int = TextureTilePlanner.defaultTileDimension
    ) {
        guard let queue = device.makeCommandQueue() else {
            return nil
        }
        queue.label = "Natsu.ComicTextureUploadQueue"
        self.device = device
        self.uploadQueue = queue
        self.maxTextureDimension = device.supportsFamily(.apple7) ? 16384 : 8192
        self.preferredTileDimension = min(self.maxTextureDimension, max(512, preferredTileDimension))
        if useDisplayP3, let p3 = CGColorSpace(name: CGColorSpace.displayP3) {
            self.targetColorSpace = p3
        } else {
            self.targetColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        }
    }

    // MARK: - Telemetry (used by memory pressure & leak tests)

    public var cachedPageIndices: Set<Int> {
        stateLock.lock()
        defer { stateLock.unlock() }
        return Set(pages.keys)
    }

    public var activeTextureCount: Int {
        stateLock.lock()
        defer { stateLock.unlock() }
        return pages.values.reduce(0) { $0 + $1.tiles.count }
    }

    public var estimatedGPUBytes: Int {
        stateLock.lock()
        defer { stateLock.unlock() }
        return pages.values.reduce(0) { $0 + $1.totalBytes }
    }

    public func uploadedPage(for index: Int) -> UploadedComicPage? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return pages[index]
    }

    public func allNaturalSizes() -> [Int: CGSize] {
        stateLock.lock()
        defer { stateLock.unlock() }
        return naturalSizes
    }

    // MARK: - Asynchronous Off-MainActor Decode & GPU Tile Upload

    /// Decodes `pageIndex` from `engine` via ImageIO `CGImageSource` off `@MainActor`,
    /// tiles oversized bitmaps, and blits them into private GPU `MTLTexture` tiles.
    @discardableResult
    public func scheduleUpload(
        pageIndex: Int,
        engine: ArchivePageEngine,
        onComplete: @escaping @Sendable (UploadedComicPage?) -> Void
    ) -> Bool {
        stateLock.lock()
        if isDisposed || pages[pageIndex] != nil || inFlightTasks[pageIndex] != nil {
            stateLock.unlock()
            return false
        }

        let task = Task.detached(priority: .userInitiated) { [weak self] () -> UploadedComicPage? in
            guard let self else { return nil }
            guard let rawData = try? await engine.extractPageData(at: pageIndex) else {
                self.finishTask(pageIndex: pageIndex, result: nil)
                onComplete(nil)
                return nil
            }
            if Task.isCancelled {
                self.finishTask(pageIndex: pageIndex, result: nil)
                return nil
            }

            let uploaded = self.decodeAndUpload(data: rawData, pageIndex: pageIndex)
            self.finishTask(pageIndex: pageIndex, result: uploaded)
            onComplete(uploaded)
            return uploaded
        }

        inFlightTasks[pageIndex] = task
        stateLock.unlock()
        return true
    }

    /// Synchronous decode + blit upload helper (also callable directly in tests).
    public func decodeAndUpload(data: Data, pageIndex: Int) -> UploadedComicPage? {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }

        let decodeOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldCacheImmediately: false
        ]
        guard let cgImage = CGImageSourceCreateImageAtIndex(source, 0, decodeOptions as CFDictionary) else {
            return nil
        }

        let pixelW = cgImage.width
        let pixelH = cgImage.height
        guard pixelW > 0, pixelH > 0 else { return nil }

        let tileSpecs = TextureTilePlanner.planTiles(
            pixelWidth: pixelW,
            pixelHeight: pixelH,
            maxTextureDimension: maxTextureDimension,
            preferredTileDimension: preferredTileDimension
        )
        guard !tileSpecs.isEmpty else { return nil }

        guard let commandBuffer = uploadQueue.makeCommandBuffer(),
              let blitEncoder = commandBuffer.makeBlitCommandEncoder() else {
            return nil
        }
        commandBuffer.label = "Natsu.ComicTileUpload.Page\(pageIndex)"

        var uploadedTiles: [UploadedTextureTile] = []
        uploadedTiles.reserveCapacity(tileSpecs.count)
        var stagingBuffers: [MTLBuffer] = []
        stagingBuffers.reserveCapacity(tileSpecs.count)

        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue

        for spec in tileSpecs {
            let tileW = max(1, Int(spec.pixelRect.width))
            let tileH = max(1, Int(spec.pixelRect.height))
            let bytesPerRow = Self.alignedBytesPerRow(width: tileW)
            let bufferLength = bytesPerRow * tileH

            guard let staging = device.makeBuffer(length: bufferLength, options: .storageModeShared) else {
                continue
            }
            stagingBuffers.append(staging)

            guard let context = CGContext(
                data: staging.contents(),
                width: tileW,
                height: tileH,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: targetColorSpace,
                bitmapInfo: bitmapInfo
            ) else {
                continue
            }

            context.interpolationQuality = .high
            // Crop/draw the tile region into the staging buffer.
            let tileCGImage: CGImage
            if tileSpecs.count == 1 {
                tileCGImage = cgImage
            } else if let cropped = cgImage.cropping(to: spec.pixelRect) {
                tileCGImage = cropped
            } else {
                continue
            }
            context.draw(tileCGImage, in: CGRect(x: 0, y: 0, width: tileW, height: tileH))

            let texDesc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm,
                width: tileW,
                height: tileH,
                mipmapped: false
            )
            texDesc.usage = [.shaderRead]
            texDesc.storageMode = .private

            guard let texture = device.makeTexture(descriptor: texDesc) else {
                continue
            }
            texture.label = "Natsu.Page\(pageIndex).Tile\(spec.column)x\(spec.row)"

            blitEncoder.copy(
                from: staging,
                sourceOffset: 0,
                sourceBytesPerRow: bytesPerRow,
                sourceBytesPerImage: bufferLength,
                sourceSize: MTLSize(width: tileW, height: tileH, depth: 1),
                to: texture,
                destinationSlice: 0,
                destinationLevel: 0,
                destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
            )

            uploadedTiles.append(
                UploadedTextureTile(spec: spec, texture: texture, byteSize: bufferLength)
            )
        }

        blitEncoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        // Staging buffers drop immediately after blit completion so CPU staging RAM stays bounded.
        stagingBuffers.removeAll()

        guard !uploadedTiles.isEmpty else {
            return nil
        }

        return UploadedComicPage(
            pageIndex: pageIndex,
            naturalSize: CGSize(width: pixelW, height: pixelH),
            tiles: uploadedTiles
        )
    }

    // MARK: - Eviction, Memory Pressure & Disposal

    /// Evicts GPU textures for pages outside the active `retainPages` budget.
    public func evict(pages pageIndices: [Int]) {
        guard !pageIndices.isEmpty else { return }
        stateLock.lock()
        for idx in pageIndices {
            pages.removeValue(forKey: idx)
            inFlightTasks[idx]?.cancel()
            inFlightTasks.removeValue(forKey: idx)
        }
        stateLock.unlock()
    }

    /// Responds to macOS memory pressure by purging all off-screen textures outside `visiblePages`.
    public func purgeOutside(visiblePages: Set<Int>) {
        stateLock.lock()
        let keysToDrop = pages.keys.filter { !visiblePages.contains($0) }
        for key in keysToDrop {
            pages.removeValue(forKey: key)
        }
        for (key, task) in inFlightTasks where !visiblePages.contains(key) {
            task.cancel()
            inFlightTasks.removeValue(forKey: key)
        }
        stateLock.unlock()
    }

    /// Releases every `MTLTexture` and cancels all in-flight uploads when closing a volume.
    public func disposeAll() {
        stateLock.lock()
        isDisposed = true
        for (_, task) in inFlightTasks {
            task.cancel()
        }
        inFlightTasks.removeAll()
        pages.removeAll()
        naturalSizes.removeAll()
        stateLock.unlock()
    }

    // MARK: - Private Helpers

    private func finishTask(pageIndex: Int, result: UploadedComicPage?) {
        stateLock.lock()
        inFlightTasks.removeValue(forKey: pageIndex)
        if !isDisposed, let result {
            pages[pageIndex] = result
            naturalSizes[pageIndex] = result.naturalSize
        }
        stateLock.unlock()
    }

    private static func alignedBytesPerRow(width: Int) -> Int {
        let raw = width * 4
        let alignment = 256
        return ((raw + alignment - 1) / alignment) * alignment
    }
}
