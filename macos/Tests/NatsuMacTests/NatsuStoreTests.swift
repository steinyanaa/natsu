import Foundation
import XCTest
@testable import NatsuMacCore

@MainActor
final class NatsuStoreTests: XCTestCase {
    func testReopeningAlreadyOpenBookFocusesExistingWindowInsteadOfCreatingDuplicate() {
        let store = NatsuStore()
        let bookID = "book-norwegian-wood"
        var focusedCount = 0
        var newWindowOpenedCount = 0

        store.registerOpenReader(bookID: bookID) {
            focusedCount += 1
        }

        store.openOrFocusBook(bookID) { _ in
            newWindowOpenedCount += 1
        }

        XCTAssertEqual(focusedCount, 1)
        XCTAssertEqual(newWindowOpenedCount, 0)
        XCTAssertTrue(store.openBookIDs.contains(bookID))
    }

    func testOpeningClosedBookRequestsNewReaderWindow() {
        let store = NatsuStore()
        let bookID = "book-yotsuba-1"
        var openedIDs: [BookRecord.ID] = []

        store.openOrFocusBook(bookID) { id in
            openedIDs.append(id)
        }

        XCTAssertEqual(openedIDs, [bookID])
    }

    func testFinderOpenFileImportsSupportedFormatsAndDeduplicates() {
        let store = NatsuStore(books: [], collections: [], readingSessions: [])
        let epubURL = URL(fileURLWithPath: "/tmp/Demo Novel.epub")
        let ignoredURL = URL(fileURLWithPath: "/tmp/notes.png")

        var openedIDs: [BookRecord.ID] = []
        store.handleOpenFileURLs([epubURL, ignoredURL]) { id in
            openedIDs.append(id)
        }

        XCTAssertEqual(store.books.count, 1)
        XCTAssertEqual(store.books.first?.format, .epub)
        XCTAssertEqual(openedIDs.count, 1)

        // Register the opened window and simulate double-clicking the same file in Finder again
        let importedID = openedIDs[0]
        var focusCount = 0
        store.registerOpenReader(bookID: importedID) {
            focusCount += 1
        }

        store.handleOpenFileURLs([epubURL]) { id in
            openedIDs.append(id)
        }

        XCTAssertEqual(store.books.count, 1, "Re-opening same URL should not duplicate library record")
        XCTAssertEqual(focusCount, 1, "Re-opening an already-open file should focus its existing window")
        XCTAssertEqual(openedIDs.count, 1, "Should not open a second window for the same book")
    }

    func testProgressBookmarksAndHighlightsSynchronizeAcrossStore() {
        let store = NatsuStore()
        let bookID = "book-norwegian-wood"
        let nextProgress = ReaderProgress(kind: .epub, current: 140, total: 280, percent: 50, chapterId: "ch-4")

        store.updateProgress(for: bookID, progress: nextProgress)
        store.addBookmark(for: bookID, label: "Midpoint", progress: nextProgress, note: "Halfway")
        store.addHighlight(for: bookID, chapterId: "ch-4", selectedText: "Test highlight", color: .green)

        let updated = store.book(for: bookID)
        XCTAssertEqual(updated?.progress?.current, 140)
        XCTAssertEqual(updated?.progress?.percent, 50)
        XCTAssertTrue(updated?.bookmarks.contains(where: { $0.label == "Midpoint" }) ?? false)
        XCTAssertTrue(updated?.highlights.contains(where: { $0.selectedText == "Test highlight" }) ?? false)
    }

    func testBackupExportAndHashMergeImport() throws {
        let store = NatsuStore()
        let data = try store.exportBackupJSON()

        let freshStore = NatsuStore(books: NatsuStore.sampleBooks())
        freshStore.books[0].bookmarks.removeAll()
        XCTAssertTrue(freshStore.books[0].bookmarks.isEmpty)

        try freshStore.importBackupJSON(data)
        XCTAssertFalse(freshStore.books[0].bookmarks.isEmpty)
    }
}
