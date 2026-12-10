import Foundation
import Observation

/// `@Observable` SwiftUI store wrapping `NatsuLibraryEngine`.
/// Mirrors the state and derived `filteredBooks` behavior of `src/bookshelf/useBookShelf.ts`.
@MainActor
@Observable
public final class LibraryStore {
    public var books: [BookRecord] = []
    public var collections: [Collection] = []

    public var query: String = ""
    public var filter: ShelfFilter = .all
    public var view: ShelfView = .grid
    public var section: AppSection = .library
    public var sort: ShelfSort = .recent
    public var activeCollectionId: String? = nil

    public let engine: NatsuLibraryEngine

    public init(engine: NatsuLibraryEngine) {
        self.engine = engine
    }

    public var filteredBooks: [BookRecord] {
        BookshelfFilterEngine.filterAndSort(
            books: books,
            collections: collections,
            query: query,
            filter: filter,
            section: section,
            sort: sort,
            activeCollectionId: activeCollectionId
        )
    }

    public func load() async throws {
        let snapshot = try await engine.load()
        self.books = snapshot.books
        self.collections = snapshot.collections
    }

    public func refresh() async {
        let snapshot = await engine.snapshot()
        self.books = snapshot.books
        self.collections = snapshot.collections
    }

    public func upsertBook(_ book: BookRecord) async throws {
        _ = try await engine.upsertBook(book)
        await refresh()
    }

    public func openBook(id: String) async throws -> BookRecord? {
        let opened = try await engine.openBook(id: id)
        await refresh()
        return opened
    }

    public func removeBooks(ids: [String]) async throws {
        _ = try await engine.removeBooks(ids: ids)
        await refresh()
    }

    public func saveCollection(_ collection: Collection) async throws {
        self.collections = try await engine.saveCollection(collection)
    }

    public func removeCollection(id: String) async throws {
        self.collections = try await engine.removeCollection(id: id)
        if activeCollectionId == id {
            activeCollectionId = nil
        }
    }

    public func queueProgressUpdate(bookId: String, progress: ReaderProgress) async -> Bool {
        let accepted = await engine.queueProgressUpdate(bookId: bookId, progress: progress)
        if accepted {
            if let idx = books.firstIndex(where: { $0.id == bookId }) {
                books[idx].progress = progress
            }
        }
        return accepted
    }

    public func flushProgressOnClose(bookId: String) async throws {
        try await engine.handleBookClose(bookId: bookId)
        await refresh()
    }

    public func flushProgressOnTermination() async throws {
        try await engine.handleAppTermination()
    }
}
