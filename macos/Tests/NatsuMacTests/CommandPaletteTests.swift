import XCTest
@testable import NatsuMacCore

final class CommandPaletteTests: XCTestCase {
    func testEmptyQueryReturnsRecentBooksAndHighlightsOpenWindows() {
        let books = NatsuStore.sampleBooks()
        let openIDs: Set<BookRecord.ID> = ["book-mushishi-3"]

        let results = CommandPaletteEngine.search(query: "", books: books, openBookIDs: openIDs)

        XCTAssertFalse(results.isEmpty)
        XCTAssertEqual(results.first?.action, .focusOpenWindow("book-mushishi-3"))
        XCTAssertEqual(results.first?.badge, "Focus")
    }

    func testFuzzySearchMatchesBooksAndCommands() {
        let books = NatsuStore.sampleBooks()

        let bookMatches = CommandPaletteEngine.search(query: "norw", books: books, openBookIDs: [])
        XCTAssertEqual(bookMatches.first?.title, "Norwegian Wood")

        let commandMatches = CommandPaletteEngine.search(query: "settings", books: books, openBookIDs: [])
        XCTAssertTrue(commandMatches.contains(where: { $0.action == .openSettings }))
    }
}
