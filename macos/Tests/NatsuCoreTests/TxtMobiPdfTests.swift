import Foundation
@testable import NatsuCore
import XCTest

final class TxtMobiPdfTests: XCTestCase {
    // MARK: - TxtDocumentParser Tests

    func testTxtBomAndGb18030Fallback() {
        // UTF-8 BOM
        let utf8Bom = Data([0xEF, 0xBB, 0xBF, 0x68, 0x69])
        XCTAssertEqual(TxtDocumentParser.decodeText(utf8Bom), "hi")

        // UTF-16LE BOM: "Hi"
        let utf16le = Data([0xFF, 0xFE, 0x48, 0x00, 0x69, 0x00])
        XCTAssertEqual(TxtDocumentParser.decodeText(utf16le), "Hi")

        // UTF-16BE BOM: "Hi"
        let utf16be = Data([0xFE, 0xFF, 0x00, 0x48, 0x00, 0x69])
        XCTAssertEqual(TxtDocumentParser.decodeText(utf16be), "Hi")

        // GB18030 without BOM: "你好" (C4 E3 BA C3)
        let gbBytes = Data([0xC4, 0xE3, 0xBA, 0xC3])
        XCTAssertEqual(TxtDocumentParser.decodeText(gbBytes), "你好")
    }

    func testTxtChapterSplittingAndHtmlEscaping() {
        let raw = "第一章 开始\n正文<one>\n正文&two\n\n第二章 结束\n最后一段"
        let doc = TxtDocumentParser.parse(data: Data(raw.utf8), title: "Novel")
        XCTAssertEqual(doc.chapters.count, 2)
        XCTAssertEqual(doc.chapters[0].title, "第一章 开始")
        XCTAssertEqual(doc.chapters[0].html, "<p>正文&lt;one&gt;<br />正文&amp;two</p>")
        XCTAssertEqual(doc.chapters[1].title, "第二章 结束")
        XCTAssertEqual(doc.toc.map(\.label), ["第一章 开始", "第二章 结束"])
    }

    // MARK: - MobiDocumentParser Tests

