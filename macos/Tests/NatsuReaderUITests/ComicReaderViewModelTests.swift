import CoreGraphics
import Foundation
import ImageIO
@testable import NatsuCore
@testable import NatsuReaderUI
import UniformTypeIdentifiers
import XCTest
import ZIPFoundation

@MainActor
final class ComicReaderViewModelTests: XCTestCase {
    private func makeZipData(pageSpecs: [(width: Int, height: Int)]) throws -> Data {
        guard let archive = Archive(accessMode: .create) else {
            throw NSError(domain: "ComicUITest", code: 1)
        }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        for (idx, spec) in pageSpecs.enumerated() {
            guard let ctx = CGContext(
                data: nil,
                width: spec.width,
                height: spec.height,
                bitsPerComponent: 8,
                bytesPerRow: spec.width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ), let img = ctx.makeImage() else {
                throw NSError(domain: "ComicUITest", code: 2)
            }
            let out = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else {
                throw NSError(domain: "ComicUITest", code: 3)
            }
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
            let data = out as Data
            let name = String(format: "page_%02d.png", idx + 1)
            try archive.addEntry(with: name, type: .file, uncompressedSize: Int64(data.count)) { position, size in
                data.subdata(in: Int(position)..<Int(position) + size)
            }
        }
        return archive.data ?? Data()
    }

    func testLayoutsRTLZoomNightFiltersAndScrubberNavigation() async throws {
        let specs = Array(repeating: (width: 60, height: 90), count: 8)
        let zipData = try makeZipData(pageSpecs: specs)
        let engine = try ArchivePageEngine(zipData: zipData, format: .cbz)

        let vm = ComicReaderViewModel()
        var prefs = ReaderPreferences(
            comicFit: .manual,
            comicLayout: .double,
            readingDirection: .rtl,
            comicCoverSolo: true,
            mangaSnapToPage: true,
            comicNightFilter: .sepia,
            preloadIntensity: .balanced
        )
        vm.applyPreferences(prefs, preserveAnchor: false)
        await vm.attach(engine: engine)

        // Double layout with coverSolo = true: [0], [1, 2], [3, 4], [5, 6], [7]
        XCTAssertEqual(vm.spreads.map(\.pages), [[0], [1, 2], [3, 4], [5, 6], [7]])
        XCTAssertEqual(vm.spreads[1].orderedPages(rtl: true), [2, 1])

        // Manual zoom clamped between 45% and 180%
        vm.setManualScale(0.20)
        XCTAssertEqual(vm.manualScale, 0.45, accuracy: 0.0001)
        vm.setManualScale(2.50)
        XCTAssertEqual(vm.manualScale, 1.80, accuracy: 0.0001)

        // Scrubber seek jumps to target spread ID
        vm.seekToPage(4)
        XCTAssertEqual(vm.currentPageIndex, 4)
        XCTAssertEqual(vm.currentSpreadIndex, 2)
        XCTAssertEqual(vm.lastRestoredSpreadID, 3) // spread [3, 4] has id 3

        // Switch to webtoon layout: 8 spreads, spacing 0
        prefs.comicLayout = .webtoon
        prefs.comicNightFilter = .invert
        vm.applyPreferences(prefs, preserveAnchor: true)
        XCTAssertEqual(vm.spreads.count, 8)
        XCTAssertEqual(vm.currentPageIndex, 4)
        XCTAssertEqual(vm.lastRestoredSpreadID, 4)
        XCTAssertEqual(ComicFitCalculator.spreadSpacing(for: vm.layout), 0)

        // Switch to single layout
        prefs.comicLayout = .single
        prefs.comicNightFilter = .dim
        vm.applyPreferences(prefs, preserveAnchor: true)
        XCTAssertEqual(vm.spreads.count, 8)
        XCTAssertEqual(vm.currentPageIndex, 4)

        await vm.dispose()
    }

    func testResizeAndSidebarTogglePreserveActiveSpread() async throws {
        // Page 2 is a landscape wide page (160x80)
        let specs = [
            (60, 90),
            (60, 90),
            (160, 80),
            (60, 90),
            (60, 90),
            (60, 90)
        ]
        let zipData = try makeZipData(pageSpecs: specs)
        let engine = try ArchivePageEngine(zipData: zipData, format: .cbz)

        let vm = ComicReaderViewModel()
        let prefs = ReaderPreferences(
            comicFit: .width,
            comicLayout: .double,
            readingDirection: .ltr,
            comicCoverSolo: true
        )
        vm.applyPreferences(prefs, preserveAnchor: false)
        await vm.attach(engine: engine)

        // Navigate to page 4 (initially spread [3, 4] with id 3)
        vm.seekToPage(4)
        XCTAssertEqual(vm.currentPageIndex, 4)
        XCTAssertEqual(vm.lastRestoredSpreadID, 3)

        // Simulate toggling the Liquid Glass sidebar (width narrows from 1200 to 940)
        let beforeSidebar = ComicScrollGeometry(
            contentOffsetY: 1400,
            contentHeight: 4000,
            containerWidth: 1200,
            containerHeight: 800
        )
        let afterSidebar = ComicScrollGeometry(
            contentOffsetY: 1400,
            contentHeight: 3400,
            containerWidth: 940,
            containerHeight: 800
        )
        vm.handleScrollGeometryChange(oldGeometry: beforeSidebar, newGeometry: afterSidebar, timestampMs: 1000)

        XCTAssertEqual(vm.currentPageIndex, 4)
        XCTAssertEqual(vm.lastRestoredSpreadID, 3)
        XCTAssertEqual(vm.viewportSize.width, 940, accuracy: 0.1)

        // Simulate fast scroll > 1800 pt/s switching to fast preload profile
        vm.handleScrollGeometryChange(oldGeometry: afterSidebar, newGeometry: afterSidebar, timestampMs: 1000)
        let afterFastScroll = ComicScrollGeometry(
            contentOffsetY: 2000,
            contentHeight: 3400,
            containerWidth: 940,
            containerHeight: 800
        )
        vm.handleScrollGeometryChange(oldGeometry: afterSidebar, newGeometry: afterFastScroll, timestampMs: 1200)
        // 600pt in 200ms = 3000 pt/s >= 1800 pt/s
        XCTAssertGreaterThanOrEqual(vm.lastVelocityPtPerSec, AdaptivePreloadEngine.fastScrollVelocityThreshold)
        XCTAssertEqual(vm.preloadProfile.retainPages, 36)

        // Dynamic wide-page registration realigns spreads while preserving active pageIndex
        vm.seekToPage(3)
        let decodedWide = try await engine.extractPage(at: 2)
        vm.registerWidePageIfNeeded(decodedWide)
        XCTAssertTrue(vm.widePages.contains(2))
        XCTAssertEqual(vm.spreads.map(\.pages), [[0], [1], [2], [3, 4], [5]])
        XCTAssertEqual(vm.currentPageIndex, 3)
        XCTAssertEqual(vm.lastRestoredSpreadID, 3)

        await vm.dispose()
    }
}
