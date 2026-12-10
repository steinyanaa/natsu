import XCTest
@testable import NatsuLibraryEngine

final class CoverThumbnailActorTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("natsu-covers-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
        try super.tearDownWithError()
    }

    func testExtractsAndCaches400pxThumbnailsForEpubCbzAndPdf() async throws {
        let cacheDir = tempDir.appendingPathComponent("cache", isDirectory: true)
        let actor = CoverThumbnailActor(cacheDirectory: cacheDir, targetWidth: 400)

        let pngPayload = PortableCoverRenderingBackend.makeValidPNG(width: 800, height: 1200, seed: 7)

        // 1. Real EPUB ZIP fixture
        let epubURL = tempDir.appendingPathComponent("sample.epub")
        let containerXML = """
        <?xml version="1.0"?>
        <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
          <rootfiles>
            <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
          </rootfiles>
        </container>
        """
        let opfXML = """
        <?xml version="1.0" encoding="utf-8"?>
        <package version="3.0" xmlns="http://www.idpf.org/2007/opf">
          <manifest>
            <item id="cover-img" href="images/cover.png" media-type="image/png" properties="cover-image"/>
          </manifest>
        </package>
        """
        try Self.writeStoredZip(
            entries: [
                ("META-INF/container.xml", Data(containerXML.utf8)),
                ("OEBPS/content.opf", Data(opfXML.utf8)),
                ("OEBPS/images/cover.png", pngPayload)
            ],
            to: epubURL
        )

        let epubBook = BookRecord(
            id: "epub-1",
            hash: "v1-hash",
            title: "Fixture EPUB",
            format: .epub,
            fileName: "sample.epub",
            size: 1000
        )

        let epubFirst = try await actor.thumbnail(for: epubBook, bookFileURL: epubURL)
        XCTAssertEqual(epubFirst.source, .generated)
        XCTAssertEqual(epubFirst.width, 400)
        XCTAssertEqual(epubFirst.data.prefix(4), Data([0x89, 0x50, 0x4E, 0x47]))

        // Repeat request hits NSCache memory tier
        let epubMemory = try await actor.thumbnail(for: epubBook, bookFileURL: epubURL)
        XCTAssertEqual(epubMemory.source, .memory)
        XCTAssertEqual(epubMemory.data, epubFirst.data)

        // Clearing memory cache serves from disk cache without re-generating
        await actor.clearMemoryCache()
        let epubDisk = try await actor.thumbnail(for: epubBook, bookFileURL: epubURL)
        XCTAssertEqual(epubDisk.source, .disk)
        XCTAssertEqual(epubDisk.data, epubFirst.data)
        let gensAfterEpub = await actor.totalGenerations()
        XCTAssertEqual(gensAfterEpub, 1)

        // 2. Real CBZ ZIP fixture (natural-sorted image pages)
        let cbzURL = tempDir.appendingPathComponent("manga.cbz")
        try Self.writeStoredZip(
            entries: [
                ("page_10.png", PortableCoverRenderingBackend.makeValidPNG(width: 600, height: 900, seed: 10)),
                ("page_2.png", PortableCoverRenderingBackend.makeValidPNG(width: 600, height: 900, seed: 2)),
                ("page_1.png", pngPayload)
            ],
            to: cbzURL
        )
        let cbzBook = BookRecord(
            id: "cbz-1",
            hash: "cbz-v1",
            title: "Fixture CBZ",
            format: .cbz,
            fileName: "manga.cbz",
            size: 2000
        )
        let cbzResult = try await actor.thumbnail(for: cbzBook, bookFileURL: cbzURL)
        XCTAssertEqual(cbzResult.source, .generated)
        XCTAssertEqual(cbzResult.width, 400)

        // 3. Real PDF fixture
        let pdfURL = tempDir.appendingPathComponent("sample.pdf")
        try Self.makeMinimalPDF().write(to: pdfURL)
        let pdfBook = BookRecord(
            id: "pdf-1",
            hash: "pdf-v1",
            title: "Fixture PDF",
            format: .pdf,
            fileName: "sample.pdf",
            size: 3000
        )
        let pdfResult = try await actor.thumbnail(for: pdfBook, bookFileURL: pdfURL)
        XCTAssertEqual(pdfResult.source, .generated)
        XCTAssertEqual(pdfResult.width, 400)

        // 4. Version invalidation when book file or coverVersion changes
        var updatedEpub = epubBook
        updatedEpub.coverVersion = "v2-custom"
        let regenerated = try await actor.thumbnail(for: updatedEpub, bookFileURL: epubURL)
        XCTAssertEqual(regenerated.source, .generated)
        let totalGens = await actor.totalGenerations()
        XCTAssertEqual(totalGens, 4)

        // 5. Unsupported format fails cleanly
        let txtBook = BookRecord(id: "txt-1", hash: "t1", title: "Plain", format: .txt, fileName: "a.txt", size: 10)
        do {
            _ = try await actor.thumbnail(for: txtBook, bookFileURL: epubURL)
            XCTFail("Expected unsupportedFormat error")
        } catch let error as CoverThumbnailError {
            XCTAssertEqual(error, .unsupportedFormat(.txt))
        }
    }

    // MARK: - Fixture Builders

    /// Builds a valid uncompressed (method 0) ZIP archive for EPUB/CBZ integration tests.
    private static func writeStoredZip(entries: [(String, Data)], to url: URL) throws {
        var archive = Data()
        var centralDirectory = Data()

        for (path, payload) in entries {
            let nameData = Data(path.utf8)
            let localHeaderOffset = UInt32(archive.count)
            let size = UInt32(payload.count)

            // Local file header
            appendLE32(0x04034b50, to: &archive)
            appendLE16(20, to: &archive) // version needed
            appendLE16(0, to: &archive)  // flags
            appendLE16(0, to: &archive)  // method: stored
            appendLE16(0, to: &archive)  // mod time
            appendLE16(0, to: &archive)  // mod date
            appendLE32(0, to: &archive)  // crc32
            appendLE32(size, to: &archive)
            appendLE32(size, to: &archive)
            appendLE16(UInt16(nameData.count), to: &archive)
            appendLE16(0, to: &archive)  // extra len
            archive.append(nameData)
            archive.append(payload)

            // Central directory header
            appendLE32(0x02014b50, to: &centralDirectory)
            appendLE16(20, to: &centralDirectory) // version made by
            appendLE16(20, to: &centralDirectory) // version needed
            appendLE16(0, to: &centralDirectory)  // flags
            appendLE16(0, to: &centralDirectory)  // method: stored
            appendLE16(0, to: &centralDirectory)  // mod time
            appendLE16(0, to: &centralDirectory)  // mod date
            appendLE32(0, to: &centralDirectory)  // crc32
            appendLE32(size, to: &centralDirectory)
            appendLE32(size, to: &centralDirectory)
            appendLE16(UInt16(nameData.count), to: &centralDirectory)
            appendLE16(0, to: &centralDirectory)  // extra len
            appendLE16(0, to: &centralDirectory)  // comment len
            appendLE16(0, to: &centralDirectory)  // disk number
            appendLE16(0, to: &centralDirectory)  // internal attr
            appendLE32(0, to: &centralDirectory)  // external attr
            appendLE32(localHeaderOffset, to: &centralDirectory)
            centralDirectory.append(nameData)
        }

        let cdOffset = UInt32(archive.count)
        let cdSize = UInt32(centralDirectory.count)
        archive.append(centralDirectory)

        // End of central directory record
        appendLE32(0x06054b50, to: &archive)
        appendLE16(0, to: &archive)
        appendLE16(0, to: &archive)
        appendLE16(UInt16(entries.count), to: &archive)
        appendLE16(UInt16(entries.count), to: &archive)
        appendLE32(cdSize, to: &archive)
        appendLE32(cdOffset, to: &archive)
        appendLE16(0, to: &archive)

        try archive.write(to: url)
    }

    private static func makeMinimalPDF() -> Data {
        let pdf = """
        %PDF-1.4
        1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj
        2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj
        3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >> endobj
        xref
        0 4
        0000000000 65535 f 
        0000000009 00000 n 
        0000000058 00000 n 
        0000000115 00000 n 
        trailer << /Size 4 /Root 1 0 R >>
        startxref
        190
        %%EOF
        """
        return Data(pdf.utf8)
    }

    private static func appendLE16(_ value: UInt16, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }

    private static func appendLE32(_ value: UInt32, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }
}
