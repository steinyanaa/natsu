import CoreGraphics
import Foundation
import ImageIO
@testable import NatsuCore
import UniformTypeIdentifiers
import XCTest
import ZIPFoundation

final class ComicEngineTests: XCTestCase {
    // MARK: - Natural Filename Sorting & Image Extension Filtering

    func testImageExtensionFilteringAndNaturalSorting() {
        let raw = [
            "vol1/page10.jpg",
            "vol1/page2.JPG",
            "vol1/page1.png",
            "vol1/page3.webp",
            "vol1/page4.jpeg",
            "vol1/page5.gif",
            "vol1/page6.bmp",
            "vol1/page7.avif",
            "vol1/ComicInfo.xml",
            "vol1/notes.txt",
            "vol1/subfolder/"
        ]

        let sorted = ComicArchiveEntryFilter.filterAndSortImageFilenames(raw)
        XCTAssertEqual(
            sorted,
            [
                "vol1/page1.png",
                "vol1/page2.JPG",
                "vol1/page3.webp",
                "vol1/page4.jpeg",
                "vol1/page5.gif",
                "vol1/page6.bmp",
                "vol1/page7.avif",
                "vol1/page10.jpg"
            ]
        )
    }

    // MARK: - Spread Layout Parity (computeSpreads, coverSolo, widePages, RTL)

    func testComputeSpreadsSingleWebtoonAndDoubleCoverSolo() {
        XCTAssertEqual(ComicSpreadLayout.computeSpreads(pageCount: 0, layout: .double, coverSolo: true), [])
        XCTAssertEqual(
            ComicSpreadLayout.computeSpreads(pageCount: 4, layout: .single, coverSolo: true),
            [[0], [1], [2], [3]]
        )
        XCTAssertEqual(
            ComicSpreadLayout.computeSpreads(pageCount: 4, layout: .webtoon, coverSolo: true),
            [[0], [1], [2], [3]]
        )
        XCTAssertEqual(
            ComicSpreadLayout.computeSpreads(pageCount: 6, layout: .double, coverSolo: true),
            [[0], [1, 2], [3, 4], [5]]
        )
        XCTAssertEqual(
            ComicSpreadLayout.computeSpreads(pageCount: 5, layout: .double, coverSolo: false),
            [[0, 1], [2, 3], [4]]
        )
    }

    func testComputeSpreadsWidePageRealignmentAndRtlOrder() {
        XCTAssertFalse(ComicSpreadLayout.isWidePage(naturalWidth: 1200, naturalHeight: 1000))
        XCTAssertTrue(ComicSpreadLayout.isWidePage(naturalWidth: 1201, naturalHeight: 1000))

        let initial = ComicSpreadLayout(pageCount: 7, layout: .double, coverSolo: true)
        XCTAssertEqual(initial.spreads, [[0], [1, 2], [3, 4], [5, 6]])

        // Page 2 is a wide double-page illustration -> page 1 becomes solo, page 2 solo, then 3-4, 5-6 pair
        let realigned = initial.registeringWidePage(2)
        XCTAssertEqual(realigned.spreads, [[0], [1], [2], [3, 4], [5, 6]])
        XCTAssertEqual(realigned.spreadIndex(forPage: 2), 2)
        XCTAssertEqual(realigned.spreadIndex(forPage: 4), 3)

        XCTAssertEqual(ComicSpreadLayout.visualPageOrder(for: [3, 4], direction: .ltr), [3, 4])
        XCTAssertEqual(ComicSpreadLayout.visualPageOrder(for: [3, 4], direction: .rtl), [4, 3])
        XCTAssertEqual(ComicSpreadLayout.visualPageOrder(for: [2], direction: .rtl), [2])
    }

    // MARK: - Virtual Layout Parity (cumulativeOffsets, findSpreadRange, anchorSpread)

