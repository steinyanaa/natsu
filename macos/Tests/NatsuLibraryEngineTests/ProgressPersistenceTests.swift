import XCTest
@testable import NatsuLibraryEngine

final class ProgressPersistenceTests: XCTestCase {
    private func makeProgress(
        percent: Double,
        current: Double = 1,
        total: Double? = 10,
        kind: ReaderProgressKind = .text,
        chapterId: String? = nil,
        chapterOffset: Double? = nil,
        pageIndex: Int? = nil,
        pageOffset: Double? = nil
    ) -> ReaderProgress {
        ReaderProgress(
            kind: kind,
            current: current,
            total: total,
            percent: percent,
            chapterId: chapterId,
            chapterOffset: chapterOffset,
            pageIndex: pageIndex,
            pageOffset: pageOffset,
            updatedAt: "2026-06-08T00:00:00.000Z"
        )
    }

    func testEpsilonConstantMatchesTypeScript() {
        XCTAssertEqual(ProgressPersistence.PROGRESS_PERCENT_EPSILON, 0.0015, accuracy: 1e-12)
    }

    func testSkipsTinyPercentOnlyChanges() {
        XCTAssertFalse(
            ProgressPersistence.shouldUpdateProgressState(
                current: makeProgress(percent: 0.5),
                next: makeProgress(percent: 0.501)
            )
        )
        XCTAssertTrue(
            ProgressPersistence.shouldUpdateProgressState(
                current: makeProgress(percent: 0.5),
                next: makeProgress(percent: 0.5016)
            )
        )
    }

    func testDetectsAnchorFieldChangesWithinPercentEpsilon() {
        let basePage = makeProgress(percent: 0.5, current: 100, total: 1000, kind: .page, pageIndex: 4, pageOffset: 12)
        XCTAssertTrue(ProgressPersistence.shouldUpdateProgressState(
            current: basePage,
            next: makeProgress(percent: 0.5, current: 100, total: 1000, kind: .page, pageIndex: 5, pageOffset: 12)
        ))
        XCTAssertTrue(ProgressPersistence.shouldUpdateProgressState(
            current: basePage,
            next: makeProgress(percent: 0.5, current: 100, total: 1000, kind: .page, pageIndex: 4, pageOffset: 18)
        ))

        let baseEpub = makeProgress(percent: 0.5, current: 100, total: 1000, kind: .epub, chapterId: "ch-1", chapterOffset: 20)
        XCTAssertTrue(ProgressPersistence.shouldUpdateProgressState(
            current: baseEpub,
            next: makeProgress(percent: 0.5, current: 100, total: 1000, kind: .epub, chapterId: "ch-2", chapterOffset: 20)
        ))
        XCTAssertTrue(ProgressPersistence.shouldUpdateProgressState(
            current: baseEpub,
            next: makeProgress(percent: 0.5, current: 100, total: 1000, kind: .epub, chapterId: "ch-1", chapterOffset: 45)
        ))
    }

    func testShouldPersistProgressEnforcesEpsilon() {
        XCTAssertFalse(ProgressPersistence.shouldPersistProgress(lastSavedPercent: 0.5, pending: makeProgress(percent: 0.501)))
        XCTAssertTrue(ProgressPersistence.shouldPersistProgress(lastSavedPercent: 0.5, pending: makeProgress(percent: 0.503)))
    }

