import Foundation
@testable import NatsuCore
import XCTest
import ZIPFoundation

final class EpubArchiveAndMangaTests: XCTestCase {
    private func buildZipData(entries: [String: Data]) throws -> Data {
        guard let archive = Archive(accessMode: .create) else {
            XCTFail("Failed to create in-memory ZIP archive")
            return Data()
        }
        for (path, data) in entries {
            try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count), provider: { position, size in
                data.subdata(in: Int(position)..<Int(position) + size)
            })
        }
        return archive.data ?? Data()
    }

    func testEpub3NavParsingLazyStreamingAndUnmountedFootnoteResolution() throws {
        let container = """
        <?xml version="1.0"?>
        <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
          <rootfiles>
            <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
          </rootfiles>
        </container>
        """
        let opf = """
        <?xml version="1.0" encoding="utf-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:title>夏の日記</dc:title>
            <dc:creator>山田太郎</dc:creator>
          </metadata>
          <manifest>
            <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
            <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
            <item id="notes" href="notes.xhtml" media-type="application/xhtml+xml"/>
            <item id="img1" href="images/pic.png" media-type="image/png"/>
          </manifest>
          <spine>
            <itemref idref="ch1"/>
            <itemref idref="notes"/>
          </spine>
        </package>
        """
        let nav = """
        <html><body><nav epub:type="toc"><ol>
          <li><a href="ch1.xhtml">第一章</a></li>
          <li><a href="notes.xhtml">注釈</a></li>
        </ol></nav></body></html>
        """
        let ch1 = """
        <html class="vrtl"><body>
          <p><ruby>漢字<rt>かんじ</rt></ruby><a epub:type="noteref" href="notes.xhtml#fn1">[1]</a></p>
          <img src="images/pic.png"/>
        </body></html>
        """
        let notes = """
        <html><body>
          <aside id="fn1" epub:type="footnote"><p>Unmounted footnote content.</p></aside>
        </body></html>
        """
        let fakePng = Data([0x89, 0x50, 0x4E, 0x47])

        let zipData = try buildZipData(entries: [
            "META-INF/container.xml": Data(container.utf8),
            "OEBPS/content.opf": Data(opf.utf8),
            "OEBPS/nav.xhtml": Data(nav.utf8),
            "OEBPS/ch1.xhtml": Data(ch1.utf8),
            "OEBPS/notes.xhtml": Data(notes.utf8),
            "OEBPS/images/pic.png": fakePng
        ])

        let parser = try EpubArchiveParser(data: zipData, bookId: "testbook")
        let index = try parser.buildIndex()
        XCTAssertEqual(index.title, "夏の日記")
        XCTAssertEqual(index.author, "山田太郎")
        XCTAssertEqual(index.toc.map(\.label), ["第一章", "注釈"])
        XCTAssertEqual(index.chapters.count, 2)
        XCTAssertEqual(index.chapters[0].layout, .vertical)

        // Stream image on demand via readAsset
        let asset = try parser.readAsset(at: "OEBPS/images/pic.png")
        XCTAssertEqual(asset.data, fakePng)
        XCTAssertEqual(asset.mimeType, "image/png")

        // Verify chapter HTML rewrites img src to natsu-book:// and preserves <ruby>
        let loadedCh1 = try parser.loadChapter(at: 0)
        XCTAssertTrue(loadedCh1.html.contains("natsu-book://testbook/OEBPS/images/pic.png"))
        XCTAssertTrue(loadedCh1.html.contains("<ruby>漢字<rt>かんじ</rt></ruby>"))

        // Resolve footnote from unmounted chapter
        let noteHtml = parser.resolveFootnote(targetId: "epub-chapter-OEBPS_2Fnotes.xhtml__fn1")
        XCTAssertEqual(noteHtml, "<p>Unmounted footnote content.</p>")
    }

    func testMangaEpubThresholdSpreadsAndLazyRadius() {
        // 7 of 10 fixed/vertical => 70% => manga EPUB
        let layouts70: [ChapterLayout] = Array(repeating: .fixed, count: 7) + Array(repeating: .reflow, count: 3)
        XCTAssertTrue(MangaEpubLayoutEngine.isMangaEpub(format: .epub, layouts: layouts70))
        XCTAssertEqual(MangaEpubLayoutEngine.effectiveReaderMode(isMangaEpub: true, preferred: .paged), .scroll)
        XCTAssertFalse(MangaEpubLayoutEngine.effectiveReadingFocus(isMangaEpub: true, preferred: true))

        // 6 of 10 => 60% => normal reflow EPUB
        let layouts60: [ChapterLayout] = Array(repeating: .fixed, count: 6) + Array(repeating: .reflow, count: 4)
        XCTAssertFalse(MangaEpubLayoutEngine.isMangaEpub(format: .epub, layouts: layouts60))
        XCTAssertEqual(MangaEpubLayoutEngine.effectiveReaderMode(isMangaEpub: false, preferred: .paged), .paged)

        // Cover-solo spreads: [0], [1, 2], [3, 4], [5]
        let sixFixed: [ChapterLayout] = Array(repeating: .fixed, count: 6)
        XCTAssertEqual(
            MangaEpubLayoutEngine.computeChapterSpreads(layouts: sixFixed, layout: .double, coverSolo: true),
            [[0], [1, 2], [3, 4], [5]]
        )
        XCTAssertEqual(
            MangaEpubLayoutEngine.computeChapterSpreads(layouts: sixFixed, layout: .double, coverSolo: false),
            [[0, 1], [2, 3], [4, 5]]
        )

        // Lazy radius = 2 and image prefetch window = lazyRadius + 2 (radius 4)
        let spreads = MangaEpubLayoutEngine.computeChapterSpreads(layouts: Array(repeating: .fixed, count: 12), layout: .double, coverSolo: true)
        let mounted = MangaEpubLayoutEngine.mountedChapterIndices(
            isEpub: true,
            activeChapterIndex: 5,
            totalChapters: 12,
            spreads: spreads,
            lazyRadius: 2
        )
        // active = 5, radius 2 covers 3...7; spreads [3,4], [5,6], [7,8] => 8 is co-mounted with 7!
        XCTAssertEqual(mounted, Set([3, 4, 5, 6, 7, 8]))

        let prefetch = MangaEpubLayoutEngine.imagePrefetchWindow(activeChapterIndex: 5, totalChapters: 12, lazyRadius: 2)
        XCTAssertEqual(prefetch, 1...9)
    }
}