    func testVirtualOffsetsRangeAnchorAndMeasurementDelta() {
        let offsets = ComicVirtualLayout.cumulativeOffsets(heights: [100, 200, 150], gap: 28)
        XCTAssertEqual(offsets, [0, 128, 356, 506])

        let range = ComicVirtualLayout.findSpreadRange(offsets: offsets, top: 130, bottom: 350, overscan: 0)
        XCTAssertEqual(range.start, 1)
        XCTAssertEqual(range.end, 1)

        let overscanned = ComicVirtualLayout.findSpreadRange(offsets: offsets, top: 130, bottom: 350, overscan: 1)
        XCTAssertEqual(overscanned.start, 0)
        XCTAssertEqual(overscanned.end, 2)

        XCTAssertEqual(ComicVirtualLayout.anchorSpread(offsets: offsets, scrollTop: 0), 0)
        XCTAssertEqual(ComicVirtualLayout.anchorSpread(offsets: offsets, scrollTop: 127), 0)
        XCTAssertEqual(ComicVirtualLayout.anchorSpread(offsets: offsets, scrollTop: 128), 1)
        XCTAssertEqual(ComicVirtualLayout.anchorSpread(offsets: offsets, scrollTop: 400), 2)

        let emptyRange = ComicVirtualLayout.findSpreadRange(offsets: [0], top: 0, bottom: 500, overscan: 2)
        XCTAssertEqual(emptyRange.start, 0)
        XCTAssertEqual(emptyRange.end, -1)

        var layout = ComicVirtualLayout(spreadCount: 3, layout: .single, fit: .width, viewportHeight: 900)
        XCTAssertTrue(layout.recordMeasuredHeight(1000, forSpread: 0))
        XCTAssertFalse(layout.recordMeasuredHeight(1000.8, forSpread: 0)) // delta <= 1pt ignored
        XCTAssertTrue(layout.recordMeasuredHeight(1002.0, forSpread: 0))  // delta > 1pt recorded
    }

    func testFitModesManualClampingAndSnapEligibility() {
        XCTAssertEqual(ComicVirtualLayout.clampManualScale(0.2), 0.45, accuracy: 0.0001)
        XCTAssertEqual(ComicVirtualLayout.clampManualScale(2.5), 1.80, accuracy: 0.0001)
        XCTAssertEqual(ComicVirtualLayout.clampManualScale(1.25), 1.25, accuracy: 0.0001)

        XCTAssertTrue(ComicVirtualLayout.shouldSnapToPage(mangaSnapToPage: true, layout: .single, fit: .width))
        XCTAssertTrue(ComicVirtualLayout.shouldSnapToPage(mangaSnapToPage: true, layout: .double, fit: .page))
        XCTAssertFalse(ComicVirtualLayout.shouldSnapToPage(mangaSnapToPage: true, layout: .webtoon, fit: .width))
        XCTAssertFalse(ComicVirtualLayout.shouldSnapToPage(mangaSnapToPage: true, layout: .single, fit: .manual))
        XCTAssertFalse(ComicVirtualLayout.shouldSnapToPage(mangaSnapToPage: false, layout: .single, fit: .width))
    }

    // MARK: - Adaptive Preload Profile Parity (1800 pt/s boundary)

