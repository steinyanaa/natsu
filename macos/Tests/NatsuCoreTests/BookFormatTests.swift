import XCTest
@testable import NatsuCore

final class BookFormatTests: XCTestCase {
    func testSupportedExtensionsMatchNineRequiredFormats() {
        let expected = ["epub", "txt", "mobi", "azw3", "pdf", "cbz", "zip", "cbr", "rar"]
        XCTAssertEqual(BookFormat.supportedExtensions, expected)
        XCTAssertEqual(BookFormat.allCases.count, 9)
    }

    func testFormatDetectionFromPathIsCaseInsensitive() {
        XCTAssertEqual(BookFormat.from(path: "/Books/Volume_01.EPUB"), .epub)
        XCTAssertEqual(BookFormat.from(path: "/Books/novel.txt"), .txt)
        XCTAssertEqual(BookFormat.from(path: "/Books/kindle.MOBI"), .mobi)
        XCTAssertEqual(BookFormat.from(path: "/Books/kindle.azw3"), .azw3)
        XCTAssertEqual(BookFormat.from(path: "/Books/manual.PDF"), .pdf)
        XCTAssertEqual(BookFormat.from(path: "/Books/manga.cbz"), .cbz)
        XCTAssertEqual(BookFormat.from(path: "/Books/archive.zip"), .zip)
        XCTAssertEqual(BookFormat.from(path: "/Books/manga.CBR"), .cbr)
        XCTAssertEqual(BookFormat.from(path: "/Books/archive.rar"), .rar)
        XCTAssertNil(BookFormat.from(path: "/Books/notes.docx"))
    }

    func testGenericFormatsUseAlternateHandlerRank() {
        XCTAssertEqual(BookFormat.txt.handlerRank, .alternate)
        XCTAssertEqual(BookFormat.pdf.handlerRank, .alternate)
        XCTAssertEqual(BookFormat.zip.handlerRank, .alternate)
        XCTAssertEqual(BookFormat.txt.utTypeIdentifier, "public.plain-text")
        XCTAssertEqual(BookFormat.pdf.utTypeIdentifier, "com.adobe.pdf")
        XCTAssertEqual(BookFormat.zip.utTypeIdentifier, "public.zip-archive")
    }

    func testTitleFromFileAndSanitizeFileName() {
        XCTAssertEqual(BookFormat.titleFromFile("/tmp/my_light-novel.epub"), "my light novel")
        XCTAssertEqual(BookFormat.sanitizeFileName("A:B/C*D?   E"), "A B C D E")
    }

    func testTitleFromURL() {
        let url = URL(string: "https://example.com/books/Summer%20Story_01.epub")!
        XCTAssertEqual(BookFormat.titleFromURL(url), "Summer Story 01")
        XCTAssertEqual(BookFormat.from(url: url), .epub)
    }
}
