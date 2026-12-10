import CLibUnrar
import CoreGraphics
import Foundation
@testable import NatsuCore
import XCTest
import ZIPFoundation

final class ComicEngineTests: XCTestCase {
    // MARK: - computeSpreads Parity (`comicLayout.ts:L15-L43`)

    func testComputeSpreadsSingleWebtoonAndDouble() {
        XCTAssertEqual(ComicLayoutSolver.computeSpreads(pageCount: 0, layout: .double, coverSolo: true), [])
        XCTAssertEqual(
            ComicLayoutSolver.computeSpreads(pageCount: 4, layout: .single, coverSolo: true),
            [[0], [1], [2], [3]]
        )
        XCTAssertEqual(
            ComicLayoutSolver.computeSpreads(pageCount: 3, layout: .webtoon, coverSolo: false),
            [[0], [1], [2]]
        )
        XCTAssertEqual(
            ComicLayoutSolver.computeSpreads(pageCount: 5, layout: .double, coverSolo: true),
            [[0], [1, 2], [3, 4]]
        )
        XCTAssertEqual(
            ComicLayoutSolver.computeSpreads(pageCount: 5, layout: .double, coverSolo: false),
            [[0, 1], [2, 3], [4]]
        )
    }

    func testComputeSpreadsWidePagesRealignment() {
        // Page 2 is wide: cover [0], [1] solo because next is wide, [2] wide solo, [3, 4] paired, [5] solo
        let spreads = ComicLayoutSolver.computeSpreads(
            pageCount: 6,
            layout: .double,
            coverSolo: true,
            widePages: [2]
        )
        XCTAssertEqual(spreads, [[0], [1], [2], [3, 4], [5]])
        XCTAssertTrue(ComicLayoutSolver.isWidePage(width: 2400, height: 1600))
        XCTAssertFalse(ComicLayoutSolver.isWidePage(width: 1200, height: 1600))
    }

    // MARK: - Prefix-Sum Offsets, findSpreadRange & anchorSpread (`pagedVirtual.ts:L12-L83`)

    func testCumulativeOffsetsFindSpreadRangeAndAnchorSpread() {
        let offsets = ComicLayoutSolver.cumulativeOffsets(heights: [100, 200, 150, 100], gap: 28)
        // [0, 128, 356, 534, 634]
        XCTAssertEqual(offsets, [0, 128, 356, 534, 634])

        let range = ComicLayoutSolver.findSpreadRange(offsets: offsets, top: 130, bottom: 360, overscan: 1)
        XCTAssertEqual(range.start, 0)
        XCTAssertEqual(range.end, 3)

        let tight = ComicLayoutSolver.findSpreadRange(offsets: offsets, top: 130, bottom: 350, overscan: 0)
        XCTAssertEqual(tight.start, 1)
        XCTAssertEqual(tight.end, 1)

        XCTAssertEqual(ComicLayoutSolver.anchorSpread(offsets: offsets, scrollTop: 0), 0)
        XCTAssertEqual(ComicLayoutSolver.anchorSpread(offsets: offsets, scrollTop: 127), 0)
        XCTAssertEqual(ComicLayoutSolver.anchorSpread(offsets: offsets, scrollTop: 128), 1)
        XCTAssertEqual(ComicLayoutSolver.anchorSpread(offsets: offsets, scrollTop: 534), 3)
        XCTAssertEqual(ComicLayoutSolver.anchorSpread(offsets: offsets, scrollTop: 9999), 3)

        let empty = ComicLayoutSolver.findSpreadRange(offsets: [0], top: 0, bottom: 500, overscan: 2)
        XCTAssertEqual(empty.start, 0)
        XCTAssertEqual(empty.end, -1)
    }

    // MARK: - Screen-Space Quads, RTL Ordering, Fit Modes & Resize Anchor Preservation

