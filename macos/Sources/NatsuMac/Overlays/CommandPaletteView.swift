import SwiftUI
import NatsuMacCore

/// Floating Liquid Glass Quick Open Command Palette (`⌘K`), accessible from both
/// Library and Reader windows to jump to any book, open window, or command.
struct CommandPaletteView: View {
    @Bindable var store: NatsuStore
    let openReaderWindow: (BookRecord.ID) -> Void
    let openLibraryWindow: () -> Void
    let presentImportPanel: () -> Void

    @Environment(\.openSettings) private var openSettings
    @FocusedValue(\.readerActions) private var readerActions

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var isQueryFocused: Bool

    private var results: [CommandPaletteItem] {
        CommandPaletteEngine.search(
            query: query,
            books: store.books,
            openBookIDs: store.openBookIDs,
            maxResults: 8
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.18)
                .ignoresSafeArea()
                .onTapGesture {
                    close()
                }

            VStack(spacing: 0) {
                // Search Header
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(NatsuThemeTokens.brandBlue)

                    TextField("⌘K · Jump to book or command…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .focused($isQueryFocused)
                        .onChange(of: query) { _, _ in
                            selectedIndex = 0
                        }
                        .onSubmit {
                            activateSelected()
                        }

                    Text("ESC")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)

                Divider()
                    .opacity(0.4)

                // Results List
                if results.isEmpty {
                    Text("No matching books or commands")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 24)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                                let isSelected = index == selectedIndex
                                Button {
                                    execute(item)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: item.symbolName)
                                            .font(.system(size: 15))
                                            .foregroundStyle(isSelected ? NatsuThemeTokens.brandBlue : .secondary)
                                            .frame(width: 22)

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)

                                            Text(item.subtitle)
                                                .font(.system(size: 11))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }

                                        Spacer()

                                        if let badge = item.badge {
                                            Text(badge)
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(isSelected ? NatsuThemeTokens.brandBlue : .secondary)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        isSelected ? NatsuThemeTokens.brandBlue.opacity(0.12) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .onHover { hovering in
                                    if hovering {
                                        selectedIndex = index
                                    }
                                }
                            }
                        }
                        .padding(8)
                    }
                    .frame(maxHeight: 340)
                }
            }
            .frame(width: 500)
            .liquidGlassSurface(cornerRadius: 14, elevated: true)
            .padding(.top, 64)
        }
        .onAppear {
            isQueryFocused = true
        }
        .onKeyPress(.upArrow) {
            selectedIndex = max(0, selectedIndex - 1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            selectedIndex = min(max(0, results.count - 1), selectedIndex + 1)
            return .handled
        }
        .onKeyPress(.escape) {
            close()
            return .handled
        }
    }

    private func activateSelected() {
        guard results.indices.contains(selectedIndex) else { return }
        execute(results[selectedIndex])
    }

    private func execute(_ item: CommandPaletteItem) {
        close()
        switch item.action {
        case .openBook(let id), .focusOpenWindow(let id):
            openReaderWindow(id)
        case .focusLibrary:
            if !store.windowCoordinator.focusLibraryIfOpen() {
                openLibraryWindow()
            }
        case .importBooks:
            presentImportPanel()
        case .openSettings:
            openSettings()
        case .newCollection:
            store.isNewCollectionSheetPresented = true
        case .toggleImmersive:
            if let readerActions {
                readerActions.toggleImmersive()
            } else {
                store.preferences.immersive.toggle()
            }
        case .toggleInspector:
            readerActions?.toggleInspector()
        case .showKeyboardShortcuts:
            store.isShortcutSheetPresented = true
        }
    }

    private func close() {
        store.isCommandPalettePresented = false
    }
}
