import Foundation

public final class LibraryStore {
    private let fileManager: FileManager
    public let storeURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directoryURL: URL, fileName: String = "library.json", fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.storeURL = directoryURL.appendingPathComponent(fileName)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    public static func defaultDirectoryURL(fileManager: FileManager = .default) throws -> URL {
        let appSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return appSupport.appendingPathComponent(NatsuAppInfo.productName, isDirectory: true)
    }

    public func loadSnapshot() throws -> LibrarySnapshot {
        guard fileManager.fileExists(atPath: storeURL.path) else {
            return LibrarySnapshot()
        }
        let data = try Data(contentsOf: storeURL)
        return try decoder.decode(LibrarySnapshot.self, from: data)
    }

    public func saveSnapshot(_ snapshot: LibrarySnapshot) throws {
        let directory = storeURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let data = try encoder.encode(snapshot)
        try data.write(to: storeURL, options: [.atomic])
    }

    public func allBooks() throws -> [BookRecord] {
        try loadSnapshot().books
    }

    @discardableResult
    public func upsert(_ book: BookRecord) throws -> LibrarySnapshot {
        var snapshot = try loadSnapshot()
        if let index = snapshot.books.firstIndex(where: { $0.id == book.id }) {
            snapshot.books[index] = book
        } else {
            snapshot.books.append(book)
        }
        try saveSnapshot(snapshot)
        return snapshot
    }

    @discardableResult
    public func removeBook(id: UUID) throws -> LibrarySnapshot {
        var snapshot = try loadSnapshot()
        snapshot.books.removeAll { $0.id == id }
        try saveSnapshot(snapshot)
        return snapshot
    }
}