    func testVisibleSpreadQuadsLTRvsRTLAndFitModes() {
        let spreads = [[0], [1, 2]]
        let offsets = ComicLayoutSolver.cumulativeOffsets(heights: [1000, 1000], gap: 28)
        let sizes: [Int: CGSize] = [
            0: CGSize(width: 800, height: 1200),
            1: CGSize(width: 800, height: 1200),
            2: CGSize(width: 800, height: 1200)
        ]
        let viewport = CGSize(width: 1200, height: 900)

        let ltrQuads = ComicLayoutSolver.computeVisibleSpreadQuads(
            spreads: spreads,
            offsets: offsets,
            visibleRange: (1, 1),
            pageNaturalSizes: sizes,
            fit: .page,
            layout: .double,
            readingDirection: .ltr,
            manualScale: 1.0,
            viewportSize: viewport,
            scrollTop: 0
        )
        XCTAssertEqual(ltrQuads.count, 1)
        XCTAssertEqual(ltrQuads[0].pages.map(\.pageIndex), [1, 2])
        XCTAssertLessThan(ltrQuads[0].pages[0].viewportFrame.minX, ltrQuads[0].pages[1].viewportFrame.minX)

        let rtlQuads = ComicLayoutSolver.computeVisibleSpreadQuads(
            spreads: spreads,
            offsets: offsets,
            visibleRange: (1, 1),
            pageNaturalSizes: sizes,
            fit: .page,
            layout: .double,
            readingDirection: .rtl,
            manualScale: 1.0,
            viewportSize: viewport,
            scrollTop: 0
        )
        XCTAssertEqual(rtlQuads.count, 1)
        XCTAssertEqual(rtlQuads[0].pages.map(\.pageIndex), [2, 1])
        XCTAssertLessThan(rtlQuads[0].pages[0].viewportFrame.minX, rtlQuads[0].pages[1].viewportFrame.minX)

        // Manual zoom clamping (45% to 180%)
        XCTAssertEqual(ComicLayoutSolver.clampManualScale(0.1), 0.45, accuracy: 0.0001)
        XCTAssertEqual(ComicLayoutSolver.clampManualScale(3.5), 1.80, accuracy: 0.0001)
    }

    func testExactResizeAnchorPreservation() {
        let spreads = [[0], [1], [2], [3]]
        let spreadOfPage = ComicLayoutSolver.spreadOfPageMap(spreads: spreads, pageCount: 4)
        let beforeOffsets = ComicLayoutSolver.cumulativeOffsets(heights: [1000, 1000, 1000, 1000], gap: 28)
        let topPad = ComicLayoutSolver.pagedGridTopPad
        let beforeContentH = topPad + beforeOffsets.last! + topPad

        // User is 140pt into page 2
        let scrollBefore = topPad + beforeOffsets[2] + 140
        let anchor = ComicLayoutSolver.readScrollAnchor(
            scrollTop: scrollBefore,
            contentHeight: beforeContentH,
            viewportHeight: 800,
            offsets: beforeOffsets,
            spreads: spreads,
            topPad: topPad
        )
        XCTAssertEqual(anchor.pageIndex, 2)
        XCTAssertEqual(anchor.pageOffset ?? -1, 140, accuracy: 0.001)

        // Viewport resizes wider -> pages grow taller (1400pt each)
        let afterOffsets = ComicLayoutSolver.cumulativeOffsets(heights: [1400, 1400, 1400, 1400], gap: 28)
        let afterContentH = topPad + afterOffsets.last! + topPad
        let restoredScroll = ComicLayoutSolver.resolveScrollTop(
            for: anchor,
            contentHeight: afterContentH,
            viewportHeight: 900,
            offsets: afterOffsets,
            spreadOfPage: spreadOfPage,
            topPad: topPad
        )
        XCTAssertEqual(restoredScroll, topPad + afterOffsets[2] + 140, accuracy: 0.001)
    }

    // MARK: - Velocity-Adaptive Preload Profiles at 1800 pt/s & planComicWindow

