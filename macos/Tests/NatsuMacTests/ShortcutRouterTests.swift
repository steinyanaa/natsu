import XCTest
@testable import NatsuMacCore

final class ShortcutRouterTests: XCTestCase {
    func testLTRNavigationShortcutsFireSingleAction() {
        XCTAssertEqual(ShortcutRouter.resolve(key: .space), .toggleAutoScroll)
        XCTAssertEqual(ShortcutRouter.resolve(key: .arrowRight, readingDirection: .ltr), .nextPage)
        XCTAssertEqual(ShortcutRouter.resolve(key: .arrowLeft, readingDirection: .ltr), .previousPage)
        XCTAssertEqual(ShortcutRouter.resolve(key: .pageDown), .nextPage)
        XCTAssertEqual(ShortcutRouter.resolve(key: .pageUp), .previousPage)
        XCTAssertEqual(ShortcutRouter.resolve(key: .character("i")), .toggleImmersive)
        XCTAssertEqual(ShortcutRouter.resolve(key: .character("I")), .toggleImmersive)
        XCTAssertEqual(ShortcutRouter.resolve(key: .character("[")), .brightnessDown)
        XCTAssertEqual(ShortcutRouter.resolve(key: .character("]")), .brightnessUp)
    }

    func testRTLMangaReadingDirectionReversesHorizontalArrows() {
        XCTAssertEqual(ShortcutRouter.resolve(key: .arrowLeft, readingDirection: .rtl), .nextPage)
        XCTAssertEqual(ShortcutRouter.resolve(key: .arrowRight, readingDirection: .rtl), .previousPage)
    }

    func testCommandShortcutsWorkEvenWhileEditingText() {
        XCTAssertEqual(
            ShortcutRouter.resolve(key: .character("f"), modifiers: .command, isEditingText: true),
            .openSearch
        )
        XCTAssertEqual(
            ShortcutRouter.resolve(key: .character("k"), modifiers: .command, isEditingText: true),
            .openCommandPalette
        )
        XCTAssertEqual(
            ShortcutRouter.resolve(key: .escape, isEditingText: true),
            .dismissOverlays
        )
    }

    func testSingleKeyShortcutsSuppressedWhileEditingText() {
        XCTAssertNil(ShortcutRouter.resolve(key: .space, isEditingText: true))
        XCTAssertNil(ShortcutRouter.resolve(key: .character("i"), isEditingText: true))
        XCTAssertNil(ShortcutRouter.resolve(key: .character("["), isEditingText: true))
        XCTAssertNil(ShortcutRouter.resolve(key: .arrowRight, isEditingText: true))
    }
}
