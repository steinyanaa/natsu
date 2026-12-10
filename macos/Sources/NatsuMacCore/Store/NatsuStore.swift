import Foundation
import Observation

/// Coordinates open Reader windows so reopening an already-open `BookRecord.ID`
/// focuses the existing window/tab instead of spawning a duplicate editor.
@MainActor
public final class WindowFocusCoordinator {
    private var focusHandlers: [BookRecord.ID: () -> Void] = [:]
    private var libraryFocusHandler: (() -> Void)?

    public init() {}

    public var openBookIDs: Set<BookRecord.ID> {
        Set(focusHandlers.keys)
    }

    public func registerReader(bookID: BookRecord.ID, focusHandler: @escaping () -> Void) {
        focusHandlers[bookID] = focusHandler
    }

    public func unregisterReader(bookID: BookRecord.ID) {
        focusHandlers.removeValue(forKey: bookID)
    }

    public func registerLibrary(focusHandler: @escaping () -> Void) {
        libraryFocusHandler = focusHandler
    }

    public func unregisterLibrary() {
        libraryFocusHandler = nil
    }

    /// Returns `true` if an existing Reader window for `bookID` was focused.
    @discardableResult
    public func focusReaderIfOpen(bookID: BookRecord.ID) -> Bool {
        guard let focus = focusHandlers[bookID] else { return false }
        focus()
        return true
    }

    @discardableResult
    public func focusLibraryIfOpen() -> Bool {
        guard let focus = libraryFocusHandler else { return false }
        focus()
        return true
    }
}

/// Shared observable application store synchronized across all Library, Reader, and Settings scenes.
@Observable
@MainActor
public final class NatsuStore {
    public var books: [BookRecord]
    public var collections: [BookCollection]
    public var preferences: ReaderPreferences
    public var readingSessions: [ReadingSession]
    public var openBookIDs: Set<BookRecord.ID> = []

    // Global overlay state accessible from both Library and Reader windows
    public var isCommandPalettePresented: Bool = false
    public var isShortcutSheetPresented: Bool = false
    public var isNewCollectionSheetPresented: Bool = false
    public var isOnlineSearchSheetPresented: Bool = false
    public var statusBannerMessage: String?

    public let windowCoordinator = WindowFocusCoordinator()
    public let readerEngine: any ReaderEngineProtocol

    private let persistenceURL: URL?

    public init(
        books: [BookRecord] = NatsuStore.sampleBooks(),
        collections: [BookCollection] = NatsuStore.sampleCollections(),
        preferences: ReaderPreferences = ReaderPreferences(),
        readingSessions: [ReadingSession] = NatsuStore.sampleSessions(),
        readerEngine: any ReaderEngineProtocol = DefaultReaderEngine(),
        persistenceURL: URL? = nil
    ) {
        self.books = books
        self.collections = collections
        self.preferences = preferences
        self.readingSessions = readingSessions
        self.readerEngine = readerEngine
        self.persistenceURL = persistenceURL
    }

    // MARK: - Window Lifecycle & Multi-Window Coordination

    public func registerOpenReader(bookID: BookRecord.ID, focusHandler: @escaping () -> Void) {
        windowCoordinator.registerReader(bookID: bookID, focusHandler: focusHandler)
        openBookIDs = windowCoordinator.openBookIDs
        markBookOpened(bookID)
    }

    public func unregisterOpenReader(bookID: BookRecord.ID) {
        windowCoordinator.unregisterReader(bookID: bookID)
        openBookIDs = windowCoordinator.openBookIDs
    }

    /// Opens a book in its Reader window, or focuses the existing window if already open.
    public func openOrFocusBook(
        _ bookID: BookRecord.ID,
        openNewWindow: (BookRecord.ID) -> Void
    ) {
        markBookOpened(bookID)
        if !windowCoordinator.focusReaderIfOpen(bookID: bookID) {
            openNewWindow(bookID)
        }
    }

