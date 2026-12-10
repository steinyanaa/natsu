import AppKit
import SwiftUI
import UniformTypeIdentifiers
import NatsuMacCore

/// Complete native macOS menu bar covering:
/// Natsu, File, Edit, View, Reader, Bookmarks, Window, and Help.
struct NatsuCommands: Commands {
    let store: NatsuStore
    let openLibraryWindow: () -> Void
    let openReaderWindow: (BookRecord.ID) -> Void
    let presentImportDialog: () -> Void

    @FocusedValue(\.readerActions) private var readerActions
    @FocusedValue(\.libraryActions) private var libraryActions

    var body: some Commands {
        // MARK: - Natsu (App Menu)
        CommandGroup(after: .appInfo) {
            Button("Quick Open…") {
                store.isCommandPalettePresented.toggle()
            }
            .keyboardShortcut("k", modifiers: .command)
        }

        // MARK: - File Menu
        CommandGroup(replacing: .newItem) {
            Button("Import Books…") {
                if let libraryActions {
                    libraryActions.presentImportPanel()
                } else {
                    presentImportDialog()
                }
            }
            .keyboardShortcut("o", modifiers: .command)

            Button("New Library Window") {
                openLibraryWindow()
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Button("New Collection…") {
                store.isNewCollectionSheetPresented = true
            }

            Divider()

            Menu("Open Recent") {
                let recentBooks = store.books
                    .filter { $0.lastOpenedAt != nil }
                    .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
                    .prefix(8)

                if recentBooks.isEmpty {
                    Text("No Recent Books")
                } else {
                    ForEach(Array(recentBooks)) { book in
                        Button("\(book.title) (\(book.format.displayName))") {
                            store.openOrFocusBook(book.id, openNewWindow: openReaderWindow)
                        }
                    }
                }
            }
        }

        // MARK: - Edit Menu (Find in Book)
        CommandGroup(after: .textEditing) {
            Divider()

            Button("Find in Book…") {
                readerActions?.openSearch()
            }
            .keyboardShortcut("f", modifiers: .command)
            .disabled(readerActions == nil)
        }

        // MARK: - View Menu
        CommandGroup(after: .sidebar) {
            Button("Toggle Inspector") {
                readerActions?.toggleInspector()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(readerActions == nil)

            Toggle(
                "Immersive Mode",
                isOn: Binding(
                    get: { readerActions?.isImmersive ?? store.preferences.immersive },
                    set: { _ in
                        if let readerActions {
                            readerActions.toggleImmersive()
                        } else {
                            store.preferences.immersive.toggle()
                        }
                    }
                )
            )
            .disabled(readerActions == nil)

            Divider()

            Button("Decrease Brightness") {
                if let readerActions {
                    readerActions.brightnessDown()
                } else {
                    store.adjustBrightness(delta: -0.05)
                }
            }

            Button("Increase Brightness") {
                if let readerActions {
                    readerActions.brightnessUp()
                } else {
                    store.adjustBrightness(delta: 0.05)
                }
            }

            Divider()

            Button("Library Grid View") {
                libraryActions?.setViewMode(.grid)
            }
            .keyboardShortcut("1", modifiers: .command)
            .disabled(libraryActions == nil)

            Button("Library List View") {
                libraryActions?.setViewMode(.list)
            }
            .keyboardShortcut("2", modifiers: .command)
            .disabled(libraryActions == nil)
        }

        // MARK: - Reader Menu
        CommandMenu("Reader") {
            Button("Next Page") {
                readerActions?.nextPage()
            }
            .disabled(readerActions == nil)

            Button("Previous Page") {
                readerActions?.previousPage()
            }
            .disabled(readerActions == nil)

            Divider()

            Toggle(
                "Auto-Scroll",
                isOn: Binding(
                    get: { readerActions?.isAutoScrolling ?? false },
                    set: { _ in readerActions?.toggleAutoScroll() }
                )
            )
            .disabled(readerActions == nil)

            Button("Slower Auto-Scroll") {
                store.adjustAutoScrollSpeed(delta: -10)
            }
            .disabled(readerActions == nil)

            Button("Faster Auto-Scroll") {
                store.adjustAutoScrollSpeed(delta: 10)
            }
            .disabled(readerActions == nil)

            Divider()

            Toggle(
                "Read Aloud",
                isOn: Binding(
                    get: { readerActions?.isReadingAloud ?? false },
                    set: { _ in readerActions?.toggleReadAloud() }
                )
            )
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(readerActions == nil)
        }

        // MARK: - Bookmarks Menu
        CommandMenu("Bookmarks") {
            Button("Add Bookmark") {
                readerActions?.addBookmark()
            }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(readerActions == nil)

            Divider()

            Button("Show Table of Contents") {
                readerActions?.selectInspectorTab(.contents)
            }
            .keyboardShortcut("1", modifiers: [.command, .option])
            .disabled(readerActions == nil)

            Button("Show Bookmarks") {
                readerActions?.selectInspectorTab(.bookmarks)
            }
            .keyboardShortcut("2", modifiers: [.command, .option])
            .disabled(readerActions == nil)

            Button("Show Notes & Highlights") {
                readerActions?.selectInspectorTab(.notes)
            }
            .keyboardShortcut("3", modifiers: [.command, .option])
            .disabled(readerActions == nil)
        }

        // MARK: - Window Menu
        CommandGroup(after: .windowList) {
            Divider()

            Button("Show Library Window") {
                if !store.windowCoordinator.focusLibraryIfOpen() {
                    openLibraryWindow()
                }
            }
            .keyboardShortcut("0", modifiers: .command)

            if !store.openBookIDs.isEmpty {
                Divider()
                ForEach(store.books.filter { store.openBookIDs.contains($0.id) }) { book in
                    Button("Reader: \(book.title)") {
                        store.openOrFocusBook(book.id, openNewWindow: openReaderWindow)
                    }
                }
            }
        }

        // MARK: - Help Menu
        CommandGroup(replacing: .help) {
            Button("Keyboard Shortcuts") {
                store.isShortcutSheetPresented = true
            }
            .keyboardShortcut("/", modifiers: .command)

            Divider()

            Button("Natsu Documentation") {
                if let url = URL(string: "https://github.com/steinyanaa/natsu") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }
}
