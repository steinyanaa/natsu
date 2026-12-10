import Foundation

public enum NatsuStoreError: Error, LocalizedError {
    case unsupportedBookFormat(URL)
    case invalidBackupData

    public var errorDescription: String? {
        switch self {
        case .unsupportedBookFormat(let url):
            return "Unsupported book format: \(url.lastPathComponent)"
        case .invalidBackupData:
            return "Backup JSON is invalid or missing a books array."
        }
    }
}

/// Tolerant JSON-backed Natsu library and reading session store mirroring
/// Electron's `natsu.json`, `natsu-sessions.json`, `library/`, and `covers/` layout.
public final class NatsuStore: @unchecked Sendable {
    public let paths: NatsuPaths
    public let progressDebounceInterval: TimeInterval

    private let queue = DispatchQueue(label: "com.natsu.core.store")
    private var storeFile: NatsuStoreFile
    private var sessionsFile: SessionsStoreFile
    private var pendingProgressUpdates: [String: ReaderProgress] = [:]
    private var progressFlushWorkItem: DispatchWorkItem?
    private var onProgressFlushError: ((Error) -> Void)?

    public convenience init(
        appName: String = "Natsu",
        progressDebounceInterval: TimeInterval = 5.0
    ) throws {
        let paths = try NatsuPaths.defaultApplicationSupport(appName: appName)
        try self.init(paths: paths, progressDebounceInterval: progressDebounceInterval)
    }

    public convenience init(
        baseDirectory: URL,
        progressDebounceInterval: TimeInterval = 5.0
    ) throws {
        try self.init(
            paths: NatsuPaths(baseDirectory: baseDirectory),
            progressDebounceInterval: progressDebounceInterval
        )
    }

    public init(
        paths: NatsuPaths,
        progressDebounceInterval: TimeInterval = 5.0
    ) throws {
        self.paths = paths
        self.progressDebounceInterval = progressDebounceInterval
        self.storeFile = try Self.loadStoreFile(from: paths.storeFileURL)
        self.sessionsFile = try Self.loadSessionsFile(from: paths.sessionsFileURL)

        // Automatically migrate any legacy inline readingSessions out of books[]
        // into natsu-sessions.json on load (idempotent and non-destructive).
        _ = try migrateSessionsOutOfBooks()
    }

    deinit {
        flushProgressUpdates()
    }

    // MARK: - Loading & Atomic Saving