    func testAdaptivePreloadProfilesAt1800PtPerSec() {
        let lowSlow = ComicPreloadPlanner.resolveAdaptivePreloadProfile(velocityPtPerSec: 1799, intensity: .low)
        let lowFast = ComicPreloadPlanner.resolveAdaptivePreloadProfile(velocityPtPerSec: 1800, intensity: .low)
        XCTAssertEqual(lowSlow.retainPages, 18)
        XCTAssertEqual(lowFast.retainPages, 22)

        let balSlow = ComicPreloadPlanner.resolveAdaptivePreloadProfile(velocityPtPerSec: 500, intensity: .balanced)
        let balFast = ComicPreloadPlanner.resolveAdaptivePreloadProfile(velocityPtPerSec: 2200, intensity: .balanced)
        XCTAssertEqual(balSlow.renderWindow, 4)
        XCTAssertEqual(balSlow.preloadWindow, 6)
        XCTAssertEqual(balSlow.retainPages, 24)
        XCTAssertEqual(balFast.renderWindow, 6)
        XCTAssertEqual(balFast.preloadWindow, 10)
        XCTAssertEqual(balFast.retainPages, 36)

        let highSlow = ComicPreloadPlanner.resolveAdaptivePreloadProfile(velocityPtPerSec: 0, intensity: .high)
        let highFast = ComicPreloadPlanner.resolveAdaptivePreloadProfile(velocityPtPerSec: 1800, intensity: .high)
        XCTAssertEqual(highSlow.retainPages, 32)
        XCTAssertEqual(highFast.retainPages, 48)
        XCTAssertEqual(highFast.maxExtractPerTick, 16)
    }

    func testPlanComicWindowPriorityAndEviction() {
        let spreads = (0..<60).map { [$0] }
        let plan = ComicPreloadPlanner.planComicWindow(
            spreads: spreads,
            currentSpread: 30,
            prioritizedSpread: 30,
            visibleStart: 29,
            visibleEnd: 31,
            preloadWindow: 2,
            retainPages: 18,
            extracted: [0, 5, 25, 30, 55]
        )

        // Priority: current (30, already extracted) -> visible (29, 31) -> preload ring (32, 28, 33)
        XCTAssertEqual(plan.extract, [29, 31, 32, 28, 33])
        // Evict pages with |page - 30| > 18 that are not wanted: 0, 5, 55 (25 is within retainPages)
        XCTAssertEqual(plan.release, [0, 5, 55])

        let batch = ComicPreloadPlanner.selectComicExtractionBatch(
            extract: plan.extract,
            requested: [29],
            inFlightCount: 1,
            maxExtractPerTick: 3,
            skipped: [32]
        )
        XCTAssertEqual(batch.batch, [31, 28])
        XCTAssertTrue(batch.hasMore)
    }

    // MARK: - GPU Texture Tiling for Tall Webtoon Strips (>16,384 px)

    func testTextureTilePlannerSplitsOversizedWebtoonStrip() {
        let normal = TextureTilePlanner.planTiles(pixelWidth: 2400, pixelHeight: 3600)
        XCTAssertEqual(normal.count, 1)
        XCTAssertEqual(normal[0].normalizedRect, CGRect(x: 0, y: 0, width: 1, height: 1))

        let tallStrip = TextureTilePlanner.planTiles(
            pixelWidth: 1600,
            pixelHeight: 24000,
            maxTextureDimension: 16384,
            preferredTileDimension: 4096
        )
        XCTAssertEqual(tallStrip.count, 6)
        XCTAssertEqual(tallStrip.first?.pixelRect, CGRect(x: 0, y: 0, width: 1600, height: 4096))
        XCTAssertEqual(tallStrip.last?.pixelRect.maxY ?? 0, 24000, accuracy: 0.001)
        for tile in tallStrip {
            XCTAssertLessThanOrEqual(tile.pixelRect.width, 16384)
            XCTAssertLessThanOrEqual(tile.pixelRect.height, 16384)
        }
    }

    // MARK: - Scroll Physics (Momentum, Rubber-Banding, Pinch Zoom, Snap)

