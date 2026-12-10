import XCTest
@testable import NatsuCore

final class BackupRoundTripTests: XCTestCase {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("NatsuCoreBackup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testExportOmitsFilePathAndRoundTripPreservesAllRecordsWithoutDuplication() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sourceDir = dir.appendingPathComponent("source", isDirectory: true)
        let targetDir = dir.appendingPathComponent("target", isDirectory: true)
        let sampleFile = dir.appendingPathComponent("story.epub")
        try Data("PK\u{03}\u{04}epub-content".utf8).write(to: sampleFile)

        let sourceStore = try NatsuStore(baseDirectory: sourceDir)
        let book = try XCTUnwrap(try sourceStore.importBook(from: sampleFile))

        let progress = ReaderProgress(
            kind: .epub,
            current: 3,
            total: 12,
            percent: 25,
            chapterId: "ch-3",
            chapterOffset: 0.75,
            pageIndex: 8,
            pageOffset: 0.2,
            updatedAt: "2026-02-01T12:00:00Z"
        )
        sourceStore.queueProgressUpdate(bookId: book.id, progress: progress)
        try sourceStore.saveBookmark(
            bookId: book.id,
            bookmark: Bookmark(id: "bm-1", label: "Scene 3", progress: progress, createdAt: "2026-02-01T12:01:00Z", note: "Key clue")
        )
        try sourceStore.saveHighlight(
            bookId: book.id,
            highlight: Highlight(id: "hl-1", chapterId: "ch-3", selectedText: "Important line", color: .green, createdAt: "2026-02-01T12:02:00Z")
        )
        try sourceStore.updateBookTags(bookId: book.id, tags: ["mystery", "favorites"])
        try sourceStore.appendSession(
            ReadingSession(bookId: book.id, start: "2026-02-01T11:30:00Z", end: "2026-02-01T12:00:00Z", charsRead: 5000),
            for: book.id
        )
        try sourceStore.updatePreferences(PartialReaderPreferences(
            fontSize: 20,
            preloadIntensity: "high",
            pageTurnDistance: "full",
            readerChromeDelayMs: 1800,
            comicNightFilter: "sepia"
        ))
        try sourceStore.saveCollection(Collection(
            id: "col-1",
            name: "Weekend Reads",
            bookIds: [book.id],
            color: "#ff9900",
            createdAt: "2026-02-01T10:00:00Z"
        ))

        let backupData = try sourceStore.exportBackupData()
        let backupText = try XCTUnwrap(String(data: backupData, encoding: .utf8))
        XCTAssertFalse(backupText.contains("\"filePath\""), "Exported backup must never expose local filePath values")

        // Import into a fresh store
        let targetStore = try NatsuStore(baseDirectory: targetDir)
        try targetStore.importBackup(from: backupData)

        XCTAssertEqual(targetStore.books.count, 1)
        let restored = targetStore.books[0]
        XCTAssertEqual(restored.hash, book.hash)
        XCTAssertEqual(restored.progress?.chapterId, "ch-3")
        XCTAssertEqual(restored.progress?.pageIndex, 8)
        XCTAssertEqual(restored.bookmarks.count, 1)
        XCTAssertEqual(restored.highlights.count, 1)
        XCTAssertEqual(restored.tags, ["mystery", "favorites"])
        XCTAssertEqual(targetStore.sessions(for: book.id).count, 1)
        XCTAssertEqual(targetStore.preferences.fontSize, 20)
        XCTAssertEqual(targetStore.preferences.preloadIntensity, "high")
        XCTAssertEqual(targetStore.preferences.comicNightFilter, "sepia")
        XCTAssertEqual(targetStore.collections.count, 1)
        XCTAssertEqual(targetStore.collections[0].name, "Weekend Reads")

        // Re-importing the exact same backup merges by SHA-256 hash without duplicating books, sessions, or collections
        try targetStore.importBackup(from: backupData)
        XCTAssertEqual(targetStore.books.count, 1)
        XCTAssertEqual(targetStore.sessions(for: book.id).count, 1)
        XCTAssertEqual(targetStore.collections.count, 1)
        XCTAssertEqual(targetStore.collections[0].bookIds, [book.id])
    }

    func testImportLegacyV1BackupWithoutCollectionsPreservesLocalCollections() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = try NatsuStore(baseDirectory: dir)
        let localCollection = Collection(id: "local-1", name: "Local Shelf", bookIds: ["b1"], createdAt: "2026-01-01T00:00:00Z")
        try store.saveCollection(localCollection)

        let v1Backup = """
        {
          "version": 1,
          "books": [],
          "preferences": {
            "fontSize": 19
          }
        }
        """
        try store.importBackup(from: Data(v1Backup.utf8))

        XCTAssertEqual(store.collections, [localCollection])
        XCTAssertEqual(store.preferences.fontSize, 19)
    }
}
