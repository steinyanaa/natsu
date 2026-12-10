import Foundation
#if canImport(WebKit)
import WebKit
#endif

// MARK: - Highlight Bridge Models

/// Payload posted from `WKWebView` via `window.webkit.messageHandlers.natsuHighlight.postMessage(...)`.
/// Matches `selectionToHighlightData` in `src/reader/highlightUtils.ts:L78-L105`.
public struct HighlightSelectionPayload: Codable, Sendable, Equatable {
    public let chapterId: String
    public let selectedText: String
    public let contextBefore: String
    public let contextAfter: String

    public init(
        chapterId: String,
        selectedText: String,
        contextBefore: String,
        contextAfter: String
    ) {
        self.chapterId = chapterId
        self.selectedText = selectedText
        self.contextBefore = contextBefore
        self.contextAfter = contextAfter
    }

    public func makeHighlight(
        id: String = UUID().uuidString,
        color: HighlightColor = .yellow,
        note: String? = nil,
        createdAt: String = ISO8601DateUtility.nowString()
    ) -> Highlight {
        Highlight(
            id: id,
            chapterId: chapterId,
            selectedText: selectedText,
            contextBefore: contextBefore,
            contextAfter: contextAfter,
            color: color,
            note: note,
            createdAt: createdAt
        )
    }
}

// MARK: - WKUserScript JavaScript Bridge

/// Generates the `WKUserScript` source for selection context capture (50 chars before/after)
/// and context-first highlight restoration with multi-node cross-element wrapping fallback.
public enum HighlightBridgeScript {
    public static let messageHandlerName = "natsuHighlight"
    public static let contextWindowChars = 50

