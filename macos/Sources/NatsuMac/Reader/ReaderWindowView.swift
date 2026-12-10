import SwiftUI
import NatsuMacCore

struct ReaderWindowView: View {
    let bookID: BookRecord.ID
    @Bindable var store: NatsuStore
    let openReaderWindow: (BookRecord.ID) -> Void
    let openLibraryWindow: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var snapshot: ReaderDocumentSnapshot?
    @State private var currentChapterIndex: Int = 3
    @State private var currentPage: Int = 118
    @State private var showInspector: Bool = true
    @State private var inspectorTab: ReaderInspectorTab = .contents

    @State private var isImmersive: Bool = false
    @State private var isChromeVisible: Bool = true
    @State private var chromeHideTask: Task<Void, Never>?

    @State private var isAutoScrolling: Bool = false
    @State private var isReadingAloud: Bool = false
    @State private var isSearchVisible: Bool = false
    @State private var searchQuery: String = ""
    @State private var showQuickTypographyPopover: Bool = false
    @FocusState private var isSearchFieldFocused: Bool

    private var book: BookRecord? {
        store.book(for: bookID)
    }

    private var activeChapter: TextChapter? {
        guard let chapters = snapshot?.chapters, !chapters.isEmpty else { return nil }
        let safeIndex = min(max(0, currentChapterIndex), chapters.count - 1)
        return chapters[safeIndex]
    }

    private var totalPages: Int {
        snapshot?.totalPages ?? book?.progress?.total ?? 280
    }

    private var progressPercent: Double {
        guard totalPages > 0 else { return 0 }
        return min(100, max(0, (Double(currentPage) / Double(totalPages)) * 100.0))
    }

    private var searchMatches: [ReaderSearchMatch] {
        guard let snapshot, !searchQuery.isEmpty else { return [] }
        return store.readerEngine.search(query: searchQuery, in: snapshot)
    }

    var body: some View {
        ZStack {
            readerCanvas
                .inspector(isPresented: $showInspector) {
                    readerInspector
                        .inspectorColumnWidth(min: 220, ideal: 250, max: 320)
                }

            if store.isCommandPalettePresented {
                CommandPaletteView(
                    store: store,
                    openReaderWindow: openReaderWindow,
                    openLibraryWindow: openLibraryWindow,
                    presentImportPanel: {}
                )
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                .zIndex(50)
            }
        }
        .animation(.easeOut(duration: 0.16), value: store.isCommandPalettePresented)
        .navigationTitle(book?.title ?? "Reader")
        .toolbar {
            readerToolbarContent
        }
        // Native auto-hide in immersive mode without ever overlapping macOS traffic lights
        .toolbarVisibility(isChromeVisible ? .visible : .hidden, for: .windowToolbar)
        .onContinuousHover { phase in
            guard isImmersive else { return }
            if case .active(let location) = phase, location.y < 52 {
                revealChromeTemporarily()
            }
        }
        // Single-source-of-truth keyboard routing via ShortcutRouter (zero duplicate triggers)
        .focusable()
        .onKeyPress { keyPress in
            handleKeyPress(keyPress)
        }
        .focusedSceneValue(
            \.readerActions,
            ReaderWindowActions(
                bookID: bookID,
                isImmersive: isImmersive,
                isInspectorVisible: showInspector,
                isAutoScrolling: isAutoScrolling,
                isReadingAloud: isReadingAloud,
                nextPage: stepNextPage,
                previousPage: stepPreviousPage,
                toggleAutoScroll: { isAutoScrolling.toggle() },
                toggleReadAloud: { isReadingAloud.toggle() },
                toggleImmersive: toggleImmersiveMode,
                toggleInspector: { withAnimation { showInspector.toggle() } },
                selectInspectorTab: { tab in
                    withAnimation {
                        inspectorTab = tab
                        showInspector = true
                    }
                },
                openSearch: {
                    withAnimation {
                        isSearchVisible = true
                        isSearchFieldFocused = true
                    }
                },
                addBookmark: addBookmarkAtCurrentPosition,
                brightnessDown: { store.adjustBrightness(delta: -0.05) },
                brightnessUp: { store.adjustBrightness(delta: 0.05) }
            )
        )
        .task(id: bookID) {
            await loadBookSnapshot()
        }
        .onDisappear {
            chromeHideTask?.cancel()
        }
    }

    // MARK: - Native macOS Reader Toolbar

