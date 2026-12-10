import XCTest
@testable import NatsuCore

final class DebouncedProgressTests: XCTestCase {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("NatsuCoreDebounce-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testDefaultDebounceIntervalIsFiveSeconds() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = try NatsuStore(baseDirectory: dir)
        XCTAssertEqual(store.progressDebounceInterval, 5.0)
    }

    func testDebouncesRapidProgressWritesAndPersistsAfterInterval() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let inboxFile = dir.appendingPathComponent("novel.txt")
        try Data("chapter 1".utf8).write(to: inboxFile)

        // Use a short debounce interval (0.2s) for fast deterministic test execution
        let store = try NatsuStore(baseDirectory: dir.appendingPathComponent("data"), progressDebounceInterval: 0.2)
        let book = try XCTUnwrap(try store.importBook(from: inboxFile))

        let p1 = ReaderProgress(kind: .text, current: 1, total: 10, percent: 10, updatedAt: "2026-01-01T00:00:01Z")
        let p2 = ReaderProgress(kind: .text, current: 5, total: 10, percent: 50, updatedAt: "2026-01-01T00:00:02Z")

        store.queueProgressUpdate(bookId: book.id, progress: p1)
        store.queueProgressUpdate(bookId: book.id, progress: p2)

        // Immediately after queuing: optimistic in-memory read has p2, disk does NOT yet have p2
        XCTAssertTrue(store.hasPendingProgressUpdates)
        XCTAssertEqual(store.book(id: book.id)?.progress?.percent, 50)
        let diskBefore = try JSONDecoder().decode(NatsuStoreFile.self, from: Data(contentsOf: store.paths.storeFileURL))
        XCTAssertNil(diskBefore.books.first?.progress)

        // Wait past debounce interval
        Thread.sleep(forTimeInterval: 0.35)

        XCTAssertFalse(store.hasPendingProgressUpdates)
        let diskAfter = try JSONDecoder().decode(NatsuStoreFile.self, from: Data(contentsOf: store.paths.storeFileURL))
        XCTAssertEqual(diskAfter.books.first?.progress?.percent, 50)
        XCTAssertEqual(diskAfter.books.first?.progress?.current, 5)
    }

    func testImmediateSynchronousFlushOnShutdownPersistsPendingProgress() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let inboxFile = dir.appendingPathComponent("manga.cbz")
        try Data("PK\u{03}\u{04}dummy".utf8).write(to: inboxFile)

        // Real 5-second debounce window
        let store = try NatsuStore(baseDirectory: dir.appendingPathComponent("data"), progressDebounceInterval: 5.0)
        let book = try XCTUnwrap(try store.importBook(from: inboxFile))

        let p = ReaderProgress(
            kind: .page,
            current: 42,
            total: 100,
            percent: 42,
            pageIndex: 41,
            pageOffset: 0.1,
            updatedAt: "2026-01-01T00:00:05Z"
        )
        store.queueProgressUpdate(bookId: book.id, progress: p)
        XCTAssertTrue(store.hasPendingProgressUpdates)

        // Simulate app termination hook
        store.flushProgressUpdates()
        XCTAssertFalse(store.hasPendingProgressUpdates)

        let diskAfterFlush = try JSONDecoder().decode(NatsuStoreFile.self, from: Data(contentsOf: store.paths.storeFileURL))
        XCTAssertEqual(diskAfterFlush.books.first?.progress?.current, 42)
        XCTAssertEqual(diskAfterFlush.books.first?.progress?.pageIndex, 41)
    }
}
