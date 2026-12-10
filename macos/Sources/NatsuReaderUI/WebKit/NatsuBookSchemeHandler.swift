import Foundation
import NatsuCore
import WebKit

/// Custom `WKURLSchemeHandler` serving EPUB assets (chapter XHTML, CSS, embedded `@font-face`
/// fonts, and images) directly from `EpubArchiveParser` via `natsu-book://<bookId>/<path>`.
/// Rejects external schemes (`http://`, `https://`, `file://`) and path traversal (`..`).
public final class NatsuBookSchemeHandler: NSObject, WKURLSchemeHandler {
    private let lock = NSLock()
    private var parsersByBookId: [String: EpubArchiveParser] = [:]
    private var stoppedTaskIds: Set<ObjectIdentifier> = []
    private let ioQueue = DispatchQueue(label: "com.natsu.reader.scheme-io", qos: .userInitiated, attributes: .concurrent)

    public override init() {
        super.init()
    }

    public func register(parser: EpubArchiveParser) {
        lock.lock()
        parsersByBookId[parser.bookId] = parser
        lock.unlock()
    }

    public func unregister(bookId: String) {
        lock.lock()
        parsersByBookId.removeValue(forKey: bookId)
        lock.unlock()
    }

    public func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let taskId = ObjectIdentifier(urlSchemeTask)

        guard let requestURL = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }

        // Strict scheme and path-traversal guard before archive lookup
        guard let bookId = requestURL.host?.lowercased(),
              !bookId.isEmpty,
              let archivePath = EpubPaths.safeArchivePath(from: requestURL) else {
            urlSchemeTask.didFailWithError(URLError(.unsupportedURL))
            return
        }

        lock.lock()
        let parser = parsersByBookId[bookId]
        lock.unlock()

        guard let parser else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }

        ioQueue.async { [weak self] in
            guard let self else { return }

            do {
                let asset = try parser.readAsset(at: archivePath)

                DispatchQueue.main.async {
                    guard !self.isTaskStopped(taskId) else { return }
                    let headers: [String: String] = [
                        "Content-Type": asset.mimeType,
                        "Content-Length": "\(asset.data.count)",
                        "Cache-Control": "private, max-age=3600",
                        "X-Content-Type-Options": "nosniff"
                    ]
                    guard let response = HTTPURLResponse(
                        url: requestURL,
                        statusCode: 200,
                        httpVersion: "HTTP/1.1",
                        headerFields: headers
                    ) else {
                        urlSchemeTask.didFailWithError(URLError(.cannotDecodeContentData))
                        return
                    }

                    urlSchemeTask.didReceive(response)
                    urlSchemeTask.didReceive(asset.data)
                    urlSchemeTask.didFinish()
                    self.clearStoppedState(taskId)
                }
            } catch {
                DispatchQueue.main.async {
                    guard !self.isTaskStopped(taskId) else { return }
                    urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
                    self.clearStoppedState(taskId)
                }
            }
        }
    }

    public func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        let taskId = ObjectIdentifier(urlSchemeTask)
        lock.lock()
        stoppedTaskIds.insert(taskId)
        lock.unlock()
    }

    private func isTaskStopped(_ taskId: ObjectIdentifier) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return stoppedTaskIds.contains(taskId)
    }

    private func clearStoppedState(_ taskId: ObjectIdentifier) {
        lock.lock()
        stoppedTaskIds.remove(taskId)
        lock.unlock()
    }
}
