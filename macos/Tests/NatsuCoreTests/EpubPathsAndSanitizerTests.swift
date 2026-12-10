import Foundation
@testable import NatsuCore
import XCTest

final class EpubPathsAndSanitizerTests: XCTestCase {
    func testNormalizeAndResolvePaths() {
        XCTAssertEqual(EpubPaths.normalizePath("/OEBPS/ch1.xhtml"), "OEBPS/ch1.xhtml")
        XCTAssertEqual(EpubPaths.normalizePath("///a"), "a")
        XCTAssertEqual(EpubPaths.dirname("OEBPS/text/ch1.xhtml"), "OEBPS/text/")
        XCTAssertEqual(EpubPaths.dirname("ch1.xhtml"), "")
        XCTAssertEqual(
            EpubPaths.resolvePath(basePath: "OEBPS/text/ch1.xhtml", href: "../images/cover.png"),
            "OEBPS/images/cover.png"
        )
        XCTAssertEqual(
            EpubPaths.resolvePath(basePath: "OEBPS/text/ch1.xhtml", href: "ch2.xhtml#sec1"),
            "OEBPS/text/ch2.xhtml"
        )
        XCTAssertEqual(
            EpubPaths.resolvePath(basePath: "OEBPS/ch1.xhtml", href: "a%20b.xhtml"),
            "OEBPS/a b.xhtml"
        )
    }

    func testSafeArchivePathRejectsTraversalAndExternalSchemes() {
        XCTAssertEqual(
            EpubPaths.safeArchivePath(from: URL(string: "natsu-book://book1/OEBPS/images/cover.png")!),
            "OEBPS/images/cover.png"
        )
        XCTAssertNil(EpubPaths.safeArchivePath(from: URL(string: "https://example.com/a.png")!))
        XCTAssertNil(EpubPaths.safeArchivePath(from: URL(string: "file:///etc/passwd")!))
        XCTAssertNil(EpubPaths.safeArchivePath(from: URL(string: "natsu-book://book1/OEBPS/../../etc/passwd")!))
        XCTAssertNil(EpubPaths.safeArchivePath(from: URL(string: "natsu-book://book1/http://evil.example/x.png")!))
    }

    func testDomIdsAndMimeMapping() {
        XCTAssertEqual(EpubPaths.chapterDomId("OEBPS/ch1.xhtml"), "epub-chapter-OEBPS_2Fch1.xhtml")
        XCTAssertEqual(
            EpubPaths.anchorDomId(chapterPath: "OEBPS/ch1.xhtml", anchorId: "sec1"),
            "epub-chapter-OEBPS_2Fch1.xhtml__sec1"
        )
        XCTAssertEqual(EpubPaths.mimeFromPath("a/b/cover.JPG"), "image/jpeg")
        XCTAssertEqual(EpubPaths.mimeFromPath("x.svg"), "image/svg+xml")
        XCTAssertEqual(EpubPaths.mimeFromPath("font.woff2"), "font/woff2")
        XCTAssertEqual(EpubPaths.mimeFromPath("x.xyz"), "application/octet-stream")
    }

    func testSanitizeReaderHtmlSourceRemovesActiveNodesAndEventHandlers() {
        let raw = """
        <html>
          <head>
            <meta http-equiv="refresh" content="0;url=https://example.com">
            <script>alert(1)</script>
            <style>@import url("https://example.com/remote.css"); p { color: red; }</style>
          </head>
          <body>
            <p onclick="evil()">before</p>
            <form><p>inside form</p><input value="x"><button>send</button></form>
            <iframe src="https://example.com"></iframe>
            <object data="a.swf"></object>
            <embed src="movie.swf">
            <p>after</p>
          </body>
        </html>
        """
        let sanitized = EpubSanitizer.sanitizeReaderHtmlSource(raw)
        XCTAssertTrue(sanitized.contains("before"))
        XCTAssertTrue(sanitized.contains("<p>inside form</p>"))
        XCTAssertTrue(sanitized.contains("<p>after</p>"))
        XCTAssertFalse(sanitized.contains("<script"))
        XCTAssertFalse(sanitized.contains("<iframe"))
        XCTAssertFalse(sanitized.contains("<object"))
        XCTAssertFalse(sanitized.contains("<embed"))
        XCTAssertFalse(sanitized.contains("<input"))
        XCTAssertFalse(sanitized.contains("<button"))
        XCTAssertFalse(sanitized.contains("onclick"))
        XCTAssertFalse(sanitized.contains("@import"))
        XCTAssertTrue(sanitized.contains("p { color: red; }"))
    }