    func testMobiSanitizerPreservesRubyAndStripsScripts() {
        let html = """
        <p onclick="bad()"><ruby>夏<rp>(</rp><rt>なつ</rt><rp>)</rp></ruby></p>
        <script>alert(1)</script>
        <iframe src="https://evil.example"></iframe>
        <a href="javascript:alert(1)" title="ok">link</a>
        """
        let cleaned = MobiDocumentParser.sanitizeHtml(html)
        XCTAssertTrue(cleaned.contains("<ruby>夏<rp>(</rp><rt>なつ</rt><rp>)</rp></ruby>"))
        XCTAssertFalse(cleaned.contains("<script"))
        XCTAssertFalse(cleaned.contains("<iframe"))
        XCTAssertFalse(cleaned.contains("onclick"))
        XCTAssertFalse(cleaned.contains("javascript:"))
        XCTAssertTrue(cleaned.contains(#"title="ok""#))
    }

    func testMobiBinaryKf8ParsingViaCLibMobi() throws {
        let htmlPayload = "<p><ruby>東京<rp>(</rp><rt>とうきょう</rt><rp>)</rp></ruby></p><script>x()</script><mbp:pagebreak/><p>Chapter Two</p>"
        let mobiData = makeMinimalMobiBuffer(title: "Test AZW3", html: htmlPayload, formatVersion: 8)
        let parsed = try MobiDocumentParser.parse(data: mobiData, fallbackTitle: "Fallback", formatHint: .azw3)

        XCTAssertEqual(parsed.format, .azw3)
        XCTAssertEqual(parsed.title, "Test AZW3")
        XCTAssertEqual(parsed.chapters.count, 2)
        XCTAssertTrue(parsed.chapters[0].html.contains("<ruby>東京<rp>(</rp><rt>とうきょう</rt><rp>)</rp></ruby>"))
        XCTAssertFalse(parsed.chapters[0].html.contains("<script"))
        XCTAssertTrue(parsed.chapters[1].plainText.contains("Chapter Two"))
    }

    // MARK: - PdfFitCalculator Tests

    func testPdfFitModesAndProgress() {
        let page = CGSize(width: 600, height: 800)
        let container = CGSize(width: 1036, height: 828) // availW = 1000, availH = 800

        XCTAssertEqual(
            PdfFitCalculator.computeScale(fit: .width, pageSize: page, containerSize: container, manualScale: 1.5),
            1000.0 / 600.0,
            accuracy: 0.001
        )
        XCTAssertEqual(
            PdfFitCalculator.computeScale(fit: .height, pageSize: page, containerSize: container, manualScale: 1.5),
            1.0,
            accuracy: 0.001
        )
        XCTAssertEqual(
            PdfFitCalculator.computeScale(fit: .page, pageSize: page, containerSize: container, manualScale: 1.5),
            1.0,
            accuracy: 0.001
        )
        XCTAssertEqual(
            PdfFitCalculator.computeScale(fit: .original, pageSize: page, containerSize: container, manualScale: 1.5),
            1.0,
            accuracy: 0.001
        )
        XCTAssertEqual(
            PdfFitCalculator.computeScale(fit: .manual, pageSize: page, containerSize: container, manualScale: 1.5),
            1.5,
            accuracy: 0.001
        )

        let progress = PdfFitCalculator.progress(
            pageIndex: 4,
            pageCount: 10,
            pageOffset: 120,
            scrollOffset: 4000,
            maxScrollOffset: 10000
        )
        XCTAssertEqual(progress.kind, .page)
        XCTAssertEqual(progress.pageIndex, 4)
        XCTAssertEqual(progress.pageOffset, 120)
        XCTAssertEqual(progress.percent, 0.4, accuracy: 0.001)
    }

    // MARK: - Helper to build a valid PalmDB + MOBI/KF8 binary fixture

    private func makeMinimalMobiBuffer(title: String, html: String, formatVersion: UInt32) -> Data {
        var pdb = Data(repeating: 0, count: 78)
        let titleBytes = Array(title.utf8.prefix(31))
        pdb.replaceSubrange(0..<titleBytes.count, with: titleBytes)
        pdb.replaceSubrange(60..<68, with: Array("BOOKMOBI".utf8))
        // 2 records: header + 1 text record
        pdb[76] = 0
        pdb[77] = 2

        let record0Offset: UInt32 = 78 + 16
        var headerRec = Data(repeating: 0, count: 248)
        // PalmDOC header: compression = 1 (none), text_record_count = 1, encryption = 0
        headerRec[0] = 0; headerRec[1] = 1
        headerRec[8] = 0; headerRec[9] = 1
        // MOBI header at offset 16
        headerRec.replaceSubrange(16..<20, with: Array("MOBI".utf8))
        writeBE32(232, into: &headerRec, at: 20)
        writeBE32(65001, into: &headerRec, at: 28)
        writeBE32(formatVersion, into: &headerRec, at: 36)

        let textRec = Data(html.utf8)
        let record1Offset: UInt32 = record0Offset + UInt32(headerRec.count)

        var recordTable = Data(repeating: 0, count: 16)
        writeBE32(record0Offset, into: &recordTable, at: 0)
        writeBE32(record1Offset, into: &recordTable, at: 8)

        var out = Data()
        out.append(pdb)
        out.append(recordTable)
        out.append(headerRec)
        out.append(textRec)
        return out
    }

    private func writeBE32(_ value: UInt32, into data: inout Data, at offset: Int) {
        data[offset] = UInt8((value >> 24) & 0xFF)
        data[offset + 1] = UInt8((value >> 16) & 0xFF)
        data[offset + 2] = UInt8((value >> 8) & 0xFF)
        data[offset + 3] = UInt8(value & 0xFF)
    }
}
