import CoreGraphics
import Foundation
import ImageIO
@testable import NatsuCore
import UniformTypeIdentifiers
import XCTest
import ZIPFoundation

final class ComicArchiveIntegrationTests: XCTestCase {
    // MARK: - Synthetic Archive Builders

    private func makePNGData(width: Int, height: Int) throws -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImage = ctx.makeImage() else {
            throw NSError(domain: "ComicTest", code: 1)
        }
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(domain: "ComicTest", code: 2)
        }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "ComicTest", code: 3)
        }
        return mutableData as Data
    }

    private func writeZipArchive(entries: [(String, Data)], ext: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("natsu-test-\(UUID().uuidString).\(ext)")
        guard let archive = Archive(url: url, accessMode: .create) else {
            throw NSError(domain: "ComicTest", code: 4)
        }
        for (path, data) in entries {
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count)) { position, size in
                data.subdata(in: Int(position)..<Int(position) + size)
            }
        }
        return url
    }

    private func appendLE16(_ data: inout Data, _ value: UInt16) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }

    private func appendLE32(_ data: inout Data, _ value: UInt32) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }

    private func appendVInt(_ data: inout Data, _ value: UInt64) {
        var v = value
        while true {
            var byte = UInt8(v & 0x7F)
            v >>= 7
            if v != 0 {
                byte |= 0x80
            }
            data.append(byte)
            if v == 0 { break }
        }
    }

    /// Writes a spec-compliant stored RAR4 archive (`Rar!\x1a\x07\x00`) for file-backed `CLibUnrar` testing.
    private func writeRar4Archive(entries: [(String, Data)], ext: String) throws -> URL {
        var out = Data([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x00])

        // Main archive header (0x73, size 13)
        appendLE16(&out, 0)
        out.append(0x73)
        appendLE16(&out, 0)
        appendLE16(&out, 13)
        out.append(Data(repeating: 0, count: 6))

        for (name, payload) in entries {
            let nameBytes = Data(name.utf8)
            let headSize = UInt16(32 + nameBytes.count)
            appendLE16(&out, 0) // CRC placeholder
            out.append(0x74)    // File header
            appendLE16(&out, 0x8000) // LONG_BLOCK
            appendLE16(&out, headSize)
            appendLE32(&out, UInt32(payload.count)) // packed
            appendLE32(&out, UInt32(payload.count)) // unpacked
            out.append(0) // host OS
            appendLE32(&out, 0) // file CRC
            appendLE32(&out, 0) // file time
            out.append(29) // unpVer
            out.append(0x30) // method = stored
            appendLE16(&out, UInt16(nameBytes.count))
            appendLE32(&out, 0) // attrs
            out.append(nameBytes)
            out.append(payload)
        }

        // End of archive header (0x7B, size 7)
        appendLE16(&out, 0)
        out.append(0x7B)
        appendLE16(&out, 0)
        appendLE16(&out, 7)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("natsu-test-\(UUID().uuidString).\(ext)")
        try out.write(to: url)
        return url
    }

    /// Writes a spec-compliant stored RAR5 archive (`Rar!\x1a\x07\x01\x00`) for file-backed `CLibUnrar` testing.
    private func writeRar5Archive(entries: [(String, Data)], ext: String) throws -> URL {
        var out = Data([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x01, 0x00])

        // Main archive header (type 1)
        var mainHdr = Data()
        appendVInt(&mainHdr, 1) // type = main
        appendVInt(&mainHdr, 0) // flags
        appendVInt(&mainHdr, 0) // archive flags
        appendLE32(&out, 0)
        appendVInt(&out, UInt64(mainHdr.count))
        out.append(mainHdr)

        for (name, payload) in entries {
            let nameBytes = Data(name.utf8)
            var fileHdr = Data()
            appendVInt(&fileHdr, 2) // type = file
            appendVInt(&fileHdr, 0x0002) // header flags = HAS_DATA
            appendVInt(&fileHdr, UInt64(payload.count)) // data area size
            appendVInt(&fileHdr, 0) // file flags (regular file)
            appendVInt(&fileHdr, UInt64(payload.count)) // unpacked size
            appendVInt(&fileHdr, 0) // attributes
            appendVInt(&fileHdr, 0) // compression info (method 0 = stored)
            appendVInt(&fileHdr, 0) // host OS
            appendVInt(&fileHdr, UInt64(nameBytes.count))
            fileHdr.append(nameBytes)

            appendLE32(&out, 0) // CRC32
            appendVInt(&out, UInt64(fileHdr.count))
            out.append(fileHdr)
            out.append(payload)
        }

        // End of archive header (type 5)
        var endHdr = Data()
        appendVInt(&endHdr, 5)
        appendVInt(&endHdr, 0)
        appendVInt(&endHdr, 0)
        appendLE32(&out, 0)
        appendVInt(&out, UInt64(endHdr.count))
        out.append(endHdr)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("natsu-test-\(UUID().uuidString).\(ext)")
        try out.write(to: url)
        return url
    }

    // MARK: - Integration Tests

    func testCbzZipCbrRarDecodingAndCleanDisposal() async throws {
        let portraitPNG = try makePNGData(width: 60, height: 90)
        let widePNG = try makePNGData(width: 160, height: 80)

        let entries: [(String, Data)] = [
            ("vol1/page10.png", widePNG),
            ("vol1/page2.png", portraitPNG),
            ("vol1/page1.png", portraitPNG),
            ("vol1/readme.txt", Data("ignore me".utf8))
        ]

        let urls: [(URL, BookFormat)] = [
            (try writeZipArchive(entries: entries, ext: "cbz"), .cbz),
            (try writeZipArchive(entries: entries, ext: "zip"), .zip),
            (try writeRar4Archive(entries: entries, ext: "cbr"), .cbr),
            (try writeRar5Archive(entries: entries, ext: "rar"), .rar)
        ]
        defer {
            for (url, _) in urls {
                try? FileManager.default.removeItem(at: url)
            }
        }

        for (url, format) in urls {
            let engine = try ArchivePageEngine(fileURL: url, format: format)
            let count = await engine.pageCount
            let names = await engine.pageEntries.map(\.name)
            XCTAssertEqual(count, 3, "Expected 3 image pages for \(format.rawValue)")
            XCTAssertEqual(names, ["vol1/page1.png", "vol1/page2.png", "vol1/page10.png"])

            // Concurrent deduplicated decode for page 0
            async let p0a = engine.extractPage(at: 0)
            async let p0b = engine.extractPage(at: 0)
            let (firstA, firstB) = try await (p0a, p0b)
            XCTAssertEqual(firstA.naturalWidth, 60)
            XCTAssertEqual(firstA.naturalHeight, 90)
            XCTAssertFalse(firstA.isWidePage)
            XCTAssertEqual(firstB.naturalWidth, 60)

            // Landscape wide page at index 2
            let wide = try await engine.extractPage(at: 2)
            XCTAssertEqual(wide.naturalWidth, 160)
            XCTAssertEqual(wide.naturalHeight, 80)
            XCTAssertTrue(wide.isWidePage)

            // Independent ThumbnailCacheActor does not mutate full-page cache
            let thumbCache = ThumbnailCacheActor(engine: engine)
            let thumb = await thumbCache.thumbnail(at: 1)
            XCTAssertNotNil(thumb)
            let cachedPage1 = await engine.cachedPage(at: 1)
            XCTAssertNil(cachedPage1, "Thumbnail decode must stay independent of full-page cache")

            // Clean disposal
            await thumbCache.clear()
            await engine.dispose()
            let cachedAfterDispose = await engine.cachedPageCount
            XCTAssertEqual(cachedAfterDispose, 0)
        }
    }

    func testBoundedMemoryUnderRetainPagesLimits() async throws {
        let pagePNG = try makePNGData(width: 40, height: 60)
        let entries = (0..<70).map { (String(format: "page_%03d.png", $0 + 1), pagePNG) }
        let url = try writeZipArchive(entries: entries, ext: "cbz")
        defer { try? FileManager.default.removeItem(at: url) }

        let engine = try ArchivePageEngine(fileURL: url, format: .cbz)
        let spreads = ComicLayoutEngine.computeSpreads(pageCount: 70, layout: .single, coverSolo: true)
        let profile = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPxPerSec: 0, intensity: .low)
        XCTAssertEqual(profile.retainPages, 18)

        // Simulate scrolling across all 70 pages
        for spread in stride(from: 0, to: 70, by: 5) {
            let vStart = max(0, spread - profile.renderWindow)
            let vEnd = min(69, spread + profile.renderWindow)
            let (_, batch) = await engine.planWindow(
                spreads: spreads,
                currentSpread: spread,
                prioritizedSpread: spread,
                visibleStart: vStart,
                visibleEnd: vEnd,
                profile: profile
            )
            XCTAssertLessThanOrEqual(batch.batch.count, profile.maxExtractPerTick)
            for idx in batch.batch {
                _ = try await engine.extractPage(at: idx)
            }
            // Apply eviction check again after extracting batch
            _ = await engine.planWindow(
                spreads: spreads,
                currentSpread: spread,
                prioritizedSpread: spread,
                visibleStart: vStart,
                visibleEnd: vEnd,
                profile: profile
            )
            let cachedIndices = await engine.cachedPageIndices
            for cachedPage in cachedIndices {
                XCTAssertLessThanOrEqual(
                    abs(cachedPage - spread),
                    profile.retainPages,
                    "Page \(cachedPage) exceeded retainPages=\(profile.retainPages) around spread \(spread)"
                )
            }
        }

        await engine.dispose()
    }
}
