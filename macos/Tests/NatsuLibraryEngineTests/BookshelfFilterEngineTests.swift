import XCTest
@testable import NatsuLibraryEngine

final class BookshelfFilterEngineTests: XCTestCase {
    private var sampleBooks: [BookRecord]!
    private var sampleCollections: [Collection]!

    override func setUp() {
        super.setUp()
        sampleBooks = [
            BookRecord(
                id: "b-epub",
                hash: "h1",
                title: "Summer Light Novel",
                author: "Tanaka",
                format: .epub,
                fileName: "summer.epub",
                size: 2_000_000,
                importedAt: "2026-01-01T00:00:00.000Z",
                lastOpenedAt: "2026-06-05T10:00:00.000Z",
                progress: ReaderProgress(kind: .epub, current: 5, total: 10, percent: 0.50, updatedAt: "2026-06-05T10:00:00.000Z")
            ),
            BookRecord(
                id: "b-txt",
                hash: "h2",
                title: "Alpha Chronicle",
                author: "Aoki",
                format: .txt,
                fileName: "alpha.txt",
                size: 500_000,
                importedAt: "2026-02-01T00:00:00.000Z"
            ),
            BookRecord(
                id: "b-cbz",
                hash: "h3",
                title: "Natsu Manga Vol. 1",
                author: "Sato",
                format: .cbz,
                fileName: "natsu1.cbz",
                size: 45_000_000,
                importedAt: "2026-03-01T00:00:00.000Z",
                progress: ReaderProgress(kind: .page, current: 80, total: 100, percent: 0.80, updatedAt: "2026-06-08T12:00:00.000Z")
            ),
            BookRecord(
                id: "b-pdf",
                hash: "h4",
                title: "Design Guide",
                author: "Kato",
                format: .pdf,
                fileName: "design.pdf",
                size: 12_000_000,
                importedAt: "2026-04-01T00:00:00.000Z",
                lastOpenedAt: "2026-06-01T08:00:00.000Z",
                progress: ReaderProgress(kind: .page, current: 20, total: 100, percent: 0.20, updatedAt: "2026-06-01T08:00:00.000Z")
            ),
            BookRecord(
                id: "b-rar",
                hash: "h5",
                title: "Retro Comic",
                author: nil,
                format: .rar,
                fileName: "retro.rar",
                size: 30_000_000,
                importedAt: "2026-05-01T00:00:00.000Z"
            )
        ]

        sampleCollections = [
            Collection(id: "col-fav", name: "Favorites", bookIds: ["b-epub", "b-pdf"], createdAt: "2026-01-01T00:00:00.000Z"),
            Collection(id: "col-empty", name: "Empty", bookIds: [], createdAt: "2026-01-01T00:00:00.000Z")
        ]
    }

    func testAllFourFormatFilters() {
        let all = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, filter: .all)
        XCTAssertEqual(all.count, 5)

        let novels = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, filter: .novels)
        XCTAssertEqual(Set(novels.map(\.id)), ["b-epub", "b-txt"])

        let comics = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, filter: .comics)
        XCTAssertEqual(Set(comics.map(\.id)), ["b-cbz", "b-rar"])

        let pdfs = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, filter: .pdf)
        XCTAssertEqual(pdfs.map(\.id), ["b-pdf"])
    }

    func testCollectionScoping() {
        let favs = BookshelfFilterEngine.filterAndSort(
            books: sampleBooks,
            collections: sampleCollections,
            activeCollectionId: "col-fav"
        )
        XCTAssertEqual(Set(favs.map(\.id)), ["b-epub", "b-pdf"])

        let empty = BookshelfFilterEngine.filterAndSort(
            books: sampleBooks,
            collections: sampleCollections,
            activeCollectionId: "col-empty"
        )
        XCTAssertTrue(empty.isEmpty)

        let missing = BookshelfFilterEngine.filterAndSort(
            books: sampleBooks,
            collections: sampleCollections,
            activeCollectionId: "does-not-exist"
        )
        XCTAssertTrue(missing.isEmpty)
    }

    func testCaseInsensitiveQueryMatchingAcrossTitleAuthorAndFormat() {
        let byTitle = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, query: "  SUMMER ")
        XCTAssertEqual(byTitle.map(\.id), ["b-epub"])

        let byAuthor = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, query: "sato")
        XCTAssertEqual(byAuthor.map(\.id), ["b-cbz"])

        let byFormat = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, query: "PDF")
        XCTAssertEqual(byFormat.map(\.id), ["b-pdf"])
    }

    func testRecentSectionFilteringAndSorting() {
        let recent = BookshelfFilterEngine.filterAndSort(
            books: sampleBooks,
            collections: sampleCollections,
            section: .recent,
            sort: .title // section == .recent always sorts by activity time descending
        )
        XCTAssertEqual(recent.map(\.id), ["b-cbz", "b-epub", "b-pdf"])
    }

    func testAllFiveSortModes() {
        let byRecent = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, sort: .recent)
        XCTAssertEqual(byRecent.map(\.id), ["b-cbz", "b-epub", "b-pdf", "b-rar", "b-txt"])

        let byTitle = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, sort: .title)
        XCTAssertEqual(byTitle.map(\.id), ["b-txt", "b-pdf", "b-cbz", "b-rar", "b-epub"])

        let byAuthor = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, sort: .author)
        // nil author treated as "" -> sorts first
        XCTAssertEqual(byAuthor.map(\.id), ["b-rar", "b-txt", "b-pdf", "b-cbz", "b-epub"])

        let byProgress = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, sort: .progress)
        XCTAssertEqual(Array(byProgress.prefix(3).map(\.id)), ["b-cbz", "b-epub", "b-pdf"])

        let bySize = BookshelfFilterEngine.filterAndSort(books: sampleBooks, collections: sampleCollections, sort: .size)
        XCTAssertEqual(bySize.map(\.id), ["b-cbz", "b-rar", "b-pdf", "b-epub", "b-txt"])
    }

    func testObservableLibraryStoreStateAndFiltering() async throws {
        let books = sampleBooks!
        let collections = sampleCollections!
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("natsu-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let engine = NatsuLibraryEngine(storeURL: tempDir.appendingPathComponent("natsu.json"))
        let store = await MainActor.run { LibraryStore(engine: engine) }

        for book in books {
            try await store.upsertBook(book)
        }
        for col in collections {
            try await store.saveCollection(col)
        }

        await MainActor.run {
            XCTAssertEqual(store.view, .grid)
            store.view = .list
            XCTAssertEqual(store.view, .list)

            store.filter = .novels
            store.sort = .title
            XCTAssertEqual(store.filteredBooks.map(\.id), ["b-txt", "b-epub"])

            store.filter = .all
            store.activeCollectionId = "col-fav"
            store.sort = .size
            XCTAssertEqual(store.filteredBooks.map(\.id), ["b-pdf", "b-epub"])
        }
    }
}
