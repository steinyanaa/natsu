import CoreGraphics
import Foundation
@testable import NatsuCore
import XCTest

final class ComicEngineUnitTests: XCTestCase {
    // MARK: - Natural Sorting & Image Filtering

    func testSupportedImageExtensionsAndNaturalSorting() {
        let rawEntries = [
            "vol1/page10.jpg",
            "vol1/page2.JPG",
            "vol1/page1.png",
            "vol1/cover.webp",
            "vol1/extra.avif",
            "vol1/anim.gif",
            "vol1/scan.bmp",
            "vol1/page11.jpeg",
            "vol1/notes.txt",
            "vol1/ComicInfo.xml",
            "vol1/.DS_Store"
        ]

        let filtered = rawEntries.filter { ComicLayoutEngine.isSupportedImageFilename($0) }
        XCTAssertEqual(filtered.count, 8)
        XCTAssertFalse(filtered.contains("vol1/notes.txt"))
        XCTAssertFalse(filtered.contains("vol1/ComicInfo.xml"))
        XCTAssertFalse(filtered.contains("vol1/.DS_Store"))

        let sorted = ComicLayoutEngine.naturalSort([
            "ch1/page10.jpg",
            "ch1/page2.jpg",
            "ch1/page1.jpg",
            "ch2/page1.jpg",
            "ch10/page1.jpg"
        ])
        XCTAssertEqual(
            sorted,
            [
                "ch1/page1.jpg",
                "ch1/page2.jpg",
                "ch1/page10.jpg",
                "ch2/page1.jpg",
                "ch10/page1.jpg"
            ]
        )
    }

    // MARK: - computeSpreads & Wide-Page Isolation

    func testComputeSpreadsSingleDoubleWebtoonAndWidePages() {
        // Empty
        XCTAssertEqual(ComicLayoutEngine.computeSpreads(pageCount: 0, layout: .single, coverSolo: true), [])

        // Single & webtoon always 1 page per spread
        XCTAssertEqual(
            ComicLayoutEngine.computeSpreads(pageCount: 4, layout: .single, coverSolo: true),
            [[0], [1], [2], [3]]
        )
        XCTAssertEqual(
            ComicLayoutEngine.computeSpreads(pageCount: 4, layout: .webtoon, coverSolo: true),
            [[0], [1], [2], [3]]
        )

        // Double with coverSolo = true
        XCTAssertEqual(
            ComicLayoutEngine.computeSpreads(pageCount: 6, layout: .double, coverSolo: true),
            [[0], [1, 2], [3, 4], [5]]
        )

        // Double with coverSolo = false
        XCTAssertEqual(
            ComicLayoutEngine.computeSpreads(pageCount: 6, layout: .double, coverSolo: false),
            [[0, 1], [2, 3], [4, 5]]
        )

        // Double with landscape wide page at index 2 isolates page 2 and realigns subsequent pairs
        XCTAssertEqual(
            ComicLayoutEngine.computeSpreads(pageCount: 6, layout: .double, coverSolo: true, widePages: [2]),
            [[0], [1], [2], [3, 4], [5]]
        )

        // Wide-page threshold: naturalWidth > naturalHeight * 1.2
        XCTAssertFalse(ComicLayoutEngine.isWidePage(naturalWidth: 1200, naturalHeight: 1000))
        XCTAssertTrue(ComicLayoutEngine.isWidePage(naturalWidth: 1201, naturalHeight: 1000))
        XCTAssertFalse(ComicLayoutEngine.isWidePage(naturalWidth: 800, naturalHeight: 1200))

        // RTL visual ordering in double spread
        let spread = ComicSpread(spreadIndex: 1, pages: [1, 2])
        XCTAssertEqual(spread.orderedPages(rtl: false), [1, 2])
        XCTAssertEqual(spread.orderedPages(rtl: true), [2, 1])
    }

    // MARK: - AdaptivePreloadProfile & 1800 pt/s Velocity Threshold

