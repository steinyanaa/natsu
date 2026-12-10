import AppKit
import SwiftUI
import UniformTypeIdentifiers
import NatsuMacCore

public enum SceneID {
    public static let library = "library-window"
}

/// Bridges macOS AppKit lifecycle events:
/// - Keeps Natsu running in the Dock & menu bar when the last window closes.
/// - Enables automatic macOS window tabbing (`NSWindow.allowsAutomaticWindowTabbing = true`).
/// - Routes Finder double-clicks and Dock drops (`application(_:open:)`) directly into Reader windows.
@MainActor
final class NatsuAppDelegate: NSObject, NSApplicationDelegate {
    var onOpenFileURLs: (([URL]) -> Void)?
    var onReopenLibrary: (() -> Void)?
    private var pendingURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = true
        flushPendingURLsIfReady()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Follow macOS convention: closing the last window keeps the app running in Dock & menu bar.
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            onReopenLibrary?()
        }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let onOpenFileURLs {
            onOpenFileURLs(urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
    }

    func flushPendingURLsIfReady() {
        guard let onOpenFileURLs, !pendingURLs.isEmpty else { return }
        let urls = pendingURLs
        pendingURLs.removeAll()
        onOpenFileURLs(urls)
    }
}

@main
struct NatsuApp: App {
    @NSApplicationDelegateAdaptor(NatsuAppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    @State private var store = NatsuStore()

    var body: some Scene {
        // 1. Primary Library WindowGroup
        WindowGroup("Natsu", id: SceneID.library) {
            LibraryWindowView(
                store: store,
                openReaderWindow: { bookID in
                    openReader(bookID: bookID)
                },
                presentImportPanel: presentImportOpenPanel
            )
            .preferredColorScheme(NatsuThemeTokens.preferredColorScheme(for: store.preferences.themeMode))
            .background(WindowAccessor(role: .library, store: store))
            .onAppear {
                wireAppDelegate()
            }
            .onOpenURL { url in
                handleIncomingFileURLs([url])
            }
            .sheet(isPresented: $store.isShortcutSheetPresented) {
                ShortcutReferenceSheet(language: store.preferences.language)
            }
        }
        .windowStyle(.automatic)
        .windowToolbarStyle(.unified(showsTitle: true))
        .defaultSize(width: 1180, height: 780)
        .commands {
            NatsuCommands(
                store: store,
                openLibraryWindow: { openWindow(id: SceneID.library) },
                openReaderWindow: { bookID in openReader(bookID: bookID) },
                presentImportDialog: presentImportOpenPanel
            )
        }

        // 2. Data-driven Reader WindowGroup (supports multiple side-by-side windows & native macOS tabs)
        WindowGroup("Reader", for: BookRecord.ID.self) { $bookID in
            Group {
                if let bookID, let book = store.book(for: bookID) {
                    ReaderWindowView(
                        bookID: book.id,
                        store: store,
                        openReaderWindow: { targetID in
                            openReader(bookID: targetID)
                        },
                        openLibraryWindow: {
                            if !store.windowCoordinator.focusLibraryIfOpen() {
                                openWindow(id: SceneID.library)
                            }
                        }
                    )
                    .background(WindowAccessor(role: .reader(book.id), store: store))
                } else {
                    ContentUnavailableView(
                        "Book Not Found",
                        systemImage: "book.closed",
                        description: Text("This book is no longer in your Natsu library.")
                    )
                }
            }
            .preferredColorScheme(NatsuThemeTokens.preferredColorScheme(for: store.preferences.themeMode))
            .onAppear {
                wireAppDelegate()
            }
            .onOpenURL { url in
                handleIncomingFileURLs([url])
            }
            .sheet(isPresented: $store.isShortcutSheetPresented) {
                ShortcutReferenceSheet(language: store.preferences.language)
            }
        }
        .windowStyle(.automatic)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1040, height: 780)

        // 3. Native macOS Settings Scene (triggered automatically by Cmd+,)
        Settings {
            SettingsSceneView(store: store)
                .preferredColorScheme(NatsuThemeTokens.preferredColorScheme(for: store.preferences.themeMode))
        }
    }

    @MainActor
    private func wireAppDelegate() {
        appDelegate.onOpenFileURLs = { urls in
            handleIncomingFileURLs(urls)
        }
        appDelegate.onReopenLibrary = {
            if !store.windowCoordinator.focusLibraryIfOpen() {
                openWindow(id: SceneID.library)
            }
        }
        appDelegate.flushPendingURLsIfReady()
    }

    @MainActor
    private func openReader(bookID: BookRecord.ID) {
        store.openOrFocusBook(bookID) { id in
            openWindow(value: id)
        }
    }

    @MainActor
    private func handleIncomingFileURLs(_ urls: [URL]) {
        store.handleOpenFileURLs(urls) { bookID in
            openWindow(value: bookID)
        }
    }

    @MainActor
    private func presentImportOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = "Import Books into Natsu"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [
            UTType(filenameExtension: "epub"),
            UTType.pdf,
            UTType.plainText,
            UTType.zip,
            UTType(filenameExtension: "cbz"),
            UTType(filenameExtension: "cbr"),
            UTType(filenameExtension: "mobi"),
            UTType(filenameExtension: "azw3"),
            UTType(filenameExtension: "rar")
        ].compactMap { $0 }

        if panel.runModal() == .OK {
            let imported = store.importFileURLs(panel.urls)
            if let first = imported.first {
                openReader(bookID: first)
            }
        }
    }
}