    public func markBookOpened(_ bookID: BookRecord.ID, at date: Date = Date()) {
        guard let index = books.firstIndex(where: { $0.id == bookID }) else { return }
        books[index].lastOpenedAt = date
    }

    public func book(for id: BookRecord.ID) -> BookRecord? {
        books.first(where: { $0.id == id })
    }

    // MARK: - Library Querying & Filtering

    public var continueReadingBook: BookRecord? {
        books
            .filter { $0.lastOpenedAt != nil || ($0.progress?.percent ?? 0) > 0 }
            .sorted { ($0.lastOpenedAt ?? $0.importedAt) > ($1.lastOpenedAt ?? $1.importedAt) }
            .first
    }

    public func filteredBooks(
        destination: LibrarySidebarDestination,
        formatFilter: BookFormatFilter,
        searchQuery: String,
        sort: LibrarySortOption
    ) -> [BookRecord] {
        var result = books

        switch destination {
        case .library:
            break
        case .recent:
            result = result.filter { $0.lastOpenedAt != nil || ($0.progress?.percent ?? 0) > 0 }
        case .stats:
            return []
        case .collection(let collectionID):
            if let col = collections.first(where: { $0.id == collectionID }) {
                let idSet = Set(col.bookIds)
                result = result.filter { idSet.contains($0.id) }
            }
        }

        result = result.filter { formatFilter.matches($0.format) }

        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !trimmed.isEmpty {
            result = result.filter {
                $0.title.lowercased().contains(trimmed)
                || ($0.author?.lowercased().contains(trimmed) ?? false)
                || $0.format.rawValue.lowercased().contains(trimmed)
            }
        }

        switch sort {
        case .recent:
            result.sort { ($0.lastOpenedAt ?? $0.importedAt) > ($1.lastOpenedAt ?? $1.importedAt) }
        case .title:
            result.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .author:
            result.sort { ($0.author ?? "").localizedCaseInsensitiveCompare($1.author ?? "") == .orderedAscending }
        case .progress:
            result.sort { $0.progressPercent > $1.progressPercent }
        case .fileSize:
            result.sort { $0.size > $1.size }
        }

        return result
    }

    // MARK: - Finder open-file & Local Import