    func testResolveAdaptivePreloadProfileAndVelocityThreshold() {
        // Low intensity
        let lowNormal = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPxPerSec: 1799, intensity: .low)
        XCTAssertEqual(lowNormal.renderWindow, 3)
        XCTAssertEqual(lowNormal.preloadWindow, 4)
        XCTAssertEqual(lowNormal.retainPages, 18)
        XCTAssertEqual(lowNormal.maxExtractPerTick, 6)

        let lowFast = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPxPerSec: 1800, intensity: .low)
        XCTAssertEqual(lowFast.renderWindow, 4)
        XCTAssertEqual(lowFast.preloadWindow, 6)
        XCTAssertEqual(lowFast.retainPages, 22)
        XCTAssertEqual(lowFast.maxExtractPerTick, 8)

        // Balanced intensity
        let balNormal = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPxPerSec: 0, intensity: .balanced)
        XCTAssertEqual(balNormal.renderWindow, 4)
        XCTAssertEqual(balNormal.preloadWindow, 6)
        XCTAssertEqual(balNormal.retainPages, 24)
        XCTAssertEqual(balNormal.maxExtractPerTick, 8)

        let balFast = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPxPerSec: -2400, intensity: .balanced)
        XCTAssertEqual(balFast.renderWindow, 6)
        XCTAssertEqual(balFast.preloadWindow, 10)
        XCTAssertEqual(balFast.retainPages, 36)
        XCTAssertEqual(balFast.maxExtractPerTick, 12)

        // High intensity
        let highNormal = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPxPerSec: Double.nan, intensity: .high)
        XCTAssertEqual(highNormal.renderWindow, 5)
        XCTAssertEqual(highNormal.preloadWindow, 9)
        XCTAssertEqual(highNormal.retainPages, 32)
        XCTAssertEqual(highNormal.maxExtractPerTick, 10)

        let highFast = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPxPerSec: 3000, intensity: .high)
        XCTAssertEqual(highFast.renderWindow, 8)
        XCTAssertEqual(highFast.preloadWindow, 14)
        XCTAssertEqual(highFast.retainPages, 48)
        XCTAssertEqual(highFast.maxExtractPerTick, 16)

        // Scroll velocity calculation
        let s1 = ScrollVelocitySample(position: 100, atMs: 1000)
        let s2 = ScrollVelocitySample(position: 1000, atMs: 1250) // 900pt in 250ms = 3600 pt/s
        let (_, velocity) = AdaptivePreloadEngine.nextScrollVelocitySample(previous: s1, current: s2)
        XCTAssertEqual(velocity, 3600, accuracy: 0.01)
    }

    // MARK: - planComicWindow & selectComicExtractionBatch

    func testPlanComicWindowPriorityAndRetainPagesEviction() {
        let spreads = (0..<60).map { [$0] }
        let extracted: Set<Int> = [0, 1, 2, 29, 30, 58, 59]

        let plan = ComicLoadWindowPlanner.planComicWindow(
            ComicWindowParams(
                spreads: spreads,
                currentSpread: 30,
                prioritizedSpread: 30,
                visibleStart: 29,
                visibleEnd: 31,
                preloadWindow: 2,
                retainPages: 18,
                extracted: extracted
            )
        )

        // 29 and 30 are already extracted; 31 (visible), then 32, 28 (dist 2)
        XCTAssertEqual(plan.extract, [31, 32, 28])
        // Pages farther than retainPages (18) from page 30 are evicted in ascending order
        XCTAssertEqual(plan.release, [0, 1, 2, 58, 59])

        // Batch throttling respects maxExtractPerTick and inFlightCount
        let batch = ComicLoadWindowPlanner.selectComicExtractionBatch(
            ComicExtractionBatchParams(
                extract: [10, 11, 12, 13, 14, 15, 16, 17],
                requested: [11],
                inFlightCount: 4,
                maxExtractPerTick: 6,
                skipped: [12]
            )
        )
        XCTAssertEqual(batch.batch, [10, 13])
        XCTAssertTrue(batch.hasMore)
    }

    // MARK: - ComicFitCalculator

    func testComicFitModesZoomClampingAndScrubberMath() {
        XCTAssertEqual(ComicFitCalculator.clampManualScale(0.10), 0.45, accuracy: 0.0001)
        XCTAssertEqual(ComicFitCalculator.clampManualScale(2.50), 1.80, accuracy: 0.0001)
        XCTAssertEqual(ComicFitCalculator.spreadSpacing(for: .webtoon), 0)
        XCTAssertEqual(ComicFitCalculator.spreadSpacing(for: .single), 28)
        XCTAssertEqual(ComicFitCalculator.spreadSpacing(for: .double), 28)

        XCTAssertTrue(ComicFitCalculator.isSnapEnabled(mangaSnapToPage: true, layout: .single, fit: .width))
        XCTAssertFalse(ComicFitCalculator.isSnapEnabled(mangaSnapToPage: true, layout: .webtoon, fit: .width))
        XCTAssertFalse(ComicFitCalculator.isSnapEnabled(mangaSnapToPage: true, layout: .single, fit: .manual))

        let viewport = CGSize(width: 1000, height: 800)
        let orig = ComicFitCalculator.displaySize(
            naturalWidth: 600,
            naturalHeight: 900,
            fit: .original,
            layout: .single,
            isDoubleSpread: false,
            viewportSize: viewport,
            manualScale: 1.0
        )
        XCTAssertEqual(orig.width, 600, accuracy: 0.1)
        XCTAssertEqual(orig.height, 900, accuracy: 0.1)

        // RTL scrubber mapping
        XCTAssertEqual(ComicFitCalculator.scrubberPageIndex(ratio: 0.0, pageCount: 10, rtl: false), 0)
        XCTAssertEqual(ComicFitCalculator.scrubberPageIndex(ratio: 1.0, pageCount: 10, rtl: false), 9)
        XCTAssertEqual(ComicFitCalculator.scrubberPageIndex(ratio: 0.0, pageCount: 10, rtl: true), 9)
        XCTAssertEqual(ComicFitCalculator.scrubberPageIndex(ratio: 1.0, pageCount: 10, rtl: true), 0)
    }

    // MARK: - ThumbnailCacheActor 48-Entry Farthest-Page Eviction

    func testThumbDimensionsAnd48EntryFarthestPageEviction() async throws {
        // Aspect-preserving downscale without upscaling
        let portrait = ThumbnailCacheActor.thumbDimensions(naturalWidth: 800, naturalHeight: 1200)
        XCTAssertEqual(portrait.width, 147)
        XCTAssertEqual(portrait.height, 220)

        let landscape = ThumbnailCacheActor.thumbDimensions(naturalWidth: 1600, naturalHeight: 800)
        XCTAssertEqual(landscape.width, 160)
        XCTAssertEqual(landscape.height, 80)

        let small = ThumbnailCacheActor.thumbDimensions(naturalWidth: 80, naturalHeight: 100)
        XCTAssertEqual(small.width, 80)
        XCTAssertEqual(small.height, 100)

        // Create a tiny 4x4 CGImage for eviction testing
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: 4,
            height: 4,
            bitsPerComponent: 8,
            bytesPerRow: 16,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let stubImage = ctx.makeImage() else {
            XCTFail("Failed to allocate stub CGImage")
            return
        }

        let cache = ThumbnailCacheActor { _ in nil }
        for page in 0..<48 {
            await cache.insertForTesting(stubImage, at: page)
        }
        let countAtCap = await cache.cachedCount
        XCTAssertEqual(countAtCap, 48)

        // Inserting page 100 must evict page 0 (farthest from 100: distance 100)
        await cache.insertForTesting(stubImage, at: 100)
        let countAfterEvict = await cache.cachedCount
        let indicesAfterEvict = await cache.cachedIndices
        XCTAssertEqual(countAfterEvict, 48)
        XCTAssertTrue(indicesAfterEvict.contains(100))
        XCTAssertFalse(indicesAfterEvict.contains(0))

        // Inserting page 1 must evict page 100 (farthest from 1: distance 99)
        await cache.insertForTesting(stubImage, at: 1)
        let indicesAfterSecondEvict = await cache.cachedIndices
        XCTAssertEqual(indicesAfterSecondEvict.count, 48)
        XCTAssertTrue(indicesAfterSecondEvict.contains(1))
        XCTAssertFalse(indicesAfterSecondEvict.contains(100))
    }
}
