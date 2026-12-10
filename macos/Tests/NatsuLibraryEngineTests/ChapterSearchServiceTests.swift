import XCTest
@testable import NatsuLibraryEngine

final class ChapterSearchServiceTests: XCTestCase {
    private let service = ChapterSearchService()

    func testNFKCNormalizationMatchesFullWidthAndHalfWidthCJKAndLatin() async {
        let chapters = [
            SearchableChapter(id: "c1", title: "第一章", plainText: "Hello 夏天，hello reader。Hello again."),
            SearchableChapter(id: "c2", title: "", plainText: "Ｆｏｏ and foo and FOO. ｶﾀｶﾅ １２３")
        ]

        let helloResults = await service.search(
            chapters: chapters,
            query: "HELLO",
            options: ChapterSearchOptions(contextChars: 6)
        )
        XCTAssertEqual(helloResults.count, 3)
        XCTAssertEqual(helloResults[0].chapterId, "c1")
        XCTAssertEqual(helloResults[0].chapterTitle, "第一章")
        XCTAssertEqual(helloResults[0].chapterIndex, 0)
        XCTAssertEqual(helloResults[0].matchOffset, 0)
        XCTAssertEqual(helloResults[0].matchLength, 5)
        XCTAssertTrue(helloResults[0].snippet.contains("Hello"))

        // Full-width "Ｆｏｏ" matches half-width "foo", and empty title falls back to "第 2 章"
        let fooResults = await service.search(
            chapters: chapters,
            query: "foo",
            options: ChapterSearchOptions(contextChars: 4)
        )
        XCTAssertEqual(fooResults.count, 3)
        XCTAssertEqual(fooResults[0].chapterId, "c2")
        XCTAssertEqual(fooResults[0].chapterTitle, "第 2 章")
        XCTAssertEqual(fooResults[0].snippet, "Foo and")

        // Half-width katakana "ｶﾀｶﾅ" matches full-width "カタカナ"
        let katakanaResults = await service.search(chapters: chapters, query: "カタカナ")
        XCTAssertEqual(katakanaResults.count, 1)
        XCTAssertEqual(katakanaResults[0].chapterId, "c2")

        // Full-width digits "１２３" match ASCII "123"
        let digitResults = await service.search(chapters: chapters, query: "123")
        XCTAssertEqual(digitResults.count, 1)
        XCTAssertEqual(digitResults[0].chapterId, "c2")
    }

    func testCapsAt60TotalAnd3PerChapterAndHandlesBlankQueries() async {
        // 30 chapters, each with 5 matches -> 3 per chapter = 90 potential -> capped at 60 total
        let chapters = (0..<30).map { i in
            SearchableChapter(
                id: "ch-\(i)",
                title: "Chapter \(i + 1)",
                plainText: String(repeating: "needle in a haystack ", count: 5)
            )
        }

        let results = await service.search(chapters: chapters, query: "needle")
        XCTAssertEqual(results.count, 60)

        // Verify deterministic chapter ordering and max 3 per chapter
        let countsByChapter = Dictionary(grouping: results, by: \.chapterIndex).mapValues(\.count)
        XCTAssertEqual(countsByChapter.count, 20)
        XCTAssertTrue(countsByChapter.values.allSatisfy { $0 == 3 })
        XCTAssertEqual(results.map(\.chapterIndex), results.map(\.chapterIndex).sorted())

        // Blank query returns empty
        let blank = await service.search(chapters: chapters, query: "   \t\n ")
        XCTAssertTrue(blank.isEmpty)
    }

    func testAbortsCleanlyOnCancellation() async {
        let largeChapters = (0..<200).map { i in
            SearchableChapter(
                id: "large-\(i)",
                title: "Large \(i)",
                plainText: String(repeating: "The quick brown fox jumps over the lazy dog. ", count: 200)
            )
        }

        let searchService = self.service
        let task = Task {
            await searchService.search(chapters: largeChapters, query: "fox")
        }
        task.cancel()
        let results = await task.value
        XCTAssertTrue(results.count <= 60)

        // Also test coordinator superseding an active search with a new query
        let coordinator = ChapterSearchCoordinator(service: searchService)
        let firstTask = Task {
            await coordinator.search(chapters: largeChapters, query: "fox")
        }
        let secondResults = await coordinator.search(chapters: largeChapters, query: "lazy")
        _ = await firstTask.value
        XCTAssertEqual(secondResults.count, 60)
        XCTAssertTrue(secondResults.allSatisfy { $0.snippet.lowercased().contains("lazy") })
    }
}
