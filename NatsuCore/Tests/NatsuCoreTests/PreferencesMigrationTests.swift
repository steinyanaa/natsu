import XCTest
@testable import NatsuCore

final class PreferencesMigrationTests: XCTestCase {
    func testMigratesV1PreferencesThroughVersion6PreservingUserValues() {
        let v1 = PartialReaderPreferences(
            fontSize: 22,
            tapToTurn: false,
            preferencesVersion: 1
        )

        let migrated = PreferencesMigrator.migrate(v1)
        XCTAssertEqual(migrated.preferencesVersion, 6)
        XCTAssertEqual(migrated.fontSize, 22)
        // Explicit user value preserved
        XCTAssertEqual(migrated.tapToTurn, false)
        // v1 -> v2 defaults
        XCTAssertEqual(migrated.pageTurnStyle, "slide")
        XCTAssertEqual(migrated.spread, "auto")
        // v2 -> v3 defaults
        XCTAssertEqual(migrated.readerColorPreset, "default")
        XCTAssertEqual(migrated.brightness, 1)
        XCTAssertEqual(migrated.pageMargin, "normal")
        XCTAssertEqual(migrated.justify, false)
        XCTAssertEqual(migrated.hyphenate, false)
        // v3 -> v6 defaults
        XCTAssertEqual(migrated.dropCap, true)
        XCTAssertEqual(migrated.readingFocus, false)
        XCTAssertEqual(migrated.comicFit, "width")
        XCTAssertEqual(migrated.comicLayout, "single")
        XCTAssertEqual(migrated.readingDirection, "ltr")
        XCTAssertEqual(migrated.comicCoverSolo, true)
        XCTAssertEqual(migrated.mangaSnapToPage, true)
        XCTAssertEqual(migrated.immersive, false)
        XCTAssertEqual(migrated.dailyGoalMinutes, 30)
        XCTAssertEqual(migrated.dictionaryEnabled, true)
        XCTAssertEqual(migrated.autoScrollSpeed, 40)
        XCTAssertEqual(migrated.coverTheme, true)
        XCTAssertEqual(migrated.wellness?.pomodoroEnabled, true)
        XCTAssertEqual(migrated.wellness?.pomodoroMinutes, 25)
        XCTAssertEqual(migrated.wellness?.eveningModeStart, "20:00")
        XCTAssertEqual(migrated.wellness?.eveningModeEnd, "06:00")
    }

    func testNormalizesOnlineSourcesWithDefaultProjectGutenbergAndLegacyFallback() {
        let empty = PreferencesMigrator.normalizeOnlineSources(nil)
        XCTAssertEqual(empty.count, 1)
        XCTAssertEqual(empty[0].kind, .gutenberg)
        XCTAssertEqual(empty[0].name, "Project Gutenberg")

        let withLegacy = PreferencesMigrator.normalizeOnlineSources(nil, legacyOnlineSourceUrl: "https://example.test/api")
        XCTAssertEqual(withLegacy.count, 2)
        XCTAssertEqual(withLegacy[0].kind, .gutenberg)
        XCTAssertEqual(withLegacy[1].kind, .url)
        XCTAssertEqual(withLegacy[1].value, "https://example.test/api")

        let filtered = PreferencesMigrator.normalizeOnlineSources([
            OnlineSource(id: "empty", name: "Empty", enabled: true, kind: .url, value: "   "),
            OnlineSource(id: "valid", name: "Valid", enabled: true, kind: .url, value: "https://ok.test")
        ])
        XCTAssertEqual(filtered.count, 2)
        XCTAssertEqual(filtered[0].kind, .gutenberg)
        XCTAssertEqual(filtered[1].value, "https://ok.test")
    }

    func testMigratesStaleZLibraryHtmlSourceSelectors() throws {
        let staleConfig = """
        {"adapter":"html","searchUrl":"https://z-library.sk/s/{query}","titleSelector":"h3.title"}
        """
        let normalized = PreferencesMigrator.normalizeOnlineSources([
            OnlineSource(id: "zlib", name: "Z-Library", enabled: true, kind: .html, value: staleConfig)
        ])

        let zlib = try XCTUnwrap(normalized.first { $0.id == "zlib" })
        let jsonData = try XCTUnwrap(zlib.value.data(using: .utf8))
        let parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: jsonData) as? [String: Any])
        XCTAssertEqual(parsed["titleSelector"] as? String, "[slot=\"title\"]")
        XCTAssertEqual(parsed["itemSelector"] as? String, "z-bookcard")
        XCTAssertEqual(parsed["baseUrl"] as? String, "https://z-library.sk")
    }
}