    @ToolbarContentBuilder
    private var readerToolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                withAnimation {
                    showInspector.toggle()
                }
            } label: {
                Label("Toggle Inspector", systemImage: "sidebar.trailing")
            }
            .help("Show or hide Inspector (⌥⌘I)")
        }

        ToolbarItem(placement: .principal) {
            VStack(spacing: 1) {
                Text(book?.title ?? "Reader")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text("\(book?.format.displayName ?? "EPUB") · \(Int(progressPercent.rounded()))%")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                isReadingAloud.toggle()
            } label: {
                Label("Read Aloud", systemImage: isReadingAloud ? "speaker.wave.2.fill" : "speaker.wave.2")
            }
            .tint(isReadingAloud ? NatsuThemeTokens.brandBlue : nil)
            .help("Read Aloud (⇧⌘R)")

            Button {
                isAutoScrolling.toggle()
            } label: {
                Label("Auto-Scroll", systemImage: "arrow.up.and.down")
            }
            .tint(isAutoScrolling ? NatsuThemeTokens.brandBlue : nil)
            .help("Toggle Auto-Scroll (Space)")

            Button {
                addBookmarkAtCurrentPosition()
            } label: {
                let hasBookmark = book?.bookmarks.contains(where: { $0.progress.current == currentPage }) ?? false
                Label("Bookmark", systemImage: hasBookmark ? "bookmark.fill" : "bookmark")
            }
            .tint(NatsuThemeTokens.brandBlue)
            .help("Add Bookmark (⌘D)")

            Button {
                showQuickTypographyPopover.toggle()
            } label: {
                Label("Display Settings", systemImage: "slider.horizontal.3")
            }
            .popover(isPresented: $showQuickTypographyPopover, arrowEdge: .bottom) {
                quickDisplayPopover
            }
            .help("Reader display controls")
        }
    }

    // MARK: - Reading Viewport

    private var readerCanvas: some View {
        let preset = store.preferences.readerColorPreset
        let pageBg = NatsuThemeTokens.readerPageBackground(preset: preset, colorScheme: colorScheme)
        let pageFg = NatsuThemeTokens.readerPageForeground(preset: preset, colorScheme: colorScheme)
        let secondaryFg = NatsuThemeTokens.readerSecondaryForeground(preset: preset, colorScheme: colorScheme)

        return ZStack(alignment: .top) {
            pageBg.ignoresSafeArea()

            VStack(spacing: 0) {
                if isSearchVisible {
                    inBookSearchBar
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let chapter = activeChapter {
                            Text(chapter.title.uppercased())
                                .font(.system(size: 11, weight: .semibold))
                                .tracking(1.1)
                                .foregroundStyle(secondaryFg)

                            ForEach(Array(chapter.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                                Text(paragraph)
                                    .font(.system(
                                        size: store.preferences.fontSize,
                                        design: store.preferences.fontFamily == .sans || store.preferences.fontFamily == .anthropicSans ? .default : .serif
                                    ))
                                    .lineSpacing(max(4, (store.preferences.lineHeight - 1.0) * store.preferences.fontSize * 0.65))
                                    .foregroundStyle(pageFg)
                                    .textSelection(.enabled)
                            }
                        } else {
                            ProgressView("Loading book…")
                                .frame(maxWidth: .infinity, minHeight: 240)
                        }
                    }
                    .frame(maxWidth: store.preferences.columnWidth, alignment: .leading)
                    .padding(.horizontal, horizontalMarginPadding)
                    .padding(.vertical, 36)
                    .frame(maxWidth: .infinity)
                }

                Divider()
                    .opacity(0.35)

                HStack {
                    Button {
                        stepPreviousPage()
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(secondaryFg)

                    Text("Page \(currentPage) of \(totalPages)")
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(secondaryFg)

                    Spacer()

                    if isAutoScrolling {
                        Label("Auto-Scroll \(Int(store.preferences.autoScrollSpeed)) px/s", systemImage: "play.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(NatsuThemeTokens.brandBlue)
                            .padding(.trailing, 10)
                    }

                    Text("\(activeChapter?.estimatedReadingMinutes ?? 12) min left in chapter")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(secondaryFg)

                    Button {
                        stepNextPage()
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(secondaryFg)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
            }

            // Brightness dimming overlay
            if store.preferences.brightness < 0.99 {
                Color.black
                    .opacity(1.0 - store.preferences.brightness)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
    }

    private var horizontalMarginPadding: CGFloat {
        switch store.preferences.pageMargin {
        case .narrow: return 24
        case .normal: return 48
        case .wide: return 80
        }
    }

    // MARK: - In-Book Search Bar (Cmd+F)

    private var inBookSearchBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Find in book…", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .focused($isSearchFieldFocused)
                if !searchQuery.isEmpty {
                    Text("\(searchMatches.count) matches")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Button {
                    withAnimation {
                        isSearchVisible = false
                        searchQuery = ""
                        isSearchFieldFocused = false
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .liquidGlassSurface(cornerRadius: 10)

            if !searchMatches.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(searchMatches.prefix(6)) { match in
                            Button {
                                jumpToChapter(id: match.chapterId, page: match.pageIndex)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(match.chapterTitle) · Page \(match.pageIndex)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(NatsuThemeTokens.brandBlue)
                                    Text(match.excerpt)
                                        .font(.caption)
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 180)
                .liquidGlassSurface(cornerRadius: 10)
            }
        }
        .frame(maxWidth: 520)
    }

    // MARK: - Collapsible Right Inspector (Contents / Bookmarks / Notes)

    private var readerInspector: some View {
        VStack(spacing: 12) {
            Picker("Inspector Section", selection: $inspectorTab) {
                ForEach(ReaderInspectorTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 12)
            .padding(.top, 12)

            switch inspectorTab {
            case .contents:
                List(snapshot?.toc ?? []) { item in
                    let isSelected = activeChapter?.id == item.id
                    Button {
                        jumpToChapter(id: item.id, page: item.pageIndex ?? currentPage)
                    } label: {
                        HStack {
                            Text(item.label)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? NatsuThemeTokens.brandBlue : .primary)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 6)
                        .background(
                            isSelected ? NatsuThemeTokens.brandBlue.opacity(0.12) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)

            case .bookmarks:
                let bookmarks = book?.bookmarks ?? []
                if bookmarks.isEmpty {
                    ContentUnavailableView(
                        "No Bookmarks",
                        systemImage: "bookmark",
                        description: Text("Press ⌘D to bookmark this page.")
                    )
                } else {
                    List(bookmarks) { bookmark in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(bookmark.label)
                                .font(.system(size: 13, weight: .medium))
                            if let note = bookmark.note, !note.isEmpty {
                                Text(note)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let chapterId = bookmark.progress.chapterId {
                                jumpToChapter(id: chapterId, page: bookmark.progress.current)
                            } else {
                                updatePage(bookmark.progress.current)
                            }
                        }
                        .contextMenu {
                            Button("Delete Bookmark", role: .destructive) {
                                store.removeBookmark(for: bookID, bookmarkID: bookmark.id)
                            }
                        }
                    }
                    .listStyle(.sidebar)
                    .scrollContentBackground(.hidden)
                }

            case .notes:
                let highlights = book?.highlights ?? []
                if highlights.isEmpty {
                    ContentUnavailableView(
                        "No Notes or Highlights",
                        systemImage: "highlighter",
                        description: Text("Highlights and reading notes stay synced across windows.")
                    )
                } else {
                    List(highlights) { highlight in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("“\(highlight.selectedText)”")
                                .font(.system(size: 12, design: .serif))
                                .lineLimit(3)
                            if let note = highlight.note, !note.isEmpty {
                                Text(note)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                        .contextMenu {
                            Button("Delete Highlight", role: .destructive) {
                                store.removeHighlight(for: bookID, highlightID: highlight.id)
                            }
                        }
                    }
                    .listStyle(.sidebar)
                    .scrollContentBackground(.hidden)
                }
            }
        }
        .background(.ultraThinMaterial)
    }

    // MARK: - Quick Display Popover

    private var quickDisplayPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Reader Appearance")
                .font(.headline)

            Picker("Paper", selection: $store.preferences.readerColorPreset) {
                ForEach(ReaderColorPreset.allCases) { preset in
                    Text(preset.displayName).tag(preset)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Font Size")
                Slider(value: $store.preferences.fontSize, in: 14...28, step: 1)
                Text("\(Int(store.preferences.fontSize))pt")
                    .monospacedDigit()
                    .frame(width: 36, alignment: .trailing)
            }

            HStack {
                Text("Brightness")
                Slider(value: $store.preferences.brightness, in: 0.4...1.0, step: 0.05)
                Text("\(Int((store.preferences.brightness * 100).rounded()))%")
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }

            Toggle("Immersive Mode (I)", isOn: Binding(
                get: { isImmersive },
                set: { _ in toggleImmersiveMode() }
            ))
        }
        .padding(16)
        .frame(width: 300)
    }

    // MARK: - Actions & Single-Source Keyboard Dispatch

    private func loadBookSnapshot() async {
        guard let book else { return }
        if let loaded = try? await store.readerEngine.loadDocument(for: book) {
            snapshot = loaded
            if let savedPage = book.progress?.current, savedPage > 0 {
                currentPage = min(loaded.totalPages, savedPage)
            } else {
                currentPage = 1
            }
            if let chapterId = book.progress?.chapterId,
               let idx = loaded.chapters.firstIndex(where: { $0.id == chapterId }) {
                currentChapterIndex = idx
            } else {
                currentChapterIndex = 0
            }
        }
        isImmersive = store.preferences.immersive
        isChromeVisible = !isImmersive
    }

    private func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        guard let mappedKey = mapKeyPress(press) else { return .ignored }
        let modifiers = mapModifiers(press.modifiers)

        guard let action = ShortcutRouter.resolve(
            key: mappedKey,
            modifiers: modifiers,
            readingDirection: store.preferences.readingDirection,
            isEditingText: isSearchFieldFocused
        ) else {
            return .ignored
        }

        switch action {
        case .nextPage, .scrollDown:
            stepNextPage()
        case .previousPage, .scrollUp:
            stepPreviousPage()
        case .toggleAutoScroll:
            isAutoScrolling.toggle()
        case .decreaseAutoScrollSpeed:
            store.adjustAutoScrollSpeed(delta: -10)
        case .increaseAutoScrollSpeed:
            store.adjustAutoScrollSpeed(delta: 10)
        case .toggleImmersive:
            toggleImmersiveMode()
        case .brightnessDown:
            store.adjustBrightness(delta: -0.05)
            revealChromeTemporarily()
        case .brightnessUp:
            store.adjustBrightness(delta: 0.05)
            revealChromeTemporarily()
        case .openSearch:
            withAnimation {
                isSearchVisible = true
                isSearchFieldFocused = true
            }
        case .openCommandPalette:
            store.isCommandPalettePresented.toggle()
        case .toggleShortcutHelp:
            store.isShortcutSheetPresented.toggle()
        case .dismissOverlays:
            withAnimation {
                store.isCommandPalettePresented = false
                store.isShortcutSheetPresented = false
                isSearchVisible = false
                isSearchFieldFocused = false
                showQuickTypographyPopover = false
            }
        }

        return .handled
    }

    private func mapKeyPress(_ press: KeyPress) -> ShortcutKey? {
        switch press.key {
        case .space: return .space
        case .leftArrow: return .arrowLeft
        case .rightArrow: return .arrowRight
        case .upArrow: return .arrowUp
        case .downArrow: return .arrowDown
        case .pageUp: return .pageUp
        case .pageDown: return .pageDown
        case .escape: return .escape
        default:
            let chars = press.characters
            return chars.isEmpty ? nil : .character(chars)
        }
    }

    private func mapModifiers(_ modifiers: EventModifiers) -> ShortcutModifiers {
        var result: ShortcutModifiers = []
        if modifiers.contains(.command) { result.insert(.command) }
        if modifiers.contains(.shift) { result.insert(.shift) }
        if modifiers.contains(.option) { result.insert(.option) }
        if modifiers.contains(.control) { result.insert(.control) }
        return result
    }

    private func stepNextPage() {
        updatePage(min(totalPages, currentPage + 1))
    }

    private func stepPreviousPage() {
        updatePage(max(1, currentPage - 1))
    }

    private func updatePage(_ page: Int) {
        currentPage = min(totalPages, max(1, page))
        let pct = totalPages > 0 ? (Double(currentPage) / Double(totalPages)) * 100.0 : 0
        let chapter = activeChapter
        store.updateProgress(
            for: bookID,
            progress: ReaderProgress(
                kind: book?.format.category == .novels ? .epub : .page,
                current: currentPage,
                total: totalPages,
                percent: pct,
                label: chapter?.title,
                chapterId: chapter?.id,
                pageIndex: currentPage
            )
        )
    }

    private func jumpToChapter(id: String, page: Int) {
        if let idx = snapshot?.chapters.firstIndex(where: { $0.id == id }) {
            currentChapterIndex = idx
        }
        updatePage(page)
    }

    private func addBookmarkAtCurrentPosition() {
        let chapterTitle = activeChapter?.title ?? "Page \(currentPage)"
        let progress = ReaderProgress(
            kind: book?.format.category == .novels ? .epub : .page,
            current: currentPage,
            total: totalPages,
            percent: progressPercent,
            label: chapterTitle,
            chapterId: activeChapter?.id,
            pageIndex: currentPage
        )
        store.addBookmark(for: bookID, label: "\(chapterTitle) (p. \(currentPage))", progress: progress)
    }

    private func toggleImmersiveMode() {
        isImmersive.toggle()
        store.preferences.immersive = isImmersive
        withAnimation(.easeInOut(duration: 0.2)) {
            isChromeVisible = !isImmersive
        }
    }

    private func revealChromeTemporarily() {
        guard isImmersive else { return }
        chromeHideTask?.cancel()
        withAnimation(.easeInOut(duration: 0.18)) {
            isChromeVisible = true
        }
        let delayMs = max(1200, store.preferences.readerChromeDelayMs)
        chromeHideTask = Task {
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if isImmersive {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isChromeVisible = false
                    }
                }
            }
        }
    }
}