    public static let source: String = #"""
    (function() {
      if (window.__natsuHighlights) return;

      const COLOR_MAP = {
        yellow: "rgba(255,235,59,0.45)",
        green:  "rgba(165,214,167,0.45)",
        blue:   "rgba(144,202,249,0.45)",
        pink:   "rgba(244,143,177,0.45)"
      };
      const CONTEXT_WINDOW = 50;

      function collectTextNodes(root) {
        const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
        const nodes = [];
        let node;
        while ((node = walker.nextNode())) {
          nodes.push(node);
        }
        return nodes;
      }

      function getTextOffset(root, targetNode, targetOffset) {
        const range = document.createRange();
        range.selectNodeContents(root);
        try {
          range.setEnd(targetNode, targetOffset);
          return range.toString().length;
        } catch (_) {
          const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
          let offset = 0;
          let node;
          while ((node = walker.nextNode())) {
            if (node === targetNode) return offset + targetOffset;
            offset += (node.textContent || "").length;
          }
          return offset;
        }
      }

      function findChapterElement(node) {
        const el = node instanceof HTMLElement ? node : node.parentElement;
        return (el && el.closest(".text-chapter")) || document.querySelector(".text-chapter") || document.body;
      }

      function captureSelection(chapterIdOverride) {
        const selection = window.getSelection();
        if (!selection || selection.rangeCount === 0 || selection.isCollapsed) {
          return null;
        }

        const rawText = selection.toString();
        const selectedText = rawText.trim();
        if (!selectedText || selectedText.length < 1) {
          return null;
        }

        const range = selection.getRangeAt(0);
        const chapterEl = findChapterElement(range.commonAncestorContainer);
        if (!chapterEl) return null;

        const fullText = chapterEl.textContent || "";
        const rawStart = getTextOffset(chapterEl, range.startContainer, range.startOffset);
        const leadingTrim = rawText.indexOf(selectedText);
        const selStart = rawStart + (leadingTrim >= 0 ? leadingTrim : 0);

        const contextBefore = fullText.slice(Math.max(0, selStart - CONTEXT_WINDOW), selStart);
        const contextAfter = fullText.slice(selStart + selectedText.length, selStart + selectedText.length + CONTEXT_WINDOW);
        const chapterId = chapterIdOverride || chapterEl.dataset.chapterId || "";

        const payload = {
          chapterId: chapterId,
          selectedText: selectedText,
          contextBefore: contextBefore,
          contextAfter: contextAfter
        };

        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.natsuHighlight) {
          window.webkit.messageHandlers.natsuHighlight.postMessage(payload);
        }

        return payload;
      }

      function createMarkElement(highlight) {
        const mark = document.createElement("mark");
        mark.className = "highlight-mark highlight-" + highlight.color;
        mark.dataset.highlightId = highlight.id;
        mark.style.background = COLOR_MAP[highlight.color] || COLOR_MAP.yellow;
        mark.style.borderRadius = "3px";
        mark.style.cursor = "pointer";
        return mark;
      }

      function findMatchIndex(fullText, highlight) {
        const text = highlight.selectedText;
        const before = highlight.contextBefore || "";
        const after = highlight.contextAfter || "";

        // 1. Exact before + text + after match
        if (before && after) {
          const fullContext = before + text + after;
          const idx = fullText.indexOf(fullContext);
          if (idx >= 0) return idx + before.length;
        }

        // 2. Context-before match (matching src/reader/highlightUtils.ts)
        if (before) {
          const idx = fullText.indexOf(before + text);
          if (idx >= 0) return idx + before.length;
        }

        // 3. Context-after match
        if (after) {
          const idx = fullText.indexOf(text + after);
          if (idx >= 0) return idx;
        }

        // 4. Direct match fallback
        return fullText.indexOf(text);
      }

      function applyHighlight(container, highlight) {
        const root = container || document.querySelector(".text-chapter") || document.body;
        const text = highlight && highlight.selectedText;
        if (!root || !text || text.length < 1) return false;

        const textNodes = collectTextNodes(root);
        if (!textNodes.length) return false;

        const fullText = textNodes.map(function(n) { return n.textContent || ""; }).join("");
        const startInFull = findMatchIndex(fullText, highlight);
        if (startInFull < 0) return false;
        const endInFull = startInFull + text.length;

        // Locate all intersecting text-node segments BEFORE mutating the DOM.
        const segments = [];
        let cumulative = 0;
        for (let i = 0; i < textNodes.length; i++) {
          const node = textNodes[i];
          const len = (node.textContent || "").length;
          const nodeStart = cumulative;
          const nodeEnd = cumulative + len;
          cumulative = nodeEnd;

          if (nodeEnd <= startInFull) continue;
          if (nodeStart >= endInFull) break;

          const segStart = Math.max(0, startInFull - nodeStart);
          const segEnd = Math.min(len, endInFull - nodeStart);
          if (segEnd > segStart) {
            segments.push({ node: node, start: segStart, end: segEnd });
          }
        }

        if (!segments.length) return false;

        // Fast path: single text node via Range.surroundContents
        if (segments.length === 1) {
          const seg = segments[0];
          try {
            const range = document.createRange();
            range.setStart(seg.node, seg.start);
            range.setEnd(seg.node, seg.end);
            range.surroundContents(createMarkElement(highlight));
            return true;
          } catch (_) {
            // Fall through to multi-node wrapping below.
          }
        }

        // Multi-node cross-element fallback: wrap each text node segment independently so
        // selections spanning <em>, <strong>, <p>, etc. never throw or drop highlights.
        let wrappedAny = false;
        for (let i = 0; i < segments.length; i++) {
          const seg = segments[i];
          const node = seg.node;
          if (!node.parentNode) continue;

          const range = document.createRange();
          range.setStart(node, seg.start);
          range.setEnd(node, seg.end);
          range.surroundContents(createMarkElement(highlight));
          wrappedAny = true;
        }
        return wrappedAny;
      }

      function applyHighlights(container, highlights) {
        if (!Array.isArray(highlights)) return 0;
        let restored = 0;
        for (let i = 0; i < highlights.length; i++) {
          if (applyHighlight(container, highlights[i])) {
            restored += 1;
          }
        }
        return restored;
      }

      function removeHighlight(container, highlightId) {
        const root = container || document;
        const marks = root.querySelectorAll('mark[data-highlight-id="' + CSS.escape(highlightId) + '"]');
        marks.forEach(function(mark) {
          const parent = mark.parentNode;
          if (!parent) return;
          while (mark.firstChild) {
            parent.insertBefore(mark.firstChild, mark);
          }
          parent.removeChild(mark);
          parent.normalize();
        });
        return marks.length;
      }

      function scrollToHighlight(highlightId) {
        const mark = document.querySelector('mark[data-highlight-id="' + CSS.escape(highlightId) + '"]');
        if (mark && mark.scrollIntoView) {
          mark.scrollIntoView({ behavior: "smooth", block: "center" });
          return true;
        }
        return false;
      }

      window.__natsuHighlights = {
        captureSelection: captureSelection,
        applyHighlight: applyHighlight,
        applyHighlights: applyHighlights,
        removeHighlight: removeHighlight,
        scrollToHighlight: scrollToHighlight
      };
    })();
    """#

    /// Builds a JavaScript expression to restore a batch of highlights inside a chapter container.
    public static func makeApplyHighlightsInvocation(
        highlights: [Highlight],
        containerSelector: String = ".text-chapter"
    ) throws -> String {
        let encoder = JSONEncoder()
        let json = try encoder.encode(highlights)
        let jsonString = String(decoding: json, as: UTF8.self)
        let escapedSelector = containerSelector
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "window.__natsuHighlights && window.__natsuHighlights.applyHighlights(document.querySelector(\"\(escapedSelector)\"), \(jsonString));"
    }

    public static func makeCaptureSelectionInvocation(chapterId: String) -> String {
        let escaped = chapterId
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "window.__natsuHighlights && window.__natsuHighlights.captureSelection(\"\(escaped)\");"
    }

    public static func decodeSelectionPayload(from body: Any) throws -> HighlightSelectionPayload {
        let data = try JSONSerialization.data(withJSONObject: body)
        return try JSONDecoder().decode(HighlightSelectionPayload.self, from: data)
    }
}

// MARK: - Native WKWebView Bridge

#if canImport(WebKit)
/// Native `WKUserScript` + `WKScriptMessageHandler` bridge for `WKWebView` highlight capture and restoration.
@MainActor
public final class WKHighlightBridge: NSObject, WKScriptMessageHandler {
    public var onSelectionCaptured: ((HighlightSelectionPayload) -> Void)?

    public override init() {
        super.init()
    }

    public func install(on userContentController: WKUserContentController) {
        let script = WKUserScript(
            source: HighlightBridgeScript.source,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        userContentController.addUserScript(script)
        userContentController.removeScriptMessageHandler(forName: HighlightBridgeScript.messageHandlerName)
        userContentController.add(self, name: HighlightBridgeScript.messageHandlerName)
    }

    public func uninstall(from userContentController: WKUserContentController) {
        userContentController.removeScriptMessageHandler(forName: HighlightBridgeScript.messageHandlerName)
    }

    public func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == HighlightBridgeScript.messageHandlerName else { return }
        if let payload = try? HighlightBridgeScript.decodeSelectionPayload(from: message.body) {
            onSelectionCaptured?(payload)
        }
    }

    @discardableResult
    public func restoreHighlights(
        _ highlights: [Highlight],
        in webView: WKWebView,
        containerSelector: String = ".text-chapter"
    ) async throws -> Int {
        let js = try HighlightBridgeScript.makeApplyHighlightsInvocation(
            highlights: highlights,
            containerSelector: containerSelector
        )
        let result = try await webView.evaluateJavaScript(js)
        return (result as? Int) ?? (result as? NSNumber)?.intValue ?? 0
    }

    public func triggerSelectionCapture(
        chapterId: String,
        in webView: WKWebView
    ) async throws {
        let js = HighlightBridgeScript.makeCaptureSelectionInvocation(chapterId: chapterId)
        _ = try await webView.evaluateJavaScript(js)
    }
}
#endif
