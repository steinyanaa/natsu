import XCTest
@testable import NatsuCore

final class TolerantDecodingTests: XCTestCase {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("NatsuCoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testDecodesElectronNatsuJsonWithZeroDroppedFields() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let electronJSON = """
        {
          "books": [
            {
              "id": "2cf24dba5fb0a30e26e8",
              "hash": "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824",
              "title": "Sample Manga",
              "author": "Author A",
              "format": "cbz",
              "fileName": "sample.cbz",
              "filePath": "C:\\\\Users\\\\reader\\\\AppData\\\\Roaming\\\\natsu\\\\library\\\\2cf24dba5fb0a30e26e8.cbz",
              "size": 1048576,
              "importedAt": "2026-01-10T10:00:00.000Z",
              "lastOpenedAt": "2026-01-12T12:00:00.000Z",
              "progress": {
                "kind": "page",
                "current": 14,
                "total": 120,
                "percent": 11.67,
                "chapterId": "ch-2",
                "chapterOffset": 0.35,
                "pageIndex": 13,
                "pageOffset": 0.5,
                "updatedAt": "2026-01-12T12:00:00.000Z",
                "futureProgressKey": "kept"
              },
              "bookmarks": [
                {
                  "id": "bm-1",
                  "label": "Chapter 2",
                  "progress": {
                    "kind": "page",
                    "current": 14,
                    "percent": 11.67,
                    "updatedAt": "2026-01-12T12:00:00.000Z"
                  },
                  "createdAt": "2026-01-12T12:01:00.000Z",
                  "note": "Great panel"
                }
              ],
              "highlights": [
                {
                  "id": "hl-1",
                  "chapterId": "ch-2",
                  "selectedText": "Hello world",
                  "contextBefore": "Before ",
                  "contextAfter": " after",
                  "color": "blue",
                  "note": "Nice quote",
                  "createdAt": "2026-01-12T12:02:00.000Z"
                }
              ],
              "coverSeed": 754077114,
              "tags": ["manga", "action"],
              "futureBookKey": 42
            }
          ],
          "preferences": {
            "theme": "seaside",
            "fontSize": 21,
            "preloadIntensity": "high",
            "pageTurnDistance": "compact",
            "readerChromeDelayMs": 2200,
            "comicNightFilter": "dim",
            "preferencesVersion": 6,
            "futurePrefKey": true
          },
          "collections": [
            {
              "id": "col-1",
              "name": "Favorites",
              "bookIds": ["2cf24dba5fb0a30e26e8"],
              "color": "#35a7d8",
              "createdAt": "2026-01-10T10:00:00.000Z"
            }
          ],
          "zlibCache": {
            "email": "reader@example.com",
            "remaining": 8,
            "dailyLimit": 10,
            "cachedAt": 1736683200000
          },
          "futureTopLevelKey": "preserved"
        }
        """

        let paths = NatsuPaths(baseDirectory: dir)
        try Data(electronJSON.utf8).write(to: paths.storeFileURL)

        let store = try NatsuStore(paths: paths)
        XCTAssertEqual(store.books.count, 1)

        let book = try XCTUnwrap(store.books.first)
        XCTAssertEqual(book.id, "2cf24dba5fb0a30e26e8")
        XCTAssertEqual(book.tags, ["manga", "action"])
        XCTAssertEqual(book.progress?.chapterId, "ch-2")
        XCTAssertEqual(book.progress?.chapterOffset, 0.35)
        XCTAssertEqual(book.progress?.pageIndex, 13)
        XCTAssertEqual(book.progress?.pageOffset, 0.5)
        XCTAssertEqual(book.progress?.unknownFields["futureProgressKey"], .string("kept"))
        XCTAssertEqual(book.unknownFields["futureBookKey"], .integer(42))
        XCTAssertEqual(book.bookmarks.count, 1)
        XCTAssertEqual(book.highlights.count, 1)

        XCTAssertEqual(store.preferences.theme, "seaside")
        XCTAssertEqual(store.preferences.fontSize, 21)
        XCTAssertEqual(store.preferences.preloadIntensity, "high")
        XCTAssertEqual(store.preferences.pageTurnDistance, "compact")
        XCTAssertEqual(store.preferences.readerChromeDelayMs, 2200)
        XCTAssertEqual(store.preferences.comicNightFilter, "dim")
        XCTAssertEqual(store.preferences.unknownFields["futurePrefKey"], .bool(true))

        XCTAssertEqual(store.collections.count, 1)
        XCTAssertEqual(store.collections[0].name, "Favorites")

        // Trigger a save and verify unknown top-level keys (like zlibCache) were preserved
        try store.updateBookTags(bookId: book.id, tags: ["manga", "action", "classic"])
        let savedData = try Data(contentsOf: paths.storeFileURL)
        let savedObj = try XCTUnwrap(JSONSerialization.jsonObject(with: savedData) as? [String: Any])
        XCTAssertEqual(savedObj["futureTopLevelKey"] as? String, "preserved")
        let zlibCache = try XCTUnwrap(savedObj["zlibCache"] as? [String: Any])
        XCTAssertEqual(zlibCache["email"] as? String, "reader@example.com")
    }

    func testDecodesElectronSessionsFileAndLegacyV1BackupWithMissingFields() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let sessionsJSON = """
        {
          "sessions": {
            "book-1": [
              {
                "bookId": "book-1",
                "start": "2026-01-01T10:00:00.000Z",
                "end": "2026-01-01T10:25:00.000Z",
                "charsRead": 3400
              }
            ]
          }
        }
        """
        let paths = NatsuPaths(baseDirectory: dir)
        try Data(sessionsJSON.utf8).write(to: paths.sessionsFileURL)

        let store = try NatsuStore(paths: paths)
        XCTAssertEqual(store.sessions(for: "book-1").count, 1)
        XCTAssertEqual(store.sessions(for: "book-1")[0].charsRead, 3400)

        // Legacy v1 backup missing collections, highlights, bookmarks, tags, wellness
        let legacyBackupJSON = """
        {
          "version": 1,
          "books": [
            {
              "id": "abcdef01234567890123",
              "hash": "abcdef01234567890123abcdef01234567890123abcdef01234567890123abcd",
              "title": "Legacy Novel",
              "format": "epub"
            }
          ],
          "preferences": {
            "preferencesVersion": 1,
            "fontSize": 24
          }
        }
        """
        try store.importBackup(from: Data(legacyBackupJSON.utf8))
        XCTAssertEqual(store.books.count, 1)
        XCTAssertEqual(store.books[0].bookmarks, [])
        XCTAssertEqual(store.books[0].highlights, [])
        XCTAssertEqual(store.preferences.preferencesVersion, 6)
        XCTAssertEqual(store.preferences.fontSize, 24)
        XCTAssertEqual(store.preferences.tapToTurn, true)
        XCTAssertEqual(store.preferences.wellness.pomodoroMinutes, 25)
    }
}