    /// Imports supported book files from Finder/Dock/NSOpenPanel and returns imported or matched book IDs.
    @discardableResult
    public func importFileURLs(_ urls: [URL]) -> [BookRecord.ID] {
        var importedIDs: [BookRecord.ID] = []

        for url in urls {
            guard let format = BookFormat.from(fileExtension: url.pathExtension) else {
                continue
            }

            let standardized = url.standardizedFileURL
            if let existing = books.first(where: { $0.fileURL?.standardizedFileURL == standardized }) {
                importedIDs.append(existing.id)
                continue
            }

            let fileSize = (try? standardized.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
            let title = standardized.deletingPathExtension().lastPathComponent
            let hash = "\(standardized.lastPathComponent)-\(fileSize)"
            let newBook = BookRecord(
                hash: hash,
                title: title,
                author: nil,
                format: format,
                fileName: standardized.lastPathComponent,
                fileURL: standardized,
                size: fileSize,
                importedAt: Date(),
                lastOpenedAt: Date(),
                progress: ReaderProgress(kind: format.category == .novels ? .epub : .page, current: 1, total: 100, percent: 0),
                coverSeed: abs(title.hashValue)
            )
            books.insert(newBook, at: 0)
            importedIDs.append(newBook.id)
        }

        return importedIDs
    }

    /// Handles Finder double-click or Dock drop: imports if needed, then opens or focuses each Reader window.
    public func handleOpenFileURLs(
        _ urls: [URL],
        openNewWindow: (BookRecord.ID) -> Void
    ) {
        let ids = importFileURLs(urls)
        for id in ids {
            openOrFocusBook(id, openNewWindow: openNewWindow)
        }
    }

    // MARK: - Synchronized Progress, Bookmarks, Highlights & Collections

    public func updateProgress(for bookID: BookRecord.ID, progress: ReaderProgress) {
        guard let index = books.firstIndex(where: { $0.id == bookID }) else { return }
        books[index].progress = progress
        books[index].lastOpenedAt = Date()
    }

    public func addBookmark(for bookID: BookRecord.ID, label: String, progress: ReaderProgress, note: String? = nil) {
        guard let index = books.firstIndex(where: { $0.id == bookID }) else { return }
        let bookmark = Bookmark(label: label, progress: progress, note: note)
        books[index].bookmarks.insert(bookmark, at: 0)
    }

    public func removeBookmark(for bookID: BookRecord.ID, bookmarkID: Bookmark.ID) {
        guard let index = books.firstIndex(where: { $0.id == bookID }) else { return }
        books[index].bookmarks.removeAll { $0.id == bookmarkID }
    }

    public func addHighlight(
        for bookID: BookRecord.ID,
        chapterId: String,
        selectedText: String,
        color: HighlightColor = .yellow,
        note: String? = nil
    ) {
        guard let index = books.firstIndex(where: { $0.id == bookID }) else { return }
        let highlight = Highlight(
            chapterId: chapterId,
            selectedText: selectedText,
            color: color,
            note: note
        )
        books[index].highlights.insert(highlight, at: 0)
    }

    public func removeHighlight(for bookID: BookRecord.ID, highlightID: Highlight.ID) {
        guard let index = books.firstIndex(where: { $0.id == bookID }) else { return }
        books[index].highlights.removeAll { $0.id == highlightID }
    }

    @discardableResult
    public func createCollection(name: String, symbolName: String = "folder") -> BookCollection? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let collection = BookCollection(name: trimmed, symbolName: symbolName)
        collections.append(collection)
        return collection
    }

    public func deleteCollection(_ collectionID: BookCollection.ID) {
        collections.removeAll { $0.id == collectionID }
    }

    public func toggleBook(_ bookID: BookRecord.ID, inCollection collectionID: BookCollection.ID) {
        guard let index = collections.firstIndex(where: { $0.id == collectionID }) else { return }
        if let existing = collections[index].bookIds.firstIndex(of: bookID) {
            collections[index].bookIds.remove(at: existing)
        } else {
            collections[index].bookIds.append(bookID)
        }
    }

    public func removeBook(_ bookID: BookRecord.ID) {
        books.removeAll { $0.id == bookID }
        for index in collections.indices {
            collections[index].bookIds.removeAll { $0 == bookID }
        }
    }

    // MARK: - Brightness & Preference Helpers

    public func adjustBrightness(delta: Double) {
        let updated = min(1.0, max(0.4, (preferences.brightness + delta)))
        preferences.brightness = (updated * 100).rounded() / 100
    }

    public func adjustAutoScrollSpeed(delta: Double) {
        preferences.autoScrollSpeed = min(200, max(10, preferences.autoScrollSpeed + delta))
    }

    // MARK: - Stats & Backup JSON

    public var goalStats: GoalStats {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let todayMinutes = Int(
            readingSessions
                .filter { calendar.isDate($0.start, inSameDayAs: today) }
                .reduce(0.0) { $0 + $1.durationMinutes }
                .rounded()
        )
        return GoalStats(
            todayMinutes: todayMinutes,
            dailyGoalMinutes: preferences.dailyGoalMinutes,
            streak: readingSessions.isEmpty ? 0 : 5,
            goalReachedToday: todayMinutes >= preferences.dailyGoalMinutes
        )
    }

    public var weeklyStats: [DailyReadingStat] {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        let calendar = Calendar.current
        return (0..<7).reversed().map { offset in
            let day = calendar.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
            let minutes = Int(
                readingSessions
                    .filter { calendar.isDate($0.start, inSameDayAs: day) }
                    .reduce(0.0) { $0 + $1.durationMinutes }
                    .rounded()
            )
            return DailyReadingStat(date: formatter.string(from: day), minutes: minutes)
        }
    }

