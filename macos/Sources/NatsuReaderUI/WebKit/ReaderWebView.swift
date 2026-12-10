import AppKit
import NatsuCore
import SwiftUI
import WebKit

/// Native `NSViewRepresentable` hosting `WKWebView` with `natsu-book://` streaming,
/// `WKScriptMessageHandler` bridging, external hyperlink validation, lazy chapter
/// mounting (`lazyRadius = 2`), and image prefetching (`lazyRadius + 2`).
public struct ReaderWebView: NSViewRepresentable {
    public let document: ParsedTextDocument
    public let epubParser: EpubArchiveParser?
    public let preferences: ReaderPreferences
    public let initialProgress: ReaderProgress?
    public let jumpTargetId: String?
    public let onProgress: (ReaderProgress) -> Void
    public let onNoteHover: (NoteOverlay?) -> Void
    public let onNotePin: (PinnedNote) -> Void
    public let onSelection: ((String, String, CGRect) -> Void)?

    public init(
        document: ParsedTextDocument,
        epubParser: EpubArchiveParser? = nil,
        preferences: ReaderPreferences,
        initialProgress: ReaderProgress? = nil,
        jumpTargetId: String? = nil,
        onProgress: @escaping (ReaderProgress) -> Void,
        onNoteHover: @escaping (NoteOverlay?) -> Void,
        onNotePin: @escaping (PinnedNote) -> Void,
        onSelection: ((String, String, CGRect) -> Void)? = nil
    ) {
        self.document = document
        self.epubParser = epubParser
        self.preferences = preferences
        self.initialProgress = initialProgress
        self.jumpTargetId = jumpTargetId
        self.onProgress = onProgress
        self.onNoteHover = onNoteHover
        self.onNotePin = onNotePin
        self.onSelection = onSelection
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()

        let schemeHandler = NatsuBookSchemeHandler()
        if let epubParser {
            schemeHandler.register(parser: epubParser)
        }
        config.setURLSchemeHandler(schemeHandler, forURLScheme: EpubPaths.scheme)

        let contentController = WKUserContentController()
        contentController.add(context.coordinator, name: ReaderBridgeScript.messageHandlerName)
        config.userContentController = contentController

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")

        context.coordinator.schemeHandler = schemeHandler
        context.coordinator.webView = webView
        context.coordinator.loadDocumentIfNeeded(force: true)

        return webView
    }

    public func updateNSView(_ nsView: WKWebView, context: Context) {
        let coordinator = context.coordinator
        let bookChanged = coordinator.parent.document.bookId != document.bookId
        let prefsChanged = coordinator.parent.preferences != preferences
        let jumpChanged = coordinator.lastJumpTargetId != jumpTargetId && jumpTargetId != nil

        coordinator.parent = self
        if let epubParser {
            coordinator.schemeHandler?.register(parser: epubParser)
        }

        if bookChanged || prefsChanged {
            coordinator.loadDocumentIfNeeded(force: true)
        }

        if jumpChanged, let targetId = jumpTargetId {
            coordinator.lastJumpTargetId = targetId
            coordinator.scrollToTarget(targetId)
        }
    }

