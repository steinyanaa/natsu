import Foundation

// MARK: - Bookshelf Enums (matching src/bookshelf/useBookShelf.ts:L4-L7)

public enum ShelfFilter: String, Codable, Sendable, CaseIterable, Hashable {
    case all
    case novels
    case comics
    case pdf
}

public enum ShelfView: String, Codable, Sendable, CaseIterable, Hashable {
    case grid
    case list
}

public enum ShelfSort: String, Codable, Sendable, CaseIterable, Hashable {
    case recent
    case title
    case author
    case progress
    case size
}

public enum AppSection: String, Codable, Sendable, CaseIterable, Hashable {
    case library
    case recent
    case stats
}

// MARK: - Pure Filtering & Sorting Engine

public enum BookshelfFilterEngine {
    public static func bookActivityTime(_ book: BookRecord) -> TimeInterval {
        let timestamp = book.lastOpenedAt ?? book.progress?.updatedAt ?? book.importedAt
        return ISO8601DateUtility.parseTimestamp(timestamp)
    }

    public static func filterAndSort(
        books: [BookRecord],
        collections: [Collection],
        query: String = "",
        filter: ShelfFilter = .all,
        section: AppSection = .library,
        sort: ShelfSort = .recent,
        activeCollectionId: String? = nil
    ) -> [BookRecord] {
        let normalizedQuery = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        let collectionBookIds: Set<String>? = activeCollectionId.map { id in
            Set(collections.first(where: { $0.id == id })?.bookIds ?? [])
        }

        let filtered = books.filter { book in
            let matchesQuery: Bool
            if normalizedQuery.isEmpty {
                matchesQuery = true
            } else {
                let haystack = "\(book.title) \(book.author ?? "") \(book.format.rawValue)".lowercased()
                matchesQuery = haystack.contains(normalizedQuery)
            }

            let matchesFilter: Bool
            switch filter {
            case .all:
                matchesFilter = true
            case .novels:
                matchesFilter = book.format.isNovel
            case .comics:
                matchesFilter = book.format.isComic
            case .pdf:
                matchesFilter = book.format == .pdf
            }

            let matchesCollection = collectionBookIds.map { $0.contains(book.id) } ?? true

            return matchesQuery && matchesFilter && matchesCollection
        }

        if section == .recent {
            return filtered
                .filter { $0.lastOpenedAt != nil || $0.progress != nil }
                .sorted { bookActivityTime($0) > bookActivityTime($1) }
        }

        switch sort {
        case .recent:
            return filtered.sorted { bookActivityTime($0) > bookActivityTime($1) }
        case .title:
            return filtered.sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .author:
            return filtered.sorted {
                ($0.author ?? "").localizedCaseInsensitiveCompare($1.author ?? "") == .orderedAscending
            }
        case .progress:
            return filtered.sorted {
                ($0.progress?.percent ?? 0) > ($1.progress?.percent ?? 0)
            }
        case .size:
            return filtered.sorted { $0.size > $1.size }
        }
    }
}
