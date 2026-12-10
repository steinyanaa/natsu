import Foundation

public enum CommandPaletteActionKind: Equatable, Hashable, Sendable {
    case openBook(BookRecord.ID)
    case focusOpenWindow(BookRecord.ID)
    case focusLibrary
    case importBooks
    case openSettings
    case newCollection
    case toggleImmersive
    case toggleInspector
    case showKeyboardShortcuts
}

public struct CommandPaletteItem: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String
    public var symbolName: String
    public var badge: String?
    public var action: CommandPaletteActionKind

    public init(
        id: String,
        title: String,
        subtitle: String,
        symbolName: String,
        badge: String? = nil,
        action: CommandPaletteActionKind
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.badge = badge
        self.action = action
    }
}

/// Fuzzy search engine backing the floating Liquid Glass Command Palette (`⌘K`).
public enum CommandPaletteEngine {
    public static func search(
        query: String,
        books: [BookRecord],
        openBookIDs: Set<BookRecord.ID>,
        maxResults: Int = 10
    ) -> [CommandPaletteItem] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // 1. Books (prioritizing open windows and recently opened books)
        let sortedBooks = books.sorted { lhs, rhs in
            let lhsOpen = openBookIDs.contains(lhs.id)
            let rhsOpen = openBookIDs.contains(rhs.id)
            if lhsOpen != rhsOpen { return lhsOpen }
            return (lhs.lastOpenedAt ?? lhs.importedAt) > (rhs.lastOpenedAt ?? rhs.importedAt)
        }

        let bookItems: [CommandPaletteItem] = sortedBooks.enumerated().map { index, book in
            let isOpen = openBookIDs.contains(book.id)
            let authorPart = book.author.map { "\($0) · " } ?? ""
            let subtitle = "\(authorPart)\(book.format.displayName) · \(Int(book.progressPercent.rounded()))%"
            let shortcutHint = index == 0 ? "↵ Open" : (index < 9 ? "⌘\(index + 1)" : nil)
            return CommandPaletteItem(
                id: "book-\(book.id)",
                title: book.title,
                subtitle: isOpen ? "\(subtitle) · Open Window" : subtitle,
                symbolName: book.format.sfSymbolName,
                badge: isOpen ? "Focus" : shortcutHint,
                action: isOpen ? .focusOpenWindow(book.id) : .openBook(book.id)
            )
        }

        // 2. App & Reader Commands
        let commandItems: [CommandPaletteItem] = [
            CommandPaletteItem(
                id: "cmd-library",
                title: "Show Library Window",
                subtitle: "Switch to the main Library & Collections window",
                symbolName: "books.vertical",
                badge: "⌘0",
                action: .focusLibrary
            ),
            CommandPaletteItem(
                id: "cmd-import",
                title: "Import Books…",
                subtitle: "Add EPUB, PDF, CBZ, MOBI, or TXT files",
                symbolName: "square.and.arrow.down",
                badge: "⌘O",
                action: .importBooks
            ),
            CommandPaletteItem(
                id: "cmd-settings",
                title: "Open Settings…",
                subtitle: "Appearance, Reading, Typography, Manga & PDF, Wellness",
                symbolName: "gearshape",
                badge: "⌘,",
                action: .openSettings
            ),
            CommandPaletteItem(
                id: "cmd-new-collection",
                title: "New Collection…",
                subtitle: "Create a custom bookshelf collection",
                symbolName: "folder.badge.plus",
                badge: nil,
                action: .newCollection
            ),
            CommandPaletteItem(
                id: "cmd-immersive",
                title: "Toggle Immersive Mode",
                subtitle: "Auto-hide reader toolbar chrome",
                symbolName: "rectangle.expand.vertical",
                badge: "I",
                action: .toggleImmersive
            ),
            CommandPaletteItem(
                id: "cmd-inspector",
                title: "Toggle Reader Inspector",
                subtitle: "Show or hide Table of Contents, Bookmarks, and Notes",
                symbolName: "sidebar.trailing",
                badge: "⌥⌘I",
                action: .toggleInspector
            ),
            CommandPaletteItem(
                id: "cmd-shortcuts",
                title: "Keyboard Shortcuts",
                subtitle: "View all native macOS shortcuts",
                symbolName: "keyboard",
                badge: "⌘/",
                action: .showKeyboardShortcuts
            )
        ]

        if normalized.isEmpty {
            return Array(bookItems.prefix(maxResults))
        }

        let candidates = bookItems + commandItems
        let scored: [(item: CommandPaletteItem, score: Int)] = candidates.compactMap { item in
            let score = fuzzyScore(query: normalized, title: item.title.lowercased(), subtitle: item.subtitle.lowercased())
            return score > 0 ? (item, score) : nil
        }

        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.item.title < rhs.item.title
            }
            .prefix(maxResults)
            .map(\.item)
    }

    private static func fuzzyScore(query: String, title: String, subtitle: String) -> Int {
        if title == query { return 1000 }
        if title.hasPrefix(query) { return 800 }
        if title.contains(query) { return 600 }
        if subtitle.contains(query) { return 350 }
        if isSubsequence(query, in: title) { return 250 }
        if isSubsequence(query, in: subtitle) { return 120 }
        return 0
    }

    private static func isSubsequence(_ needle: String, in haystack: String) -> Bool {
        var needleIndex = needle.startIndex
        for ch in haystack where needleIndex < needle.endIndex {
            if ch == needle[needleIndex] {
                needleIndex = needle.index(after: needleIndex)
            }
        }
        return needleIndex == needle.endIndex
    }
}
