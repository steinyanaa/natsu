import XCTest
@testable import NatsuMacCore

final class ShortcutsCatalogTests: XCTestCase {
    func testCatalogUsesMacOSSymbolsWithoutMixedCtrlLabels() {
        for language in LanguageCode.allCases {
            let entries = ShortcutsCatalog.entries(for: language)
            XCTAssertFalse(entries.isEmpty, "Expected shortcuts for \(language.rawValue)")

            for entry in entries {
                XCTAssertFalse(
                    entry.keys.contains("Ctrl"),
                    "Found non-macOS 'Ctrl' label in \(language.rawValue): \(entry.keys)"
                )
            }

            let allKeys = entries.map(\.keys).joined(separator: " ")
            XCTAssertTrue(allKeys.contains("⌘"), "Expected Command symbol ⌘ in \(language.rawValue)")
            XCTAssertTrue(allKeys.contains("⇧"), "Expected Shift symbol ⇧ in \(language.rawValue)")
            XCTAssertTrue(allKeys.contains("⌥"), "Expected Option symbol ⌥ in \(language.rawValue)")
        }
    }
}
