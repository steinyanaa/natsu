import XCTest
@testable import NatsuLibraryEngine

@MainActor
private final class RecordingReaderNavigator: ReaderNavigationTarget {
    private(set) var navigatedAnchors: [ReaderAnchor] = []

    func navigate(to anchor: ReaderAnchor) async {
        navigatedAnchors.append(anchor)
    }
}

final class BookmarkControllerTests: XCTestCase {
    func testBookmarkJumpAcrossReaderTypesRenameAndBatchDeletePersistToDisk() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("natsu-bookmarks-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let storeURL = tempDir.appendingPathComponent("natsu.json")

        let engine = NatsuLibraryEngine(storeURL: storeURL)
        let book = BookRecord(
            id: "book-bm",
            hash: "h-bm",
            title: "Bookmarkable Book",
            format: .epub,
            fileName: "bm.epub",
            size: 2048
        )
        try await engine.upsertBook(book)

        let controller = await MainActor.run { BookmarkController(bookId: "book-bm", engine: engine) }

        // Add bookmarks for all 3 reader anchor types: text/WKWebView, manga/page, PDF/page
        let textBM = try await controller.addBookmark(
            label: "Novel Spot",
            progress: ReaderProgress(
                anchor: .epub(chapterId: "ch-4", chapterOffset: 320, cfi: "epubcfi(/6/8)"),
                current: 4,
                total: 10,
                percent: 0.42
            )
        )
        let mangaBM = try await controller.addBookmark(
            label: "Manga Spread",
            progress: ReaderProgress(
                anchor: .page(pageIndex: 18, pageOffset: 64),
                current: 18,
                total: 50,
                percent: 0.36
            )
        )
        let pdfBM = try await controller.addBookmark(
            label: "PDF Figure",
            progress: ReaderProgress(
                anchor: .page(pageIndex: 7, pageOffset: 120),
                current: 7,
                total: 20,
                percent: 0.35
            )
        )

        let countAfterAdd = await MainActor.run { controller.bookmarks.count }
        XCTAssertEqual(countAfterAdd, 3)
        let labelPct = await MainActor.run { BookmarkController.percentLabel(for: textBM.progress) }
        XCTAssertEqual(labelPct, "42%")

        // Verify jump across WKWebView-like, Manga, and PDFKit-like navigators
        let webNavigator = await MainActor.run { RecordingReaderNavigator() }
        await controller.jump(to: textBM, using: webNavigator)
        let webAnchor = await MainActor.run { webNavigator.navigatedAnchors.last }
        XCTAssertEqual(webAnchor?.chapterId, "ch-4")
        XCTAssertEqual(webAnchor?.chapterOffset, 320)

        let mangaNavigator = await MainActor.run { MangaReaderNavigator() }
        await controller.jump(to: mangaBM, using: mangaNavigator)
        let mangaPos = await MainActor.run { (mangaNavigator.currentPageIndex, mangaNavigator.currentPageOffset) }
        XCTAssertEqual(mangaPos.0, 18)
        XCTAssertEqual(mangaPos.1, 64)

        let pdfNavigator = await MainActor.run { RecordingReaderNavigator() }
        await controller.jump(to: pdfBM, using: pdfNavigator)
        let pdfAnchor = await MainActor.run { pdfNavigator.navigatedAnchors.last }
        XCTAssertEqual(pdfAnchor?.pageIndex, 7)
        XCTAssertEqual(pdfAnchor?.pageOffset, 120)

        // Inline rename
        try await controller.renameBookmark(id: textBM.id, newLabel: "  Renamed Novel Spot  ")
        let renamedLabel = await MainActor.run { controller.bookmarks.first(where: { $0.id == textBM.id })?.label }
        XCTAssertEqual(renamedLabel, "Renamed Novel Spot")

        // Multi-select batch delete
        await MainActor.run {
            controller.toggleSelection(bookmarkId: mangaBM.id)
            controller.toggleSelection(bookmarkId: pdfBM.id)
            XCTAssertEqual(controller.selectedIds.count, 2)
            XCTAssertFalse(controller.allSelected)
        }

        try await controller.deleteSelectedBookmarks()
        await MainActor.run {
            XCTAssertEqual(controller.bookmarks.map(\.id), [textBM.id])
            XCTAssertTrue(controller.selectedIds.isEmpty)
        }

        // Verify persistence across engine reload
        let reloadedEngine = NatsuLibraryEngine(storeURL: storeURL)
        _ = try await reloadedEngine.load()
        let persistedBookmarks = await reloadedEngine.book(id: "book-bm")?.bookmarks ?? []
        XCTAssertEqual(persistedBookmarks.count, 1)
        XCTAssertEqual(persistedBookmarks[0].id, textBM.id)
        XCTAssertEqual(persistedBookmarks[0].label, "Renamed Novel Spot")
    }
}