    func testDebouncedProgressFlushAndImmediateFlushOnCloseAndTermination() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("natsu-progress-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let storeURL = tempDir.appendingPathComponent("natsu.json")

        let engine = NatsuLibraryEngine(storeURL: storeURL, progressDebounceInterval: 0.15)
        let book = BookRecord(
            id: "book-1",
            hash: "abc",
            title: "Debounced Novel",
            format: .epub,
            fileName: "novel.epub",
            size: 1024,
            progress: makeProgress(percent: 0.10, chapterId: "c1", chapterOffset: 0)
        )
        try await engine.upsertBook(book)
        let writesAfterUpsert = await engine.totalDiskWrites()

        // Sub-epsilon noise should be rejected
        let acceptedNoise = await engine.queueProgressUpdate(
            bookId: "book-1",
            progress: makeProgress(percent: 0.1005, chapterId: "c1", chapterOffset: 0)
        )
        XCTAssertFalse(acceptedNoise)

        // Rapid meaningful updates should coalesce into 1 debounced write
        let acceptedFirst = await engine.queueProgressUpdate(
            bookId: "book-1",
            progress: makeProgress(percent: 0.20, chapterId: "c2", chapterOffset: 10)
        )
        XCTAssertTrue(acceptedFirst)
        let acceptedSecond = await engine.queueProgressUpdate(
            bookId: "book-1",
            progress: makeProgress(percent: 0.35, chapterId: "c3", chapterOffset: 42)
        )
        XCTAssertTrue(acceptedSecond)
        let writesBeforeDebounce = await engine.totalDiskWrites()
        XCTAssertEqual(writesBeforeDebounce, writesAfterUpsert)

        // Wait for debounce window
        try await Task.sleep(nanoseconds: 280_000_000)
        let writesAfterDebounce = await engine.totalDiskWrites()
        XCTAssertEqual(writesAfterDebounce, writesAfterUpsert + 1)

        // Verify reload from disk restores exact anchor
        let reloaded = NatsuLibraryEngine(storeURL: storeURL)
        _ = try await reloaded.load()
        let restoredBook = await reloaded.book(id: "book-1")
        XCTAssertEqual(restoredBook?.progress?.chapterId, "c3")
        XCTAssertEqual(restoredBook?.progress?.chapterOffset, 42)
        XCTAssertEqual(restoredBook?.progress?.percent ?? 0, 0.35, accuracy: 1e-6)

        // Queue another update with a long debounce, then flush immediately on book close
        let longEngine = NatsuLibraryEngine(storeURL: storeURL, progressDebounceInterval: 60.0)
        _ = try await longEngine.load()
        let acceptedClose = await longEngine.queueProgressUpdate(
            bookId: "book-1",
            progress: makeProgress(percent: 0.72, kind: .epub, chapterId: "c7", chapterOffset: 99)
        )
        XCTAssertTrue(acceptedClose)
        try await longEngine.handleBookClose(bookId: "book-1")
        let pendingAfterClose = await longEngine.pendingProgressCount()
        XCTAssertEqual(pendingAfterClose, 0)

        let reloadedAfterClose = NatsuLibraryEngine(storeURL: storeURL)
        _ = try await reloadedAfterClose.load()
        let closedBook = await reloadedAfterClose.book(id: "book-1")
        XCTAssertEqual(closedBook?.progress?.chapterId, "c7")
        XCTAssertEqual(closedBook?.progress?.chapterOffset, 99)
    }

    func testElectronStoreJSONBackwardCompatibility() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("natsu-compat-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let storeURL = tempDir.appendingPathComponent("natsu.json")

        let electronJSON = """
        {
          "books": [
            {
              "id": "e123",
              "hash": "deadbeef",
              "title": "Electron Exported Book",
              "author": "Murakami",
              "format": "epub",
              "fileName": "book.epub",
              "filePath": "/Users/test/Library/book.epub",
              "size": 123456,
              "importedAt": "2026-01-10T00:00:00.000Z",
              "progress": {
                "kind": "epub",
                "current": 3,
                "total": 12,
                "percent": 0.25,
                "cfi": "epubcfi(/6/6!/4/2/1:0)",
                "chapterId": "ch-3",
                "chapterOffset": 120,
                "updatedAt": "2026-02-01T00:00:00.000Z"
              },
              "bookmarks": [
                {
                  "id": "bm-1",
                  "label": "Chapter 3 Start",
                  "progress": {
                    "kind": "epub",
                    "current": 3,
                    "percent": 0.25,
                    "chapterId": "ch-3",
                    "chapterOffset": 120,
                    "updatedAt": "2026-02-01T00:00:00.000Z"
                  },
                  "createdAt": "2026-02-01T00:00:00.000Z"
                }
              ],
              "highlights": [
                {
                  "id": "hl-1",
                  "chapterId": "ch-3",
                  "selectedText": "memorable quote",
                  "contextBefore": "before ",
                  "contextAfter": " after",
                  "color": "blue",
                  "createdAt": "2026-02-01T00:00:00.000Z"
                }
              ],
              "coverSeed": 42
            }
          ],
          "collections": [
            {
              "id": "col-1",
              "name": "Reading Now",
              "bookIds": ["e123"],
              "createdAt": "2026-01-10T00:00:00.000Z"
            }
          ],
          "preferences": {
            "theme": "ramune",
            "fontSize": 18
          }
        }
        """.data(using: .utf8)!

        let engine = NatsuLibraryEngine(storeURL: storeURL)
        let snapshot = try await engine.importJSONData(electronJSON)
        XCTAssertEqual(snapshot.books.count, 1)
        XCTAssertEqual(snapshot.books[0].progress?.cfi, "epubcfi(/6/6!/4/2/1:0)")
        XCTAssertEqual(snapshot.books[0].bookmarks.count, 1)
        XCTAssertEqual(snapshot.books[0].highlights.count, 1)
        XCTAssertEqual(snapshot.collections.count, 1)

        // Verify extra Electron top-level keys like `preferences` survive round-trip writes
        let exported = try await engine.exportJSONData()
        let rawObj = try XCTUnwrap(JSONSerialization.jsonObject(with: exported) as? [String: Any])
        let prefs = try XCTUnwrap(rawObj["preferences"] as? [String: Any])
        XCTAssertEqual(prefs["theme"] as? String, "ramune")
        XCTAssertEqual(prefs["fontSize"] as? Int, 18)
    }
}
