import XCTest
@testable import NatsuCore

final class LibraryStoreTests: XCTestCase {
    private var tempDirectory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("NatsuCoreTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        if let tempDirectory, FileManager.default.fileExists(atPath: tempDirectory.path) {
            try FileManager.default.removeItem(at: tempDirectory)
        }
        try super.tearDownWithError()
    }

    func testEmptyStoreReturnsEmptySnapshot() throws {
        let store = LibraryStore(directoryURL: tempDirectory)
        let snapshot = try store.loadSnapshot()
        XCTAssertEqual(snapshot.schemaVersion, 1)
        XCTAssertTrue(snapshot.books.isEmpty)
    }

    func testUpsertAndRemoveBookPersistsToDisk() throws {
        let store = LibraryStore(directoryURL: tempDirectory)
        var book = BookRecord(
            title: "Yotsuba Vol. 1",
            author: "Kiyohiko Azuma",
            format: .cbz,
            filePath: "/Users/test/Books/yotsuba-01.cbz",
            fileSize: 12_345,
            progressPercent: 42.5
        )

        try store.upsert(book)
        var books = try store.allBooks()
        XCTAssertEqual(books.count, 1)
        XCTAssertEqual(books.first?.title, "Yotsuba Vol. 1")
        XCTAssertEqual(books.first?.format, .cbz)

        book.progressPercent = 88.0
        try store.upsert(book)
        books = try store.allBooks()
        XCTAssertEqual(books.count, 1)
        XCTAssertEqual(books.first?.progressPercent, 88.0)

        try store.removeBook(id: book.id)
        XCTAssertTrue(try store.allBooks().isEmpty)
    }

    func testAppInfoMatchesPackageMetadata() {
        XCTAssertEqual(NatsuAppInfo.bundleIdentifier, "com.codex.natsu")
        XCTAssertEqual(NatsuAppInfo.marketingVersion, "1.7.1")
        XCTAssertEqual(NatsuAppInfo.productName, "Natsu")
    }
}