    func testScrollPhysicsPinchZoomAndSnap() {
        var physics = ComicScrollPhysics(scrollTop: 500, manualScale: 1.0)
        let zoomed = physics.applyPinchMagnification(magnificationDelta: 0.5, focalYInViewport: 200)
        XCTAssertEqual(zoomed, 1.5, accuracy: 0.001)
        XCTAssertEqual(physics.scrollTop, 850, accuracy: 0.001)

        // Rubber-band damping stays strictly smaller than raw overscroll
        XCTAssertLessThan(ComicScrollPhysics.rubberBand(offset: 300, dimension: 800), 300)

        // Snap disabled for webtoon and manual fit
        let offsets = [0.0, 1000.0, 2000.0]
        physics.scheduleSnapIfNeeded(
            snapEnabled: true,
            layout: .webtoon,
            fit: .width,
            offsets: offsets,
            topPad: 0,
            maxScroll: 2000
        )
        XCTAssertNil(physics.snapTargetY)

        physics.scheduleSnapIfNeeded(
            snapEnabled: true,
            layout: .single,
            fit: .width,
            offsets: offsets,
            topPad: 82,
            maxScroll: 2082
        )
        XCTAssertEqual(physics.snapTargetY ?? -1, 1082, accuracy: 0.001)
    }

    // MARK: - ThumbnailCacheActor 48-Entry Farthest-Page Eviction

    func testThumbnailDimensionsAnd48EntryEviction() async {
        // Aspect-preserving downscale, never upscales
        let down = ThumbnailCacheActor.thumbDimensions(naturalWidth: 1600, naturalHeight: 2400)
        XCTAssertLessThanOrEqual(down.width, 160)
        XCTAssertLessThanOrEqual(down.height, 220)
        XCTAssertEqual(down.width, 147)
        XCTAssertEqual(down.height, 220)

        let small = ThumbnailCacheActor.thumbDimensions(naturalWidth: 80, naturalHeight: 100)
        XCTAssertEqual(small.width, 80)
        XCTAssertEqual(small.height, 100)

        let cache = ThumbnailCacheActor()
        for i in 0..<52 {
            await cache.store(ComicThumbnail(pageIndex: i, width: 100, height: 140, data: Data([UInt8(i)])))
        }
        let finalCount = await cache.count
        XCTAssertEqual(finalCount, 48)
        let remaining = await cache.cachedPageIndices
        // Pages 0, 1, 2, 3 were farthest from 48..51 and must have been evicted
        XCTAssertFalse(remaining.contains(0))
        XCTAssertFalse(remaining.contains(1))
        XCTAssertFalse(remaining.contains(2))
        XCTAssertFalse(remaining.contains(3))
        XCTAssertTrue(remaining.contains(51))

        // Keyboard scrubber RTL parity
        XCTAssertEqual(
            ThumbnailCacheActor.resolveScrubberKeyPage(key: "ArrowLeft", currentPage: 5, pageCount: 10, rtl: true),
            6
        )
        XCTAssertEqual(
            ThumbnailCacheActor.resolveScrubberKeyPage(key: "ArrowRight", currentPage: 5, pageCount: 10, rtl: true),
            4
        )
    }

    // MARK: - ArchivePageEngine Integration (ZIP/CBZ & RAR4/CBR + Zero Leaked Handles)

    func testArchivePageEngineZipNaturalSortAndDispose() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let cbzURL = tempDir.appendingPathComponent("manga.cbz")
        guard let archive = Archive(url: cbzURL, accessMode: .create) else {
            XCTFail("Failed to create test CBZ archive")
            return
        }

