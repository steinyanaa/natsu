import Foundation
import Observation
#if canImport(WebKit)
import WebKit
#endif
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(SwiftUI)
import SwiftUI
#endif

// MARK: - Unified Reader Navigation Target

/// Unified anchor navigation protocol implemented by WKWebView, manga, and PDFKit readers.
@MainActor
public protocol ReaderNavigationTarget: AnyObject {
    func navigate(to anchor: ReaderAnchor) async
}

/// Manga / comic page reader navigator restoring `pageIndex` and `pageOffset`.
@MainActor
public final class MangaReaderNavigator: ReaderNavigationTarget {
    public private(set) var currentPageIndex: Int = 0
    public private(set) var currentPageOffset: Double = 0
    public var onNavigate: ((Int, Double) -> Void)?

    public init(onNavigate: ((Int, Double) -> Void)? = nil) {
        self.onNavigate = onNavigate
    }

    public func navigate(to anchor: ReaderAnchor) async {
        let pageIndex = anchor.pageIndex ?? 0
        let pageOffset = anchor.pageOffset ?? 0
        currentPageIndex = pageIndex
        currentPageOffset = pageOffset
        onNavigate?(pageIndex, pageOffset)
    }
}

#if canImport(WebKit)
/// WKWebView reader navigator restoring text/EPUB chapter and scroll offset anchors.
@MainActor
public final class WKWebViewReaderNavigator: ReaderNavigationTarget {
    public weak var webView: WKWebView?
    public var onLoadChapter: ((String) async -> Void)?

    public init(webView: WKWebView? = nil, onLoadChapter: ((String) async -> Void)? = nil) {
        self.webView = webView
        self.onLoadChapter = onLoadChapter
    }

    public func navigate(to anchor: ReaderAnchor) async {
        if let chapterId = anchor.chapterId {
            await onLoadChapter?(chapterId)
        }
        if let offset = anchor.chapterOffset, let webView {
            let js = "window.scrollTo({ top: \(offset), behavior: 'instant' });"
            _ = try? await webView.evaluateJavaScript(js)
        }
    }
}
#endif

#if canImport(PDFKit)
/// PDFKit reader navigator restoring `pageIndex` and vertical `pageOffset`.
@MainActor
public final class PDFKitReaderNavigator: ReaderNavigationTarget {
    public weak var pdfView: PDFView?

    public init(pdfView: PDFView? = nil) {
        self.pdfView = pdfView
    }

    public func navigate(to anchor: ReaderAnchor) async {
        guard let pdfView,
              let document = pdfView.document,
              let pageIndex = anchor.pageIndex,
              pageIndex >= 0,
              pageIndex < document.pageCount,
              let page = document.page(at: pageIndex) else {
            return
        }
        let bounds = page.bounds(for: .mediaBox)
        let yOffset = max(0, bounds.height - CGFloat(anchor.pageOffset ?? 0))
        let destination = PDFDestination(page: page, at: CGPoint(x: 0, y: yOffset))
        pdfView.go(to: destination)
    }
}
#endif

// MARK: - Bookmark Controller

/// Native bookmark controller matching `src/reader/BookmarkManager.tsx:L14-L110`.
/// Supports anchor jump across all reader types, inline rename, single delete, and multi-select batch delete.
@MainActor
@Observable
public final class BookmarkController {
    public let bookId: String
    public let engine: NatsuLibraryEngine

    public private(set) var bookmarks: [Bookmark] = []
    public var selectedIds: Set<String> = []
    public var editingBookmarkId: String? = nil

    public init(bookId: String, engine: NatsuLibraryEngine, initialBookmarks: [Bookmark] = []) {
        self.bookId = bookId
        self.engine = engine
        self.bookmarks = initialBookmarks
    }

    public var allSelected: Bool {
        !bookmarks.isEmpty && selectedIds.count == bookmarks.count
    }

    public static func percentLabel(for progress: ReaderProgress?) -> String {
        guard let progress else { return "0%" }
        let clamped = max(0, min(100, Int((progress.percent * 100.0).rounded())))
        return "\(clamped)%"
    }

    public func reload() async {
        if let book = await engine.book(id: bookId) {
            self.bookmarks = book.bookmarks
            let validIds = Set(book.bookmarks.map(\.id))
            self.selectedIds = selectedIds.intersection(validIds)
        }
    }