    public static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        nsView.configuration.userContentController.removeScriptMessageHandler(
            forName: ReaderBridgeScript.messageHandlerName
        )
        coordinator.schemeHandler?.unregister(bookId: coordinator.parent.document.bookId)
    }

    public final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: ReaderWebView
        weak var webView: WKWebView?
        var schemeHandler: NatsuBookSchemeHandler?
        var lastJumpTargetId: String?
        private var hasRestoredInitialProgress = false

        init(parent: ReaderWebView) {
            self.parent = parent
        }

        func loadDocumentIfNeeded(force: Bool) {
            guard force, let webView else { return }
            let isManga = MangaEpubLayoutEngine.isMangaEpub(document: parent.document)
            let html = ReaderBridgeScript.hostHTML(
                document: parent.document,
                preferences: parent.preferences,
                isMangaEpub: isManga
            )
            let baseURL = URL(string: "\(EpubPaths.scheme)://\(parent.document.bookId)/")
            hasRestoredInitialProgress = false
            webView.loadHTMLString(html, baseURL: baseURL)
        }

        func scrollToTarget(_ targetId: String) {
            guard let webView,
                  let encoded = jsonLiteral(targetId) else { return }
            webView.evaluateJavaScript("window.natsuBridge && window.natsuBridge.scrollToTarget(\(encoded));")
        }

        // MARK: - WKNavigationDelegate (Guardrail: never navigate away from the book)

        public func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }

            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == EpubPaths.scheme || scheme == "about" {
                decisionHandler(.allow)
                return
            }

            // Route validated http/https user clicks to NSWorkspace; block all other schemes
            if navigationAction.navigationType == .linkActivated,
               let validExternal = ExternalUrlValidator.validatedExternalURL(from: url.absoluteString) {
                NSWorkspace.shared.open(validExternal)
            }
            decisionHandler(.cancel)
        }

        public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !hasRestoredInitialProgress, let saved = parent.initialProgress else { return }
            hasRestoredInitialProgress = true
            let chapterLiteral = saved.chapterId.flatMap(jsonLiteral) ?? "null"
            let offset = saved.chapterOffset ?? 0
            webView.evaluateJavaScript(
                "window.natsuBridge && window.natsuBridge.restoreAnchor(\(chapterLiteral), \(offset), \(saved.percent));"
            )
        }

        // MARK: - WKScriptMessageHandler

        public func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.name == ReaderBridgeScript.messageHandlerName,
                  let body = message.body as? [String: Any],
                  let type = body["type"] as? String,
                  let payload = body["payload"] as? [String: Any] else {
                return
            }

            switch type {
            case "progress":
                handleProgress(payload)
            case "noteHover":
                handleNoteHover(payload)
            case "noteHoverEnd":
                parent.onNoteHover(nil)
            case "noteClick":
                handleNoteClick(payload)
            case "externalLink":
                if let href = payload["href"] as? String,
                   let validURL = ExternalUrlValidator.validatedExternalURL(from: href) {
                    NSWorkspace.shared.open(validURL)
                }
            case "requestChapter":
                if let index = payload["chapterIndex"] as? Int {
                    mountChapter(at: index)
                }
            case "prefetchWindow":
                if let start = payload["start"] as? Int, let end = payload["end"] as? Int {
                    prefetchImages(in: start...end)
                }
            case "selection":
                if let text = payload["text"] as? String,
                   let chapterId = payload["chapterId"] as? String,
                   let rect = parseRect(payload["rect"]) {
                    parent.onSelection?(text, chapterId, rect)
                }
            default:
                break
            }
        }

        private func handleProgress(_ payload: [String: Any]) {
            let current = payload["current"] as? Double ?? 0
            let total = payload["total"] as? Double ?? 0
            let percent = payload["percent"] as? Double ?? 0
            let chapterId = payload["chapterId"] as? String
            let chapterOffset = payload["chapterOffset"] as? Double
            let kind: ReaderProgress.Kind = parent.document.format == .epub ? .epub : .text

            parent.onProgress(
                ReaderProgress(
                    kind: kind,
                    current: current,
                    total: total,
                    percent: percent,
                    chapterId: chapterId,
                    chapterOffset: chapterOffset
                )
            )
        }

        private func handleNoteHover(_ payload: [String: Any]) {
            guard let targetId = payload["targetId"] as? String else { return }
            let rect = parseRect(payload["rect"]) ?? .zero
            let inlineHtml = payload["html"] as? String
            let resolvedHtml = inlineHtml ?? parent.epubParser?.resolveFootnote(targetId: targetId)
            parent.onNoteHover(NoteOverlay(targetId: targetId, html: resolvedHtml, anchorRect: rect))
        }

        private func handleNoteClick(_ payload: [String: Any]) {
            guard let targetId = payload["targetId"] as? String else { return }
            let rawLabel = (payload["label"] as? String) ?? ""
            let cleanedLabel = rawLabel
                .replacingOccurrences(of: #"[\[\]()（）【】\s]"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let refId = payload["refId"] as? String
            let inlineHtml = payload["html"] as? String
            let resolvedHtml = inlineHtml ?? parent.epubParser?.resolveFootnote(targetId: targetId)

            parent.onNotePin(
                PinnedNote(
                    targetId: targetId,
                    label: cleanedLabel.isEmpty ? "Note" : cleanedLabel,
                    html: resolvedHtml,
                    refId: refId
                )
            )
        }

        private func mountChapter(at index: Int) {
            guard let webView,
                  index >= 0,
                  index < parent.document.chapters.count else { return }

            let chapterHtml: String
            if let parser = parent.epubParser, let loaded = try? parser.loadChapter(at: index) {
                chapterHtml = loaded.html
            } else {
                chapterHtml = parent.document.chapters[index].html
            }

            guard let encodedHtml = jsonLiteral(chapterHtml) else { return }
            webView.evaluateJavaScript("window.natsuBridge && window.natsuBridge.mountChapter(\(index), \(encodedHtml));")
        }

        private func prefetchImages(in range: ClosedRange<Int>) {
            guard let webView, parent.document.format == .epub else { return }
            let clampedLower = max(0, range.lowerBound)
            let clampedUpper = min(parent.document.chapters.count - 1, range.upperBound)
            guard clampedLower <= clampedUpper else { return }

            var urls: [String] = []
            for idx in clampedLower...clampedUpper {
                let html: String
                if !parent.document.chapters[idx].html.isEmpty {
                    html = parent.document.chapters[idx].html
                } else if let parser = parent.epubParser, let loaded = try? parser.loadChapter(at: idx) {
                    html = loaded.html
                } else {
                    continue
                }
                urls.append(contentsOf: MangaEpubLayoutEngine.imageUrlsFromHtml(html))
            }

            guard let data = try? JSONSerialization.data(withJSONObject: urls),
                  let json = String(data: data, encoding: .utf8) else { return }
            webView.evaluateJavaScript("window.natsuBridge && window.natsuBridge.prefetchImageUrls(\(json));")
        }

        private func parseRect(_ raw: Any?) -> CGRect? {
            guard let dict = raw as? [String: Any],
                  let left = dict["left"] as? Double,
                  let top = dict["top"] as? Double,
                  let width = dict["width"] as? Double,
                  let height = dict["height"] as? Double else {
                return nil
            }
            return CGRect(x: left, y: top, width: width, height: height)
        }

        private func jsonLiteral(_ value: String) -> String? {
            guard let data = try? JSONSerialization.data(withJSONObject: [value]),
                  let str = String(data: data, encoding: .utf8),
                  str.count >= 2 else {
                return nil
            }
            return String(str.dropFirst().dropLast())
        }
    }
}