    private static func loadStoreFile(from url: URL) throws -> NatsuStoreFile {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return NatsuStoreFile()
        }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        return try decoder.decode(NatsuStoreFile.self, from: data)
    }

    private static func loadSessionsFile(from url: URL) throws -> SessionsStoreFile {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return SessionsStoreFile()
        }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        return try decoder.decode(SessionsStoreFile.self, from: data)
    }

    private func persistStoreLocked() throws {
        try AtomicFileWriter.writeJSON(storeFile, to: paths.storeFileURL)
    }

    private func persistSessionsLocked() throws {
        try AtomicFileWriter.writeJSON(sessionsFile, to: paths.sessionsFileURL)
    }

    // MARK: - Books

    public var books: [BookRecord] {
        queue.sync {
            storeFile.books.map { book in
                if let pending = pendingProgressUpdates[book.id] {
                    var copy = book
                    copy.progress = pending
                    return copy
                }
                return book
            }
        }
    }

    public func book(id: String) -> BookRecord? {
        queue.sync {
            guard var found = storeFile.books.first(where: { $0.id == id }) else {
                return nil
            }
            if let pending = pendingProgressUpdates[id] {
                found.progress = pending
            }
            return found
        }
    }

    /// Resolves the native `file://` URL for a book record.
    public func bookFileURL(for book: BookRecord) -> URL {
        paths.resolveBookFileURL(for: book)
    }

    /// Resolves the native `file://` URL for a book ID if present in the store.
    public func bookFileURL(for bookId: String) -> URL? {
        guard let record = book(id: bookId) else { return nil }
        return paths.resolveBookFileURL(for: record)
    }

    /// Imports a book file by computing its SHA-256 hash, deduplicating against existing books,
    /// deriving a 20-character hex ID, copying to `library/<id>.<format>`, and persisting atomically.
    @discardableResult
    public func importBook(from fileURL: URL) throws -> BookRecord? {
        guard let format = BookFormat.from(fileURL: fileURL) else {
            return nil
        }

        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        let hash = try SHA256Hasher.hashFile(at: fileURL)

        return try queue.sync {
            if let existing = storeFile.books.first(where: { $0.hash == hash }) {
                return existing
            }

            _ = try paths.ensureLibraryDirectory()
            let id = SHA256Hasher.bookID(fromHash: hash)
            let destinationURL = paths.libraryFileURL(id: id, format: format)

            let fm = FileManager.default
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            try fm.copyItem(at: fileURL, to: destinationURL)

            let record = BookRecord(
                id: id,
                hash: hash,
                title: BookFormat.title(from: fileURL),
                format: format,
                fileName: fileURL.lastPathComponent,
                filePath: destinationURL.path,
                size: size,
                importedAt: NatsuDateFormatter.iso8601String(),
                bookmarks: [],
                highlights: [],
                coverSeed: SHA256Hasher.seedFromHash(hash)
            )

            storeFile.books.insert(record, at: 0)
            try persistStoreLocked()
            return record
        }
    }

    @discardableResult
    public func updateBook(id: String, updater: (inout BookRecord) -> Void) throws -> BookRecord? {
        try queue.sync {
            guard let index = storeFile.books.firstIndex(where: { $0.id == id }) else {
                return nil
            }
            var updated = storeFile.books[index]
            if let pending = pendingProgressUpdates[id] {
                updated.progress = pending
            }
            updater(&updated)
            storeFile.books[index] = updated
            try persistStoreLocked()
            return updated
        }
    }

    @discardableResult
    public func updateBookTags(bookId: String, tags: [String]) throws -> BookRecord? {
        try updateBook(id: bookId) { book in
            book.tags = tags
        }
    }

    @discardableResult
    public func saveBookmark(bookId: String, bookmark: Bookmark) throws -> BookRecord? {
        try updateBook(id: bookId) { book in
            book.bookmarks.insert(bookmark, at: 0)
            if book.bookmarks.count > 200 {
                book.bookmarks = Array(book.bookmarks.prefix(200))
            }
        }
    }

    @discardableResult
    public func removeBookmarks(bookId: String, bookmarkIds: Set<String>) throws -> BookRecord? {
        try updateBook(id: bookId) { book in
            book.bookmarks.removeAll { bookmarkIds.contains($0.id) }
        }
    }

    @discardableResult
    public func saveHighlight(bookId: String, highlight: Highlight) throws -> BookRecord? {
        try updateBook(id: bookId) { book in
            book.highlights.append(highlight)
        }
    }

    @discardableResult
    public func removeHighlights(bookId: String, highlightIds: Set<String>) throws -> BookRecord? {
        try updateBook(id: bookId) { book in
            book.highlights.removeAll { highlightIds.contains($0.id) }
        }
    }

    @discardableResult
    public func removeBook(id: String, deleteFiles: Bool = true) throws -> [BookRecord] {
        try queue.sync {
            if deleteFiles, let book = storeFile.books.first(where: { $0.id == id }) {
                let fileURL = paths.resolveBookFileURL(for: book)
                try? FileManager.default.removeItem(at: fileURL)
                try? FileManager.default.removeItem(at: paths.coverFileURL(for: book.id))
            }
            pendingProgressUpdates.removeValue(forKey: id)
            storeFile.books.removeAll { $0.id == id }
            try persistStoreLocked()
            return storeFile.books
        }
    }

    // MARK: - Covers (Native File URLs)

    public func coverFileURL(for bookId: String) -> URL {
        paths.coverFileURL(for: bookId)
    }

    public func hasCover(for bookId: String) -> Bool {
        FileManager.default.fileExists(atPath: paths.coverFileURL(for: bookId).path)
    }

    public func existingCoverFileURL(for bookId: String) -> URL? {
        let url = paths.coverFileURL(for: bookId)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    @discardableResult
    public func saveCover(for bookId: String, data: Data) throws -> URL {
        _ = try paths.ensureCoversDirectory()
        let url = paths.coverFileURL(for: bookId)
        try AtomicFileWriter.write(data, to: url)
        return url
    }

    // MARK: - Debounced Progress Updates

    public var hasPendingProgressUpdates: Bool {
        queue.sync { !pendingProgressUpdates.isEmpty }
    }

    /// Buffers a progress update and debounces the disk write by `progressDebounceInterval`
    /// (default 5 seconds), matching `electron/services/library.ts:L10-L33`.
    public func queueProgressUpdate(
        bookId: String,
        progress: ReaderProgress,
        onError: ((Error) -> Void)? = nil
    ) {
        queue.sync {
            pendingProgressUpdates[bookId] = progress
            if let onError {
                self.onProgressFlushError = onError
            }
            progressFlushWorkItem?.cancel()

            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                do {
                    try self.flushProgressUpdatesLocked()
                } catch {
                    self.onProgressFlushError?(error)
                }
            }
            progressFlushWorkItem = workItem
            queue.asyncAfter(deadline: .now() + progressDebounceInterval, execute: workItem)
        }
    }

    /// Synchronous flush hook for app termination (e.g. `applicationWillTerminate`),
    /// matching `electron/main.ts:L77-L79`.
    public func flushProgressUpdates() {
        queue.sync {
            do {
                try flushProgressUpdatesLocked()
            } catch {
                onProgressFlushError?(error)
            }
        }
    }

    /// Throwing variant of `flushProgressUpdates()` for callers that want explicit error handling.
    public func flushProgressUpdatesThrowing() throws {
        try queue.sync {
            try flushProgressUpdatesLocked()
        }
    }

    private func flushProgressUpdatesLocked() throws {
        progressFlushWorkItem?.cancel()
        progressFlushWorkItem = nil

        guard !pendingProgressUpdates.isEmpty else { return }
        let updates = pendingProgressUpdates
        pendingProgressUpdates.removeAll()

        var changed = false
        for index in storeFile.books.indices {
            let id = storeFile.books[index].id
            if let progress = updates[id] {
                storeFile.books[index].progress = progress
                changed = true
            }
        }

        if changed {
            try persistStoreLocked()
        }
    }

    // MARK: - Reading Sessions

    public func sessions(for bookId: String) -> [ReadingSession] {
        queue.sync {
            sessionsFile.sessions[bookId] ?? []
        }
    }

    public func allSessions() -> [String: [ReadingSession]] {
        queue.sync {
            sessionsFile.sessions
        }
    }

    @discardableResult
    public func appendSession(_ session: ReadingSession, for bookId: String) throws -> [ReadingSession] {
        try queue.sync {
            let existing = sessionsFile.sessions[bookId] ?? []
            let merged = SessionMerger.merge(existing: existing, incoming: [session])
            sessionsFile.sessions[bookId] = merged
            try persistSessionsLocked()
            return merged
        }
    }

    public func setSessions(_ sessions: [ReadingSession], for bookId: String) throws {
        try queue.sync {
            sessionsFile.sessions[bookId] = Array(sessions.suffix(SessionMerger.sessionCap))
            try persistSessionsLocked()
        }
    }

    public func deleteSessions(for bookId: String) throws {
        try queue.sync {
            if sessionsFile.sessions.removeValue(forKey: bookId) != nil {
                try persistSessionsLocked()
            }
        }
    }

    /// One-time, idempotent migration moving inline `readingSessions` out of `books[]`
    /// into `natsu-sessions.json` and clearing them on `books[]`,
    /// matching `electron/services/store.ts:L350-L373`.
    @discardableResult
    public func migrateSessionsOutOfBooks() throws -> Int {
        try queue.sync {
            var migratedCount = 0
            var touched = false

            for index in storeFile.books.indices {
                guard let inline = storeFile.books[index].readingSessions, !inline.isEmpty else {
                    continue
                }
                let bookId = storeFile.books[index].id
                let merged = SessionMerger.merge(
                    existing: sessionsFile.sessions[bookId] ?? [],
                    incoming: inline
                )
                sessionsFile.sessions[bookId] = merged
                storeFile.books[index].readingSessions = []
                migratedCount += 1
                touched = true
            }

            if touched {
                try persistSessionsLocked()
                try persistStoreLocked()
            }

            return migratedCount
        }
    }

    // MARK: - Preferences

    public var preferences: ReaderPreferences {
        queue.sync { storeFile.preferences }
    }

    @discardableResult
    public func updatePreferences(_ patch: PartialReaderPreferences) throws -> ReaderPreferences {
        try queue.sync {
            let overlaid = PreferencesMigrator.overlay(base: storeFile.preferences, incoming: patch)
            let normalized = PreferencesMigrator.normalize(PreferencesMigrator.migrate(overlaid))
            storeFile.preferences = normalized
            try persistStoreLocked()
            return normalized
        }
    }

    // MARK: - Collections

    public var collections: [Collection] {
        queue.sync { storeFile.collections }
    }

    @discardableResult
    public func saveCollection(_ collection: Collection) throws -> [Collection] {
        try queue.sync {
            if let index = storeFile.collections.firstIndex(where: { $0.id == collection.id }) {
                storeFile.collections[index] = collection
            } else {
                storeFile.collections.append(collection)
            }
            try persistStoreLocked()
            return storeFile.collections
        }
    }

    @discardableResult
    public func removeCollection(id: String) throws -> [Collection] {
        try queue.sync {
            storeFile.collections.removeAll { $0.id == id }
            try persistStoreLocked()
            return storeFile.collections
        }
    }

    @discardableResult
    public func addBook(_ bookId: String, toCollection collectionId: String) throws -> [Collection] {
        try queue.sync {
            if let index = storeFile.collections.firstIndex(where: { $0.id == collectionId }) {
                if !storeFile.collections[index].bookIds.contains(bookId) {
                    storeFile.collections[index].bookIds.append(bookId)
                    try persistStoreLocked()
                }
            }
            return storeFile.collections
        }
    }

    @discardableResult
    public func removeBook(_ bookId: String, fromCollection collectionId: String) throws -> [Collection] {
        try queue.sync {
            if let index = storeFile.collections.firstIndex(where: { $0.id == collectionId }) {
                storeFile.collections[index].bookIds.removeAll { $0 == bookId }
                try persistStoreLocked()
            }
            return storeFile.collections
        }
    }

    public static func mergeCollections(
        existing: [Collection],
        incoming: [Collection]
    ) -> [Collection] {
        var byId: [String: Collection] = [:]
        var order: [String] = []

        func dedupe(_ ids: [String]) -> [String] {
            var seen = Set<String>()
            var result: [String] = []
            for id in ids where !id.isEmpty && !seen.contains(id) {
                seen.insert(id)
                result.append(id)
            }
            return result
        }

        for col in existing {
            let trimmedId = col.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedId.isEmpty else { continue }
            var normalized = col
            normalized.bookIds = dedupe(col.bookIds)
            byId[trimmedId] = normalized
            order.append(trimmedId)
        }

        for col in incoming {
            let trimmedId = col.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedId.isEmpty else { continue }
            let incomingBookIds = dedupe(col.bookIds)
            if var current = byId[trimmedId] {
                let trimmedName = col.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedName.isEmpty {
                    current.name = trimmedName
                }
                if let color = col.color {
                    current.color = color
                }
                if current.createdAt.isEmpty && !col.createdAt.isEmpty {
                    current.createdAt = col.createdAt
                }
                current.bookIds = dedupe(current.bookIds + incomingBookIds)
                for (k, v) in col.unknownFields {
                    current.unknownFields[k] = v
                }
                byId[trimmedId] = current
            } else {
                var inserted = col
                inserted.id = trimmedId
                inserted.bookIds = incomingBookIds
                if inserted.createdAt.isEmpty {
                    inserted.createdAt = NatsuDateFormatter.iso8601String()
                }
                byId[trimmedId] = inserted
                order.append(trimmedId)
            }
        }

        return order.compactMap { byId[$0] }
    }

    // MARK: - Backup Export & Import

    /// Builds a version 1 backup payload with re-attached `readingSessions`, `preferences`,
    /// and `collections`. Never includes local `filePath` values.
    public func exportBackup() -> LibraryBackup {
        queue.sync {
            try? flushProgressUpdatesLocked()
            let backupBooks = storeFile.books.map { book in
                book.toBackupRecord(sessions: sessionsFile.sessions[book.id] ?? [])
            }
            return LibraryBackup(
                version: 1,
                books: backupBooks,
                preferences: storeFile.preferences.toPartial(),
                collections: storeFile.collections
            )
        }
    }

    public func exportBackupData() throws -> Data {
        let backup = exportBackup()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(backup)
    }

    public func exportBackup(to url: URL) throws {
        let data = try exportBackupData()
        try AtomicFileWriter.write(data, to: url)
    }

    /// Imports a backup payload, merging books by SHA-256 hash without duplicating books or sessions,
    /// migrating preferences to version 6, and merging optional `collections` by collection ID.
    /// Backward-compatible with version 1 backups that omit `collections`.
    public func importBackup(_ backup: LibraryBackup) throws {
        try queue.sync {
            try flushProgressUpdatesLocked()

            var indexByHash: [String: Int] = [:]
            for (idx, book) in storeFile.books.enumerated() where !book.hash.isEmpty {
                indexByHash[book.hash] = idx
            }

            var sessionsChanged = false

            for imported in backup.books {
                guard !imported.hash.isEmpty, !imported.id.isEmpty else { continue }

                if let existingIndex = indexByHash[imported.hash] {
                    var match = storeFile.books[existingIndex]
                    if !imported.bookmarks.isEmpty {
                        match.bookmarks = imported.bookmarks
                    }
                    if !imported.highlights.isEmpty {
                        match.highlights = imported.highlights
                    }
                    if let progress = imported.progress {
                        match.progress = progress
                    }
                    if let tags = imported.tags {
                        match.tags = tags
                    }
                    if let prefs = imported.preferences {
                        match.preferences = prefs
                    }
                    if let author = imported.author {
                        match.author = author
                    }
                    if let lastOpenedAt = imported.lastOpenedAt {
                        match.lastOpenedAt = lastOpenedAt
                    }
                    for (k, v) in imported.unknownFields {
                        match.unknownFields[k] = v
                    }
                    storeFile.books[existingIndex] = match

                    if let importedSessions = imported.readingSessions, !importedSessions.isEmpty {
                        let merged = SessionMerger.merge(
                            existing: sessionsFile.sessions[match.id] ?? [],
                            incoming: importedSessions
                        )
                        sessionsFile.sessions[match.id] = merged
                        sessionsChanged = true
                    }
                } else {
                    let newRecord = BookRecord(
                        id: imported.id,
                        hash: imported.hash,
                        title: imported.title,
                        author: imported.author,
                        format: imported.format,
                        fileName: imported.fileName,
                        filePath: nil,
                        size: imported.size,
                        importedAt: imported.importedAt,
                        lastOpenedAt: imported.lastOpenedAt,
                        progress: imported.progress,
                        bookmarks: imported.bookmarks,
                        highlights: imported.highlights,
                        preferences: imported.preferences,
                        coverSeed: imported.coverSeed,
                        readingSessions: [],
                        tags: imported.tags,
                        unknownFields: imported.unknownFields
                    )
                    storeFile.books.append(newRecord)
                    indexByHash[imported.hash] = storeFile.books.count - 1

                    if let importedSessions = imported.readingSessions, !importedSessions.isEmpty {
                        let merged = SessionMerger.merge(
                            existing: sessionsFile.sessions[newRecord.id] ?? [],
                            incoming: importedSessions
                        )
                        sessionsFile.sessions[newRecord.id] = merged
                        sessionsChanged = true
                    }
                }
            }

            if let importedPrefs = backup.preferences {
                let overlaid = PreferencesMigrator.overlay(
                    base: storeFile.preferences,
                    incoming: importedPrefs
                )
                storeFile.preferences = PreferencesMigrator.normalize(
                    PreferencesMigrator.migrate(overlaid)
                )
            }

            if let importedCollections = backup.collections {
                storeFile.collections = Self.mergeCollections(
                    existing: storeFile.collections,
                    incoming: importedCollections
                )
            }

            if sessionsChanged {
                try persistSessionsLocked()
            }
            try persistStoreLocked()
        }
    }

    public func importBackup(from data: Data) throws {
        // Validate that top-level JSON is an object containing a `books` array.
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["books"] is [Any] else {
            throw NatsuStoreError.invalidBackupData
        }
        let backup = try JSONDecoder().decode(LibraryBackup.self, from: data)
        try importBackup(backup)
    }

    public func importBackup(from url: URL) throws {
        let data = try Data(contentsOf: url)
        try importBackup(from: data)
    }
}