        let files: [(String, Data)] = [
            ("ch1/page10.png", Data([10, 10, 10])),
            ("ch1/page2.png", Data([2, 2, 2])),
            ("ch1/Page1.JPG", Data([1, 1, 1])),
            ("ch1/notes.txt", Data("ignore me".utf8))
        ]
        for (path, payload) in files {
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(payload.count), provider: { position, size in
                payload.subdata(in: Int(position)..<Int(position) + size)
            })
        }

        let engine = try ArchivePageEngine(fileURL: cbzURL, format: .cbz)
        let entries = await engine.pageEntries
        XCTAssertEqual(entries.map(\.name), ["ch1/Page1.JPG", "ch1/page2.png", "ch1/page10.png"])

        let p0 = try await engine.extractPageData(at: 0)
        XCTAssertEqual(p0, Data([1, 1, 1]))

        // Thumbnail read is independent of main cache
        await engine.releasePage(at: 0)
        let cachedAfterRelease = await engine.cachedPageCount
        XCTAssertEqual(cachedAfterRelease, 0)
        let thumbBytes = try await engine.getPageDataForThumbnail(at: 0)
        XCTAssertEqual(thumbBytes, Data([1, 1, 1]))
        let cachedAfterThumb = await engine.cachedPageCount
        XCTAssertEqual(cachedAfterThumb, 0)

        await engine.dispose()
        let isDisposed = await engine.isDisposed
        XCTAssertTrue(isDisposed)
    }

    func testArchivePageEngineRar4FileBackedAndZeroLeakedHandles() async throws {
        let handlesBefore = natsu_unrar_active_handle_count()

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let cbrURL = tempDir.appendingPathComponent("volume.cbr")
        let rarData = makeStoredRar4Fixture(entries: [
            ("vol1/page10.jpg", Data([0xAA, 0xBB, 0xCC])),
            ("vol1/page2.png", Data([0x11, 0x22])),
            ("vol1/readme.txt", Data("skip".utf8))
        ])
        try rarData.write(to: cbrURL)

        let engine = try ArchivePageEngine(fileURL: cbrURL, format: .cbr)
        XCTAssertEqual(natsu_unrar_active_handle_count(), handlesBefore + 1)

        let entries = await engine.pageEntries
        XCTAssertEqual(entries.map(\.name), ["vol1/page2.png", "vol1/page10.jpg"])

        let first = try await engine.extractPageData(at: 0)
        let second = try await engine.extractPageData(at: 1)
        XCTAssertEqual(first, Data([0x11, 0x22]))
        XCTAssertEqual(second, Data([0xAA, 0xBB, 0xCC]))

        await engine.dispose()
        XCTAssertEqual(natsu_unrar_active_handle_count(), handlesBefore)
    }

    // MARK: - Minimal Valid Stored RAR4 Fixture Builder

    private func makeStoredRar4Fixture(entries: [(name: String, data: Data)]) -> Data {
        var out = Data([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x00]) // RAR4 signature

        // Archive header (0x73, size 13)
        out.append(contentsOf: [0x00, 0x00, 0x73, 0x00, 0x00, 0x0D, 0x00])
        out.append(Data(repeating: 0, count: 6))

        for (name, payload) in entries {
            let nameBytes = Array(name.utf8)
            let headSize = UInt16(32 + nameBytes.count)
            var hdr = Data()
            hdr.append(contentsOf: [0x00, 0x00]) // HEAD_CRC
            hdr.append(0x74) // FILE_HEAD
            hdr.append(contentsOf: [0x00, 0x80]) // HEAD_FLAGS (LONG_BLOCK)
            hdr.append(UInt8(headSize & 0xFF))
            hdr.append(UInt8((headSize >> 8) & 0xFF))

            func appendLE32(_ v: UInt32) {
                hdr.append(UInt8(v & 0xFF))
                hdr.append(UInt8((v >> 8) & 0xFF))
                hdr.append(UInt8((v >> 16) & 0xFF))
                hdr.append(UInt8((v >> 24) & 0xFF))
            }

            let size32 = UInt32(payload.count)
            appendLE32(size32) // PACK_SIZE
            appendLE32(size32) // UNP_SIZE
            hdr.append(0x03) // HOST_OS (Unix)
            appendLE32(0) // FILE_CRC
            appendLE32(0) // FTIME
            hdr.append(29) // UNP_VER
            hdr.append(0x30) // METHOD = Store
            hdr.append(UInt8(nameBytes.count & 0xFF))
            hdr.append(UInt8((nameBytes.count >> 8) & 0xFF))
            appendLE32(0) // ATTR
            hdr.append(contentsOf: nameBytes)

            out.append(hdr)
            out.append(payload)
        }

        // End of archive (0x7B, size 7)
        out.append(contentsOf: [0x00, 0x00, 0x7B, 0x00, 0x00, 0x07, 0x00])
        return out
    }
}