    func testAdaptivePreloadProfilesAt1800PtPerSecBoundary() {
        let lowNormal = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPtPerSec: 1799.9, intensity: .low)
        let lowFast = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPtPerSec: 1800.0, intensity: .low)
        XCTAssertEqual(lowNormal.retainPages, 18)
        XCTAssertEqual(lowNormal.maxExtractPerTick, 6)
        XCTAssertEqual(lowFast.retainPages, 22)
        XCTAssertEqual(lowFast.maxExtractPerTick, 8)

        let balNormal = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPtPerSec: 500, intensity: .balanced)
        let balFast = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPtPerSec: 2200, intensity: .balanced)
        XCTAssertEqual(balNormal.renderWindow, 4)
        XCTAssertEqual(balNormal.preloadWindow, 6)
        XCTAssertEqual(balNormal.retainPages, 24)
        XCTAssertEqual(balNormal.maxExtractPerTick, 8)
        XCTAssertEqual(balFast.renderWindow, 6)
        XCTAssertEqual(balFast.preloadWindow, 10)
        XCTAssertEqual(balFast.retainPages, 36)
        XCTAssertEqual(balFast.maxExtractPerTick, 12)

        let highNormal = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPtPerSec: 0, intensity: .high)
        let highFast = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPtPerSec: -1800, intensity: .high)
        XCTAssertEqual(highNormal.retainPages, 32)
        XCTAssertEqual(highNormal.maxExtractPerTick, 10)
        XCTAssertEqual(highFast.retainPages, 48)
        XCTAssertEqual(highFast.maxExtractPerTick, 16)

        XCTAssertEqual(
            AdaptivePreloadEngine.measureScrollVelocity(previousPosition: 100, nextPosition: 460, elapsedMs: 200),
            1800.0,
            accuracy: 0.001
        )
        XCTAssertEqual(
            AdaptivePreloadEngine.measureScrollVelocity(previousPosition: 100, nextPosition: 460, elapsedMs: 0),
            0.0
        )
    }

    // MARK: - Comic Load Window Planner & Extraction Batch Parity

    func testPlanComicWindowPriorityAndEvictionOrder() {
        let spreads = (0..<60).map { [$0] }
        let plan = ComicLoadWindowPlanner.planComicWindow(
            ComicWindowParams(
                spreads: spreads,
                currentSpread: 30,
                prioritizedSpread: 30,
                visibleStart: 29,
                visibleEnd: 31,
                preloadWindow: 2,
                retainPages: 18,
                extracted: [0, 5, 11, 12, 30, 48, 49, 55]
            )
        )

        // Prioritized spread 30 is already extracted, so visible 29, 31 come first, then ring 32, 28
        XCTAssertEqual(plan.extract, [29, 31, 32, 28])
        // Pages with |page - 30| > 18 are 0, 5, 11, 49, 55 (12 and 48 have distance == 18 so retained)
        XCTAssertEqual(plan.release, [0, 5, 11, 49, 55])

        let batch = ComicLoadWindowPlanner.selectComicExtractionBatch(
            ComicExtractionBatchParams(
                extract: plan.extract,
                requested: [29],
                inFlightCount: 1,
                maxExtractPerTick: 3,
                skipped: []
            )
        )
        XCTAssertEqual(batch.batch, [31, 32])
        XCTAssertTrue(batch.hasMore)
    }

    // MARK: - Thumbnail Sizing, Eviction & Scrubber Math Parity

    func testThumbnailDimensionsNeverUpscaleAndFarthestEviction() {
        // Large portrait image fits 160x220
        let portrait = ComicThumbnailSizing.thumbDimensions(naturalWidth: 1000, naturalHeight: 1600)
        XCTAssertEqual(portrait.width, 138)
        XCTAssertEqual(portrait.height, 220)

        // Large landscape image fits 160x220
        let landscape = ComicThumbnailSizing.thumbDimensions(naturalWidth: 2000, naturalHeight: 1000)
        XCTAssertEqual(landscape.width, 160)
        XCTAssertEqual(landscape.height, 80)

        // Small image never upscales
        let small = ComicThumbnailSizing.thumbDimensions(naturalWidth: 80, naturalHeight: 100)
        XCTAssertEqual(small.width, 80)
        XCTAssertEqual(small.height, 100)

        // Farthest page eviction
        XCTAssertEqual(ComicThumbnailSizing.farthestPageIndex(in: [2, 10, 25, 40], from: 38), 2)
        XCTAssertEqual(ComicThumbnailSizing.farthestPageIndex(in: [2, 10, 25, 40], from: 5), 40)

        // Scrubber RTL ratio & keyboard
        XCTAssertEqual(ComicScrubberMath.pageIndex(forNormalizedX: 0.0, pageCount: 10, rtl: false), 0)
        XCTAssertEqual(ComicScrubberMath.pageIndex(forNormalizedX: 0.0, pageCount: 10, rtl: true), 9)
        XCTAssertEqual(ComicScrubberMath.resolveKeyPage(key: .arrowLeft, currentPage: 4, pageCount: 10, rtl: true), 5)
        XCTAssertEqual(ComicScrubberMath.resolveKeyPage(key: .arrowRight, currentPage: 4, pageCount: 10, rtl: true), 3)
    }

    // MARK: - Integration: CBZ, ZIP, CBR (RAR4), RAR (RAR5), Thumbnail Eviction & Zero Handle Leaks

    func testIntegrationCbzZipCbrRarFixturesAndDisposeCleanup() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("natsu-comic-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let portraitPng = try makePngData(width: 400, height: 600)
        let widePng = try makePngData(width: 900, height: 500)

        let cbzURL = tempDir.appendingPathComponent("volume.cbz")
        let zipURL = tempDir.appendingPathComponent("volume.zip")
        let cbrURL = tempDir.appendingPathComponent("volume.cbr")
        let rarURL = tempDir.appendingPathComponent("volume.rar")

        let fixtureEntries: [(name: String, data: Data)] = [
            ("ch1/page10.png", widePng),
            ("ch1/page2.png", portraitPng),
            ("ch1/page1.png", portraitPng),
            ("ch1/readme.txt", Data("ignore me".utf8))
        ]

        try writeZipFixture(entries: fixtureEntries, to: cbzURL)
        try writeZipFixture(entries: fixtureEntries, to: zipURL)
        try writeRar4Fixture(entries: fixtureEntries, to: cbrURL)
        try writeRar5Fixture(entries: fixtureEntries, to: rarURL)

        for (url, expectedFormat) in [
            (cbzURL, BookFormat.cbz),
            (zipURL, BookFormat.zip),
            (cbrURL, BookFormat.cbr),
            (rarURL, BookFormat.rar)
        ] {
            let engine = try ArchivePageEngine(fileURL: url)
            XCTAssertEqual(engine.format, expectedFormat)
            XCTAssertEqual(engine.entries.map(\.name), ["ch1/page1.png", "ch1/page2.png", "ch1/page10.png"])

            // Decode portrait and wide spread off MainActor
            let page0 = try await engine.decodePage(at: 0)
            XCTAssertEqual(page0.naturalWidth, 400)
            XCTAssertEqual(page0.naturalHeight, 600)
            XCTAssertFalse(page0.isWideSpread)

            let page2 = try await engine.decodePage(at: 2)
            XCTAssertEqual(page2.naturalWidth, 900)
            XCTAssertEqual(page2.naturalHeight, 500)
            XCTAssertTrue(page2.isWideSpread)

            // Memory pressure trim preserves visible page 0 and evicts page 2
            let evicted = await engine.trimMemory(keepingVisiblePages: [0])
            XCTAssertEqual(evicted, 1)
            let cachedAfterTrim = await engine.cachedPageIndices
            XCTAssertEqual(cachedAfterTrim, [0])

            let rarFdBeforeDispose = await engine.rarFileDescriptor
            await engine.dispose()

            let cachedAfterDispose = await engine.cachedPageCount
            let openAfterDispose = await engine.isArchiveOpen
            let rarFdAfterDispose = await engine.rarFileDescriptor
            XCTAssertEqual(cachedAfterDispose, 0)
            XCTAssertFalse(openAfterDispose)
            XCTAssertEqual(rarFdAfterDispose, -1)

            if rarFdBeforeDispose >= 0 {
                // Confirm POSIX file descriptor was genuinely closed (zero leaked handles).
                XCTAssertEqual(fcntl(rarFdBeforeDispose, F_GETFD), -1)
            }
        }
    }

    func testIndependent48EntryThumbnailCacheAndEviction() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("natsu-thumb-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let pagePng = try makePngData(width: 640, height: 880)
        let entries = (0..<52).map { index in
            (name: String(format: "page_%03d.png", index + 1), data: pagePng)
        }
        let cbzURL = tempDir.appendingPathComponent("fifty_two.cbz")
        try writeZipFixture(entries: entries, to: cbzURL)

        let engine = try ArchivePageEngine(fileURL: cbzURL)
        let thumbCache = ThumbnailCacheActor(engine: engine)

        // Decode page 0 into main page cache
        _ = try await engine.decodePage(at: 0)
        let mainCountBefore = await engine.cachedPageCount
        XCTAssertEqual(mainCountBefore, 1)

        // Request 50 thumbnails (pages 0...49); cache must cap at 48 and evict farthest (0 and 1)
        for i in 0..<50 {
            let thumb = await thumbCache.thumbnail(for: i)
            XCTAssertNotNil(thumb)
            if let thumb {
                XCTAssertLessThanOrEqual(thumb.width, ComicThumbnailSizing.maxWidth)
                XCTAssertLessThanOrEqual(thumb.height, ComicThumbnailSizing.maxHeight)
            }
        }

        let thumbCount = await thumbCache.cachedCount
        let thumbIndices = await thumbCache.cachedPageIndices
        XCTAssertEqual(thumbCount, ComicThumbnailSizing.cacheCapacity)
        XCTAssertFalse(thumbIndices.contains(0))
        XCTAssertFalse(thumbIndices.contains(1))
        XCTAssertTrue(thumbIndices.contains(49))

        // Main page cache was NEVER mutated by ThumbnailCacheActor
        let mainIndices = await engine.cachedPageIndices
        XCTAssertEqual(mainIndices, [0])

        // Releasing main page cache never invalidates thumbnails
        await engine.releasePages([0])
        let thumb49StillPresent = await thumbCache.cachedThumbnail(for: 49)
        XCTAssertNotNil(thumb49StillPresent)

        await thumbCache.dispose()
        await engine.dispose()
        let finalThumbCount = await thumbCache.cachedCount
        XCTAssertEqual(finalThumbCount, 0)
    }

    // MARK: - Fixture Builders (PNG, ZIP/CBZ, RAR4/CBR, RAR5/RAR)

    private func makePngData(width: Int, height: Int) throws -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw NSError(domain: "ComicEngineTests", code: 1)
        }
        ctx.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let cgImage = ctx.makeImage() else {
            throw NSError(domain: "ComicEngineTests", code: 2)
        }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "ComicEngineTests", code: 3)
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "ComicEngineTests", code: 4)
        }
        return data as Data
    }

    private func writeZipFixture(entries: [(name: String, data: Data)], to url: URL) throws {
        guard let archive = Archive(url: url, accessMode: .create) else {
            throw NSError(domain: "ComicEngineTests", code: 10)
        }
        for entry in entries {
            try archive.addEntry(
                with: entry.name,
                type: .file,
                uncompressedSize: Int64(entry.data.count),
                compressionMethod: .none
            ) { position, size in
                let start = Int(position)
                let end = min(entry.data.count, start + size)
                return entry.data.subdata(in: start..<end)
            }
        }
    }

    private func writeRar4Fixture(entries: [(name: String, data: Data)], to url: URL) throws {
        var out = Data([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x00]) // RAR4 marker
        // Archive header (0x73, 13 bytes)
        var mainHdr = Data(repeating: 0, count: 13)
        mainHdr[2] = 0x73
        mainHdr[5] = 13
        out.append(mainHdr)

        for entry in entries {
            let nameBytes = Data(entry.name.utf8)
            let headSize = UInt16(32 + nameBytes.count)
            var hdr = Data(repeating: 0, count: 32)
            hdr[2] = 0x74 // FILE_HEAD
            hdr[3] = 0x00
            hdr[4] = 0x80 // LONG_BLOCK
            writeLE16(headSize, into: &hdr, at: 5)
            writeLE32(UInt32(entry.data.count), into: &hdr, at: 7)  // PACK_SIZE
            writeLE32(UInt32(entry.data.count), into: &hdr, at: 11) // UNP_SIZE
            hdr[24] = 29   // UNP_VER
            hdr[25] = 0x30 // METHOD = stored
            writeLE16(UInt16(nameBytes.count), into: &hdr, at: 26)
            out.append(hdr)
            out.append(nameBytes)
            out.append(entry.data)
        }

        // End of archive (0x7B, 7 bytes)
        out.append(Data([0x00, 0x00, 0x7B, 0x00, 0x40, 0x07, 0x00]))
        try out.write(to: url)
    }

    private func writeRar5Fixture(entries: [(name: String, data: Data)], to url: URL) throws {
        var out = Data([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x01, 0x00]) // RAR5 signature
        // Main archive header (type 1)
        appendRar5Block(into: &out, body: Data([0x01, 0x00, 0x00]), payload: Data())

        for entry in entries {
            let nameBytes = Data(entry.name.utf8)
            var body = Data()
            appendVint(2, to: &body)                      // HEAD_TYPE = File
            appendVint(0x0002, to: &body)                 // HEAD_FLAGS = data area present
            appendVint(UInt64(entry.data.count), to: &body) // DATA_SIZE
            appendVint(0, to: &body)                      // FILE_FLAGS = regular file
            appendVint(UInt64(entry.data.count), to: &body) // UNP_SIZE
            appendVint(0, to: &body)                      // FILE_ATTR
            appendVint(0, to: &body)                      // COMPRESSION_INFO (method 0 = stored)
            appendVint(0, to: &body)                      // HOST_OS
            appendVint(UInt64(nameBytes.count), to: &body)
            body.append(nameBytes)
            appendRar5Block(into: &out, body: body, payload: entry.data)
        }

        // End of archive header (type 5)
        appendRar5Block(into: &out, body: Data([0x05, 0x00, 0x00]), payload: Data())
        try out.write(to: url)
    }

    private func appendRar5Block(into out: inout Data, body: Data, payload: Data) {
        out.append(Data([0x00, 0x00, 0x00, 0x00])) // CRC32 placeholder
        appendVint(UInt64(body.count), to: &out)
        out.append(body)
        out.append(payload)
    }

    private func appendVint(_ value: UInt64, to data: inout Data) {
        var v = value
        repeat {
            var byte = UInt8(v & 0x7F)
            v >>= 7
            if v != 0 { byte |= 0x80 }
            data.append(byte)
        } while v != 0
    }

    private func writeLE16(_ value: UInt16, into data: inout Data, at offset: Int) {
        data[offset] = UInt8(value & 0xFF)
        data[offset + 1] = UInt8((value >> 8) & 0xFF)
    }

    private func writeLE32(_ value: UInt32, into data: inout Data, at offset: Int) {
        data[offset] = UInt8(value & 0xFF)
        data[offset + 1] = UInt8((value >> 8) & 0xFF)
        data[offset + 2] = UInt8((value >> 16) & 0xFF)
        data[offset + 3] = UInt8((value >> 24) & 0xFF)
    }
}
