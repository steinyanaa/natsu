import XCTest
@testable import NatsuLibraryEngine

final class HighlightBridgeTests: XCTestCase {
    func testDecodesSelectionPayloadAndCreatesHighlight() throws {
        let rawBody: [String: Any] = [
            "chapterId": "ch-2",
            "selectedText": "summer breeze",
            "contextBefore": String(repeating: "a", count: 50),
            "contextAfter": String(repeating: "b", count: 50)
        ]

        let payload = try HighlightBridgeScript.decodeSelectionPayload(from: rawBody)
        XCTAssertEqual(payload.chapterId, "ch-2")
        XCTAssertEqual(payload.selectedText, "summer breeze")
        XCTAssertEqual(payload.contextBefore.count, 50)
        XCTAssertEqual(payload.contextAfter.count, 50)

        let highlight = payload.makeHighlight(id: "hl-99", color: .pink, note: "Favorite line")
        XCTAssertEqual(highlight.id, "hl-99")
        XCTAssertEqual(highlight.color, .pink)
        XCTAssertEqual(highlight.note, "Favorite line")
        XCTAssertEqual(highlight.color.cssRGBA, "rgba(244,143,177,0.45)")
    }

    func testScriptContainsContextWindowAndMultiNodeRestoration() throws {
        XCTAssertTrue(HighlightBridgeScript.source.contains("const CONTEXT_WINDOW = 50;"))
        XCTAssertTrue(HighlightBridgeScript.source.contains("window.webkit.messageHandlers.natsuHighlight"))
        XCTAssertTrue(HighlightBridgeScript.source.contains("applyHighlights"))
        XCTAssertTrue(HighlightBridgeScript.source.contains("range.surroundContents"))

        let highlights = [
            Highlight(
                id: "hl-1",
                chapterId: "ch-1",
                selectedText: "crossed element phrase",
                contextBefore: "before ",
                contextAfter: " after",
                color: .green
            )
        ]
        let js = try HighlightBridgeScript.makeApplyHighlightsInvocation(highlights: highlights)
        XCTAssertTrue(js.contains("applyHighlights"))
        XCTAssertTrue(js.contains("crossed element phrase"))
        XCTAssertTrue(js.contains("\"green\""))
    }
}
