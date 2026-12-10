import XCTest
@testable import NatsuCore

final class LibraryImportAndPathsTests: XCTestCase {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("NatsuCoreImport-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testSHA256MatchesStandardVectors() {
        XCTAssertEqual(
            SHA256Hasher.hash(data: Data()),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
        XCTAssertEqual(
            SHA256Hasher.hash(data: Data("hello".utf8)),
            "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
        )
        XCTAssertEqual(
            SHA256Hasher.bookID(fromHash: "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"),
            "2cf24dba5fb0a30e26e8"
        )
        XCTAssertEqual(
            SHA256Hasher.seedFromHash("2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"),
            0x2cf24dba
        )
    }

    func testImportDeduplicatesBySHA256AndStoresUnderLibraryAndCovers() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let inboxDir = dir.appendingPathComponent("inbox", isDirectory: true)
        let dataDir = dir.appendingPathComponent("data", isDirectory: true)
        try FileManager.default.createDirectory(at: inboxDir, withIntermediateDirectories: true)

        let payload = Data("hello".utf8)
        let fileA = inboxDir.appendingPathComponent("My_First-Book.txt")
        let fileB = inboxDir.appendingPathComponent("Duplicate_Copy.txt")
        try payload.write(to: fileA)
        try payload.write(to: fileB)

        let store = try NatsuStore(baseDirectory: dataDir)
        let imported1 = try XCTUnwrap(try store.importBook(from: fileA))
        XCTAssertEqual(imported1.id, "2cf24dba5fb0a30e26e8")
        XCTAssertEqual(imported1.id.count, 20)
        XCTAssertEqual(imported1.title, "My First Book")
        XCTAssertEqual(imported1.format, .txt)

        let expectedBookURL = store.paths.libraryDirectoryURL.appendingPathComponent("2cf24dba5fb0a30e26e8.txt")
        XCTAssertTrue(FileManager.default.fileExists(atPath: expectedBookURL.path))

        // Native file:// URL resolution (no manga-reader:// scheme)
        let resolvedURL = store.bookFileURL(for: imported1)
        XCTAssertTrue(resolvedURL.isFileURL)
        XCTAssertEqual(resolvedURL.scheme, "file")
        XCTAssertEqual(resolvedURL.standardizedFileURL, expectedBookURL.standardizedFileURL)

        // Importing identical content from another path deduplicates by SHA-256
        let imported2 = try XCTUnwrap(try store.importBook(from: fileB))
        XCTAssertEqual(imported2.id, imported1.id)
        XCTAssertEqual(store.books.count, 1)

        // Cover storage sanitizes book IDs matching electron/paths.ts
        let coverData = Data([0xFF, 0xD8, 0xFF, 0xE0])
        let coverURL = try store.saveCover(for: "book/with:weird id!", data: coverData)
        XCTAssertTrue(coverURL.isFileURL)
        XCTAssertEqual(coverURL.lastPathComponent, "book_with_weird_id_.jpg")
        XCTAssertTrue(store.hasCover(for: "book/with:weird id!"))
        XCTAssertEqual(try Data(contentsOf: coverURL), coverData)

        // Atomic writes leave no stray .tmp files behind
        let dataEntries = try FileManager.default.contentsOfDirectory(atPath: dataDir.path)
        XCTAssertFalse(dataEntries.contains { $0.hasSuffix(".tmp") })
    }
}
