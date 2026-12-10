import Foundation

/// Preserves unknown top-level keys (e.g. `preferences`, `zlibCache`) when reading/writing Electron-compatible `natsu.json`.
public struct LibrarySnapshot: Sendable, Equatable {
    public var books: [BookRecord]
    public var collections: [Collection]

    public init(books: [BookRecord] = [], collections: [Collection] = []) {
        self.books = books
        self.collections = collections
    }
}

/// Actor-backed library engine executing all JSON persistence and state mutations off `MainActor`.
/// Compatible with `electron/services/library.ts:L10-L33` and `electron/services/store.ts`.
public actor NatsuLibraryEngine {
    public static let defaultProgressDebounceInterval: TimeInterval = 5.0

    public let storeURL: URL
    public let progressDebounceInterval: TimeInterval

    private var books: [BookRecord] = []
    private var collections: [Collection] = []
    private var preservedTopLevelJSON: [String: Data] = [:]

    /// Pending progress updates waiting for the debounced flush (matching `pendingProgressUpdates` in Electron).
    private var pendingProgressUpdates: [String: ReaderProgress] = [:]
    /// Last persisted percent per book ID for `shouldPersistProgress` epsilon gating.
    private var lastPersistedPercentByBookId: [String: Double] = [:]
    private var progressFlushTask: Task<Void, Never>?
    private var diskWriteCount: Int = 0

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(
        storeURL: URL,
        progressDebounceInterval: TimeInterval = NatsuLibraryEngine.defaultProgressDebounceInterval
    ) {
        self.storeURL = storeURL
        self.progressDebounceInterval = progressDebounceInterval

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = encoder
        self.decoder = JSONDecoder()
    }

    // MARK: - Lifecycle & Persistence

    @discardableResult
    public func load() throws -> LibrarySnapshot {
        let fm = FileManager.default
        guard fm.fileExists(atPath: storeURL.path) else {
            books = []
            collections = []
            preservedTopLevelJSON = [:]
            lastPersistedPercentByBookId = [:]
            return LibrarySnapshot(books: books, collections: collections)
        }

        let data = try Data(contentsOf: storeURL)
        try decodeStoreData(data)
        return LibrarySnapshot(books: books, collections: collections)
    }

    /// Imports an Electron JSON export or `natsu.json` payload directly.
    @discardableResult
    public func importJSONData(_ data: Data) throws -> LibrarySnapshot {
        try decodeStoreData(data)
        try persistNow()
        return LibrarySnapshot(books: books, collections: collections)
    }

    /// Exports current library state as Electron-compatible JSON data.
    public func exportJSONData() throws -> Data {
        try encodeStoreData()
    }

    public func snapshot() -> LibrarySnapshot {
        LibrarySnapshot(books: mergedBooksWithPendingProgress(), collections: collections)
    }

    public func listBooks() -> [BookRecord] {
        mergedBooksWithPendingProgress()
    }

    public func book(id: String) -> BookRecord? {
        guard var book = books.first(where: { $0.id == id }) else { return nil }
        if let pending = pendingProgressUpdates[id] {
            book.progress = pending
        }
        return book
    }

    public func listCollections() -> [Collection] {
        collections
    }

    public func pendingProgressCount() -> Int {
        pendingProgressUpdates.count
    }

    public func totalDiskWrites() -> Int {
        diskWriteCount
    }

    // MARK: - Books CRUD

    @discardableResult
    public func upsertBook(_ book: BookRecord) throws -> BookRecord {
        if let idx = books.firstIndex(where: { $0.id == book.id }) {
            books[idx] = book
        } else {
            books.insert(book, at: 0)
        }
        if let percent = book.progress?.percent {
            lastPersistedPercentByBookId[book.id] = percent
        }
        try persistNow()
        return book
    }

    @discardableResult
    public func openBook(id: String, openedAt: String = ISO8601DateUtility.nowString()) throws -> BookRecord? {
        guard let idx = books.firstIndex(where: { $0.id == id }) else { return nil }
        books[idx].lastOpenedAt = openedAt
        try persistNow()
        return book(id: id)
    }

    @discardableResult
    public func updateBookMetadata(id: String, title: String? = nil, author: String? = nil) throws -> BookRecord? {
        guard let idx = books.firstIndex(where: { $0.id == id }) else { return nil }
        if let title {
            books[idx].title = title
        }
        if let author {
            books[idx].author = author
        }
        try persistNow()
        return book(id: id)
    }

    @discardableResult
    public func updateBookCoverVersion(id: String, version: String) throws -> BookRecord? {
        guard let idx = books.firstIndex(where: { $0.id == id }) else { return nil }
        books[idx].coverVersion = version
        try persistNow()
        return book(id: id)
    }

    @discardableResult
    public func removeBooks(ids: [String]) throws -> [BookRecord] {
        let idSet = Set(ids)
        books.removeAll { idSet.contains($0.id) }
        for id in idSet {
            pendingProgressUpdates.removeValue(forKey: id)
            lastPersistedPercentByBookId.removeValue(forKey: id)
        }
        for idx in collections.indices {
            collections[idx].bookIds.removeAll { idSet.contains($0) }
        }
        try persistNow()
        return listBooks()
    }

    // MARK: - Collections CRUD

    @discardableResult
    public func saveCollection(_ collection: Collection) throws -> [Collection] {
        if let idx = collections.firstIndex(where: { $0.id == collection.id }) {
            collections[idx] = collection
        } else {
            collections.append(collection)
        }
        try persistNow()
        return collections
    }

    @discardableResult
    public func removeCollection(id: String) throws -> [Collection] {
        collections.removeAll { $0.id == id }
        try persistNow()
        return collections
    }

    @discardableResult
    public func addBook(_ bookId: String, toCollection collectionId: String) throws -> [Collection] {
        guard let idx = collections.firstIndex(where: { $0.id == collectionId }) else {
            return collections
        }
        if !collections[idx].bookIds.contains(bookId) {
            collections[idx].bookIds.append(bookId)
            try persistNow()
        }
        return collections
    }

    @discardableResult
    public func removeBook(_ bookId: String, fromCollection collectionId: String) throws -> [Collection] {
        guard let idx = collections.firstIndex(where: { $0.id == collectionId }) else {
            return collections
        }
        collections[idx].bookIds.removeAll { $0 == bookId }
        try persistNow()
        return collections
    }

    // MARK: - Debounced Progress Persistence

    /// Queues a reading progress update with epsilon gating and 5-second debounce.
    /// Returns `true` if the update passed state gating and was accepted.
    @discardableResult
    public func queueProgressUpdate(
        bookId: String,
        progress: ReaderProgress,
        epsilon: Double = ProgressPersistence.PROGRESS_PERCENT_EPSILON
    ) -> Bool {
        guard let existingBook = books.first(where: { $0.id == bookId }) else {
            return false
        }

        let currentEffective = pendingProgressUpdates[bookId] ?? existingBook.progress
        if let currentEffective,
           !ProgressPersistence.shouldUpdateProgressState(current: currentEffective, next: progress, epsilon: epsilon) {
            return false
        }

        let lastSavedPercent = lastPersistedPercentByBookId[bookId] ?? existingBook.progress?.percent ?? -1.0
        let anchorChanged: Bool
        if let currentEffective {
            anchorChanged =
                currentEffective.current != progress.current ||
                currentEffective.total != progress.total ||
                currentEffective.kind != progress.kind ||
                currentEffective.chapterId != progress.chapterId ||
                currentEffective.chapterOffset != progress.chapterOffset ||
                currentEffective.pageIndex != progress.pageIndex ||
                currentEffective.pageOffset != progress.pageOffset
        } else {
            anchorChanged = true
        }

        guard anchorChanged || ProgressPersistence.shouldPersistProgress(
            lastSavedPercent: lastSavedPercent,
            pending: progress,
            epsilon: epsilon
        ) else {
            return false
        }

        pendingProgressUpdates[bookId] = progress
        scheduleDebouncedFlush()
        return true
    }

    /// Immediately flushes all queued progress updates to disk.
    public func flushProgressUpdates() throws {
        progressFlushTask?.cancel()
        progressFlushTask = nil

        guard !pendingProgressUpdates.isEmpty else { return }
        let updates = pendingProgressUpdates
        pendingProgressUpdates.removeAll()

        var didModify = false
        for idx in books.indices {
            let id = books[idx].id
            if let nextProgress = updates[id] {
                books[idx].progress = nextProgress
                lastPersistedPercentByBookId[id] = nextProgress.percent
                didModify = true
            }
        }

        if didModify {
            try persistNow()
        }
    }

    /// Immediately flushes progress when a book is closed.
    public func handleBookClose(bookId: String) throws {
        guard pendingProgressUpdates[bookId] != nil else { return }
        try flushProgressUpdates()
    }

    /// Immediately flushes all pending progress updates on app termination.
    public func handleAppTermination() throws {
        try flushProgressUpdates()
    }

    // MARK: - Bookmarks CRUD

    @discardableResult
    public func saveBookmark(bookId: String, bookmark: Bookmark) throws -> BookRecord? {
        guard let idx = books.firstIndex(where: { $0.id == bookId }) else { return nil }
        if let existingIdx = books[idx].bookmarks.firstIndex(where: { $0.id == bookmark.id }) {
            books[idx].bookmarks[existingIdx] = bookmark
        } else {
            books[idx].bookmarks.insert(bookmark, at: 0)
        }
        try persistNow()
        return book(id: bookId)
    }

    @discardableResult
    public func updateBookmark(
        bookId: String,
        bookmarkId: String,
        label: String? = nil,
        note: String? = nil,
        progress: ReaderProgress? = nil
    ) throws -> BookRecord? {
        guard let bookIdx = books.firstIndex(where: { $0.id == bookId }),
              let bmIdx = books[bookIdx].bookmarks.firstIndex(where: { $0.id == bookmarkId }) else {
            return nil
        }
        if let label {
            books[bookIdx].bookmarks[bmIdx].label = label
        }
        if let note {
            books[bookIdx].bookmarks[bmIdx].note = note
        }
        if let progress {
            books[bookIdx].bookmarks[bmIdx].progress = progress
        }
        try persistNow()
        return book(id: bookId)
    }

    @discardableResult
    public func removeBookmarks(bookId: String, bookmarkIds: [String]) throws -> BookRecord? {
        guard let bookIdx = books.firstIndex(where: { $0.id == bookId }) else { return nil }
        let idSet = Set(bookmarkIds)
        books[bookIdx].bookmarks.removeAll { idSet.contains($0.id) }
        try persistNow()
        return book(id: bookId)
    }

    // MARK: - Highlights CRUD

    @discardableResult
    public func saveHighlight(bookId: String, highlight: Highlight) throws -> BookRecord? {
        guard let idx = books.firstIndex(where: { $0.id == bookId }) else { return nil }
        if let existingIdx = books[idx].highlights.firstIndex(where: { $0.id == highlight.id }) {
            books[idx].highlights[existingIdx] = highlight
        } else {
            books[idx].highlights.append(highlight)
        }
        try persistNow()
        return book(id: bookId)
    }

    @discardableResult
    public func updateHighlight(
        bookId: String,
        highlightId: String,
        color: HighlightColor? = nil,
        note: String? = nil
    ) throws -> BookRecord? {
        guard let bookIdx = books.firstIndex(where: { $0.id == bookId }),
              let hlIdx = books[bookIdx].highlights.firstIndex(where: { $0.id == highlightId }) else {
            return nil
        }
        if let color {
            books[bookIdx].highlights[hlIdx].color = color
        }
        if let note {
            books[bookIdx].highlights[hlIdx].note = note
        }
        try persistNow()
        return book(id: bookId)
    }

    @discardableResult
    public func removeHighlights(bookId: String, highlightIds: [String]) throws -> BookRecord? {
        guard let bookIdx = books.firstIndex(where: { $0.id == bookId }) else { return nil }
        let idSet = Set(highlightIds)
        books[bookIdx].highlights.removeAll { idSet.contains($0.id) }
        try persistNow()
        return book(id: bookId)
    }

    // MARK: - Private Helpers

    private func scheduleDebouncedFlush() {
        progressFlushTask?.cancel()
        let delayNanos = UInt64(max(0, progressDebounceInterval) * 1_000_000_000)
        progressFlushTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: delayNanos)
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            try? await self.flushProgressUpdates()
        }
    }

    private func mergedBooksWithPendingProgress() -> [BookRecord] {
        guard !pendingProgressUpdates.isEmpty else { return books }
        return books.map { book in
            guard let pending = pendingProgressUpdates[book.id] else { return book }
            var copy = book
            copy.progress = pending
            return copy
        }
    }

    private func decodeStoreData(_ data: Data) throws {
        guard let rawObject = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(
                domain: "NatsuLibraryEngine",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Root JSON value must be an object"]
            )
        }

        if let booksObj = rawObject["books"] {
            let booksData = try JSONSerialization.data(withJSONObject: booksObj)
            self.books = try decoder.decode([BookRecord].self, from: booksData)
        } else {
            self.books = []
        }

        if let collectionsObj = rawObject["collections"] {
            let collectionsData = try JSONSerialization.data(withJSONObject: collectionsObj)
            self.collections = try decoder.decode([Collection].self, from: collectionsData)
        } else {
            self.collections = []
        }

        // Preserve any extra top-level keys (preferences, zlibCache, etc.) for Electron compatibility.
        var preserved: [String: Data] = [:]
        for (key, value) in rawObject where key != "books" && key != "collections" {
            if JSONSerialization.isValidJSONObject(value) {
                preserved[key] = try JSONSerialization.data(withJSONObject: value)
            } else {
                preserved[key] = try JSONSerialization.data(withJSONObject: [value])
            }
        }
        self.preservedTopLevelJSON = preserved

        self.lastPersistedPercentByBookId = Dictionary(
            uniqueKeysWithValues: books.compactMap { book in
                book.progress.map { (book.id, $0.percent) }
            }
        )
    }

    private func encodeStoreData() throws -> Data {
        var root: [String: Any] = [:]

        for (key, rawData) in preservedTopLevelJSON {
            if let obj = try? JSONSerialization.jsonObject(with: rawData) {
                root[key] = obj
            }
        }

        let booksData = try encoder.encode(books)
        let collectionsData = try encoder.encode(collections)
        root["books"] = try JSONSerialization.jsonObject(with: booksData)
        root["collections"] = try JSONSerialization.jsonObject(with: collectionsData)

        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    private func persistNow() throws {
        let fm = FileManager.default
        let directory = storeURL.deletingLastPathComponent()
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)

        let data = try encodeStoreData()
        try data.write(to: storeURL, options: [.atomic])
        diskWriteCount += 1
    }
}