    public func toggleSelection(bookmarkId: String) {
        if selectedIds.contains(bookmarkId) {
            selectedIds.remove(bookmarkId)
        } else {
            selectedIds.insert(bookmarkId)
        }
    }

    public func toggleSelectAll() {
        if allSelected {
            selectedIds.removeAll()
        } else {
            selectedIds = Set(bookmarks.map(\.id))
        }
    }

    public func clearSelection() {
        selectedIds.removeAll()
    }

    @discardableResult
    public func addBookmark(
        label: String,
        progress: ReaderProgress,
        note: String? = nil
    ) async throws -> Bookmark {
        let bookmark = Bookmark(label: label, progress: progress, note: note)
        if let updatedBook = try await engine.saveBookmark(bookId: bookId, bookmark: bookmark) {
            self.bookmarks = updatedBook.bookmarks
        }
        return bookmark
    }

    public func jump(to bookmark: Bookmark, using navigator: any ReaderNavigationTarget) async {
        await navigator.navigate(to: bookmark.progress.anchor)
    }

    public func renameBookmark(id: String, newLabel: String, note: String? = nil) async throws {
        let trimmed = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let updatedBook = try await engine.updateBookmark(
            bookId: bookId,
            bookmarkId: id,
            label: trimmed,
            note: note
        ) {
            self.bookmarks = updatedBook.bookmarks
        }
        if editingBookmarkId == id {
            editingBookmarkId = nil
        }
    }

    public func deleteBookmark(id: String) async throws {
        try await deleteBookmarks(ids: [id])
    }

    public func deleteSelectedBookmarks() async throws {
        guard !selectedIds.isEmpty else { return }
        try await deleteBookmarks(ids: Array(selectedIds))
    }

    public func deleteBookmarks(ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        if let updatedBook = try await engine.removeBookmarks(bookId: bookId, bookmarkIds: ids) {
            self.bookmarks = updatedBook.bookmarks
        }
        selectedIds.subtract(ids)
        if let editingBookmarkId, ids.contains(editingBookmarkId) {
            self.editingBookmarkId = nil
        }
    }
}

// MARK: - SwiftUI Bookmark Sheet View

#if canImport(SwiftUI)
public struct BookmarkSheetView: View {
    @Bindable var controller: BookmarkController
    let navigator: any ReaderNavigationTarget
    @State private var draftLabel: String = ""

    public init(controller: BookmarkController, navigator: any ReaderNavigationTarget) {
        self.controller = controller
        self.navigator = navigator
    }

    public var body: some View {
        VStack(spacing: 12) {
            HStack {
                if !controller.selectedIds.isEmpty {
                    Text("\(controller.selectedIds.count) selected")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(controller.allSelected ? "Clear Selection" : "Select All") {
                    controller.toggleSelectAll()
                }
                Button("Delete Selected", role: .destructive) {
                    Task { try? await controller.deleteSelectedBookmarks() }
                }
                .disabled(controller.selectedIds.isEmpty)
            }

            if controller.bookmarks.isEmpty {
                Text("No bookmarks yet")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(controller.bookmarks) { bookmark in
                    HStack {
                        Toggle(isOn: Binding(
                            get: { controller.selectedIds.contains(bookmark.id) },
                            set: { _ in controller.toggleSelection(bookmarkId: bookmark.id) }
                        )) {
                            EmptyView()
                        }
                        .toggleStyle(.checkbox)

                        if controller.editingBookmarkId == bookmark.id {
                            TextField("Bookmark label", text: $draftLabel)
                                .onSubmit {
                                    Task {
                                        try? await controller.renameBookmark(id: bookmark.id, newLabel: draftLabel)
                                    }
                                }
                        } else {
                            Button {
                                Task { await controller.jump(to: bookmark, using: navigator) }
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bookmark.label).font(.headline)
                                    Text("\(BookmarkController.percentLabel(for: bookmark.progress)) · \(bookmark.createdAt)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer()

                        Button {
                            draftLabel = bookmark.label
                            controller.editingBookmarkId = bookmark.id
                        } label: {
                            Image(systemName: "pencil")
                        }
                        .buttonStyle(.borderless)

                        Button(role: .destructive) {
                            Task { try? await controller.deleteBookmark(id: bookmark.id) }
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
        .padding()
        .frame(minWidth: 380, minHeight: 320)
    }
}
#endif