    public func exportBackupJSON() throws -> Data {
        struct BackupPayload: Codable {
            let exportedAt: Date
            let books: [BookRecord]
            let collections: [BookCollection]
            let preferences: ReaderPreferences
            let readingSessions: [ReadingSession]
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(
            BackupPayload(
                exportedAt: Date(),
                books: books,
                collections: collections,
                preferences: preferences,
                readingSessions: readingSessions
            )
        )
    }

    public func importBackupJSON(_ data: Data) throws {
        struct BackupPayload: Codable {
            let books: [BookRecord]
            let collections: [BookCollection]
            let preferences: ReaderPreferences?
            let readingSessions: [ReadingSession]?
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(BackupPayload.self, from: data)

        // Merge bookmarks/highlights by book hash so local file paths stay intact
        for incoming in payload.books {
            if let idx = books.firstIndex(where: { $0.hash == incoming.hash }) {
                let existingBookmarkIDs = Set(books[idx].bookmarks.map(\.id))
                books[idx].bookmarks.append(contentsOf: incoming.bookmarks.filter { !existingBookmarkIDs.contains($0.id) })
                let existingHighlightIDs = Set(books[idx].highlights.map(\.id))
                books[idx].highlights.append(contentsOf: incoming.highlights.filter { !existingHighlightIDs.contains($0.id) })
            } else {
                books.append(incoming)
            }
        }
        if let prefs = payload.preferences {
            preferences = prefs
        }
        if let sessions = payload.readingSessions {
            readingSessions = sessions
        }
    }

    // MARK: - Sample Data (Matches Approved Design Reference)

    public static func sampleBooks() -> [BookRecord] {
        let now = Date()
        return [
            BookRecord(
                id: "book-norwegian-wood",
                hash: "sample-norwegian-wood",
                title: "Norwegian Wood",
                author: "Haruki Murakami",
                format: .epub,
                fileName: "Norwegian Wood.epub",
                size: 2_480_000,
                importedAt: now.addingTimeInterval(-86400 * 14),
                lastOpenedAt: now.addingTimeInterval(-60 * 5),
                progress: ReaderProgress(
                    kind: .epub,
                    current: 118,
                    total: 280,
                    percent: 42,
                    label: "Chapter 4 · Autumn in Tokyo",
                    chapterId: "ch-4"
                ),
                bookmarks: [
                    Bookmark(
                        id: "bm-1",
                        label: "Chapter 4 · Autumn in Tokyo (p. 118)",
                        progress: ReaderProgress(kind: .epub, current: 118, total: 280, percent: 42, chapterId: "ch-4"),
                        note: "Pressed maple leaf passage"
                    )
                ],
                highlights: [
                    Highlight(
                        id: "hl-1",
                        chapterId: "ch-4",
                        selectedText: "Words had a way of anchoring a season long after the rain had washed the streets clean.",
                        color: .blue,
                        note: "Key motif"
                    )
                ],
                coverSeed: 101
            ),
            BookRecord(
                id: "book-yotsuba-1",
                hash: "sample-yotsuba-1",
                title: "Yotsuba&! Vol. 1",
                author: "Kiyohiko Azuma",
                format: .cbz,
                fileName: "Yotsuba Vol 1.cbz",
                size: 84_200_000,
                importedAt: now.addingTimeInterval(-86400 * 10),
                lastOpenedAt: now.addingTimeInterval(-3600 * 2),
                progress: ReaderProgress(kind: .page, current: 136, total: 200, percent: 68, pageIndex: 136),
                coverSeed: 202
            ),
            BookRecord(
                id: "book-kafka-shore",
                hash: "sample-kafka-shore",
                title: "Kafka on the Shore",
                author: "Haruki Murakami",
                format: .epub,
                fileName: "Kafka on the Shore.epub",
                size: 3_120_000,
                importedAt: now.addingTimeInterval(-86400 * 8),
                lastOpenedAt: now.addingTimeInterval(-86400 * 1),
                progress: ReaderProgress(kind: .epub, current: 72, total: 480, percent: 15, label: "Chapter 2", chapterId: "ch-2"),
                coverSeed: 303
            ),
            BookRecord(
                id: "book-spice-wolf-1",
                hash: "sample-spice-wolf-1",
                title: "Spice and Wolf Vol. 1",
                author: "Isuna Hasekura",
                format: .epub,
                fileName: "Spice and Wolf Vol 1.epub",
                size: 4_550_000,
                importedAt: now.addingTimeInterval(-86400 * 20),
                lastOpenedAt: now.addingTimeInterval(-86400 * 2),
                progress: ReaderProgress(kind: .epub, current: 210, total: 250, percent: 84, label: "Chapter 5", chapterId: "ch-5"),
                coverSeed: 404
            ),
            BookRecord(
                id: "book-mushishi-3",
                hash: "sample-mushishi-3",
                title: "Mushishi Vol. 3",
                author: "Yuki Urushibara",
                format: .cbz,
                fileName: "Mushishi Vol 3.cbz",
                size: 96_500_000,
                importedAt: now.addingTimeInterval(-86400 * 6),
                lastOpenedAt: now.addingTimeInterval(-86400 * 3),
                progress: ReaderProgress(kind: .page, current: 54, total: 200, percent: 27, pageIndex: 54),
                coverSeed: 505
            ),
            BookRecord(
                id: "book-tatami-galaxy",
                hash: "sample-tatami-galaxy",
                title: "The Tatami Galaxy",
                author: "Tomihiko Morimi",
                format: .pdf,
                fileName: "The Tatami Galaxy.pdf",
                size: 12_800_000,
                importedAt: now.addingTimeInterval(-86400 * 5),
                lastOpenedAt: now.addingTimeInterval(-86400 * 4),
                progress: ReaderProgress(kind: .page, current: 143, total: 260, percent: 55, pageIndex: 143),
                coverSeed: 606
            )
        ]
    }

    public static func sampleCollections() -> [BookCollection] {
        [
            BookCollection(
                id: "col-summer",
                name: "Summer Reading",
                bookIds: ["book-norwegian-wood", "book-kafka-shore", "book-tatami-galaxy"],
                symbolName: "sun.max"
            ),
            BookCollection(
                id: "col-manga",
                name: "Manga",
                bookIds: ["book-yotsuba-1", "book-mushishi-3"],
                symbolName: "books.vertical"
            ),
            BookCollection(
                id: "col-light-novels",
                name: "Light Novels",
                bookIds: ["book-spice-wolf-1", "book-norwegian-wood"],
                symbolName: "book.closed"
            )
        ]
    }

    public static func sampleSessions() -> [ReadingSession] {
        let now = Date()
        return [
            ReadingSession(bookId: "book-norwegian-wood", start: now.addingTimeInterval(-3600), end: now.addingTimeInterval(-2100), charsRead: 4200),
            ReadingSession(bookId: "book-yotsuba-1", start: now.addingTimeInterval(-86400), end: now.addingTimeInterval(-86400 + 2400), charsRead: 1800),
            ReadingSession(bookId: "book-kafka-shore", start: now.addingTimeInterval(-86400 * 2), end: now.addingTimeInterval(-86400 * 2 + 1800), charsRead: 3100),
            ReadingSession(bookId: "book-spice-wolf-1", start: now.addingTimeInterval(-86400 * 3), end: now.addingTimeInterval(-86400 * 3 + 2700), charsRead: 5100),
            ReadingSession(bookId: "book-mushishi-3", start: now.addingTimeInterval(-86400 * 4), end: now.addingTimeInterval(-86400 * 4 + 1500), charsRead: 1400)
        ]
    }
}