    func testExtractFontFamilyNamesAndScopeCss() {
        let css = """
        @font-face {
          font-family: "Noto Serif CJK JP";
          src: url("../fonts/noto.woff2");
        }
        body.chapter p { line-height: 1.8; }
        """
        XCTAssertEqual(EpubSanitizer.extractFontFamilyNames(from: css), ["Noto Serif CJK JP"])

        let rewritten = EpubSanitizer.rewriteReaderCssUrls(
            css,
            basePath: "OEBPS/styles/main.css",
            bookId: "b1",
            availablePaths: ["OEBPS/fonts/noto.woff2"]
        )
        XCTAssertTrue(rewritten.contains(#"url("natsu-book://b1/OEBPS/fonts/noto.woff2")"#))

        let scoped = EpubSanitizer.scopeCss(rewritten, scopeSelector: "#ch1 .epub-chapter-body")
        XCTAssertTrue(scoped.contains("@font-face"))
        XCTAssertTrue(scoped.contains("#ch1 .epub-chapter-body.chapter p"))
    }

    func testDetectChapterLayout() {
        XCTAssertEqual(
            EpubSanitizer.detectChapterLayout(
                htmlClass: "",
                bodyClass: "",
                htmlStyle: "",
                bodyStyle: "",
                bodyHtml: "<p>hi</p>",
                viewport: ChapterViewport(width: 1200, height: 1800),
                spineProperties: ""
            ),
            .fixed
        )
        XCTAssertEqual(
            EpubSanitizer.detectChapterLayout(
                htmlClass: "",
                bodyClass: "duokan-image-single",
                htmlStyle: "",
                bodyStyle: "",
                bodyHtml: "<img src='p1.jpg'/>",
                viewport: nil,
                spineProperties: ""
            ),
            .fixed
        )
        XCTAssertEqual(
            EpubSanitizer.detectChapterLayout(
                htmlClass: "",
                bodyClass: "",
                htmlStyle: "",
                bodyStyle: "",
                bodyHtml: "<svg viewBox=\"0 0 800 1200\"><image href=\"p1.jpg\"/></svg>",
                viewport: nil,
                spineProperties: ""
            ),
            .fixed
        )
        XCTAssertEqual(
            EpubSanitizer.detectChapterLayout(
                htmlClass: "vrtl",
                bodyClass: "",
                htmlStyle: "",
                bodyStyle: "",
                bodyHtml: "<p>縦書き</p>",
                viewport: nil,
                spineProperties: ""
            ),
            .vertical
        )
        XCTAssertEqual(
            EpubSanitizer.detectChapterLayout(
                htmlClass: "",
                bodyClass: "",
                htmlStyle: "",
                bodyStyle: "writing-mode: vertical-rl;",
                bodyHtml: "<p>縦書き</p>",
                viewport: nil,
                spineProperties: ""
            ),
            .vertical
        )
        XCTAssertEqual(
            EpubSanitizer.detectChapterLayout(
                htmlClass: "",
                bodyClass: "",
                htmlStyle: "",
                bodyStyle: "",
                bodyHtml: "<p>Normal reflow text</p>",
                viewport: nil,
                spineProperties: ""
            ),
            .reflow
        )
    }

    func testFootnoteTaggingAndUnmountedExtraction() {
        let html = """
        <p>Main text <a epub:type="noteref" href="notes.xhtml#fn1">[1]</a> and <a href="#fn2">※2</a>.</p>
        <aside id="fn2" epub:type="footnote"><p>Inline footnote body.</p></aside>
        """
        let rewritten = EpubSanitizer.rewriteInternalAnchorsAndFootnotes(html, chapterPath: "OEBPS/ch1.xhtml")
        XCTAssertTrue(rewritten.contains(#"data-epub-note-ref="true""#))
        XCTAssertTrue(rewritten.contains(#"data-epub-note-target-id="epub-chapter-OEBPS_2Fnotes.xhtml__fn1""#))
        XCTAssertTrue(rewritten.contains(#"data-epub-note-target-id="epub-chapter-OEBPS_2Fch1.xhtml__fn2""#))
        XCTAssertTrue(rewritten.contains(#"data-epub-note-target="true""#))

        let extracted = EpubSanitizer.extractFootnoteHtml(
            from: rewritten,
            targetId: "epub-chapter-OEBPS_2Fch1.xhtml__fn2"
        )
        XCTAssertEqual(extracted, "<p>Inline footnote body.</p>")
    }

    func testExternalUrlValidator() {
        XCTAssertEqual(
            ExternalUrlValidator.validatedExternalURL(from: "https://example.com/a")?.absoluteString,
            "https://example.com/a"
        )
        XCTAssertEqual(
            ExternalUrlValidator.validatedExternalURL(from: "//example.com/a")?.absoluteString,
            "https://example.com/a"
        )
        XCTAssertNil(ExternalUrlValidator.validatedExternalURL(from: "javascript:alert(1)"))
        XCTAssertNil(ExternalUrlValidator.validatedExternalURL(from: "file:///etc/passwd"))
        XCTAssertNil(ExternalUrlValidator.validatedExternalURL(from: "data:text/html,<h1>x</h1>"))
    }
}
