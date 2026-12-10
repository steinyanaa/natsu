import XCTest
@testable import NatsuCore

final class SessionMergeAndMigrationTests: XCTestCase {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("NatsuCoreSessions-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testDeduplicatesByStartEndAndKeepsMissingTimestamps() {
        let s1 = ReadingSession(bookId: "b1", start: "2026-01-01T10:00:00Z", end: "2026-01-01T10:10:00Z", charsRead: 100)
        let s1Dup = ReadingSession(bookId: "b1", start: "2026-01-01T10:00:00Z", end: "2026-01-01T10:10:00Z", charsRead: 999)
        let s2 = ReadingSession(bookId: "b1", start: "2026-01-01T11:00:00Z", end: "2026-01-01T11:10:00Z", charsRead: 200)
        let missingEnd1 = ReadingSession(bookId: "b1", start: "2026-01-01T12:00:00Z", end: "", charsRead: 50)
        let missingEnd2 = ReadingSession(bookId: "b1", start: "2026-01-01T12:00:00Z", end: "", charsRead: 60)

        let merged = SessionMerger.merge(
            existing: [s1, missingEnd1],
            incoming: [s1Dup, s2, missingEnd2]
        )

        XCTAssertEqual(merged.count, 4)
        XCTAssertEqual(merged[0].charsRead, 100) // Existing wins on duplicate start|end
        XCTAssertEqual(merged[1].charsRead, 50)
        XCTAssertEqual(merged[2].charsRead, 200)
        XCTAssertEqual(merged[3].charsRead, 60)
    }

    func testCapsSessionsAt500KeepingNewest() {
        let existing = (0..<300).map { i in
            ReadingSession(
                bookId: "b1",
                start: String(format: "2026-01-01T00:%04dZ", i),
                end: String(format: "2026-01-01T01:%04dZ", i),
                charsRead: i
            )
        }
        let incoming = (300..<620).map { i in
            ReadingSession(
                bookId: "b1",
                start: String(format: "2026-01-01T00:%04dZ", i),
                end: String(format: "2026-01-01T01:%04dZ", i),
                charsRead: i
            )
        }

        let merged = SessionMerger.merge(existing: existing, incoming: incoming)
        XCTAssertEqual(merged.count, 500)
        XCTAssertEqual(merged.first?.charsRead, 120)
        XCTAssertEqual(merged.last?.charsRead, 619)
    }

    func testMigratesInlineSessionsOutOfBooksOnLoadIdempotently() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let paths = NatsuPaths(baseDirectory: dir)
        let legacyStore = NatsuStoreFile(
            books: [
                BookRecord(
                    id: "b1",
                    hash: "h1",
                    title: "Inline Book",
                    format: .epub,
                    fileName: "b1.epub",
                    readingSessions: [
                        ReadingSession(bookId: "b1", start: "2026-01-01T09:00:00Z", end: "2026-01-01T09:15:00Z", charsRead: 500)
                    ]
                )
            ]
        )
        try AtomicFileWriter.writeJSON(legacyStore, to: paths.storeFileURL)

        // Loading NatsuStore automatically migrates inline sessions into natsu-sessions.json
        let store = try NatsuStore(paths: paths)
        XCTAssertEqual(store.sessions(for: "b1").count, 1)
        XCTAssertEqual(store.books[0].readingSessions, [])

        // Verify persisted files on disk
        let reloadedStoreFile = try JSONDecoder().decode(NatsuStoreFile.self, from: Data(contentsOf: paths.storeFileURL))
        XCTAssertEqual(reloadedStoreFile.books[0].readingSessions, [])

        let reloadedSessionsFile = try JSONDecoder().decode(SessionsStoreFile.self, from: Data(contentsOf: paths.sessionsFileURL))
        XCTAssertEqual(reloadedSessionsFile.sessions["b1"]?.count, 1)

        // Running migration again is a no-op
        XCTAssertEqual(try store.migrateSessionsOutOfBooks(), 0)
        XCTAssertEqual(store.sessions(for: "b1").count, 1)
    }
}
