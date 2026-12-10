import SwiftUI
import UniformTypeIdentifiers
import NatsuMacCore

struct LibraryWindowView: View {
    @Bindable var store: NatsuStore
    let openReaderWindow: (BookRecord.ID) -> Void
    let presentImportPanel: () -> Void

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var selectedDestination: LibrarySidebarDestination? = .library
    @State private var formatFilter: BookFormatFilter = .all
    @State private var searchQuery: String = ""
    @State private var sortOption: LibrarySortOption = .recent
    @State private var viewMode: LibraryViewMode = .grid
    @State private var newCollectionName: String = ""
    @State private var newCollectionSymbol: String = "folder"
    @State private var isDropTargeted: Bool = false

    private var activeDestination: LibrarySidebarDestination {
        selectedDestination ?? .library
    }

    private var displayedBooks: [BookRecord] {
        store.filteredBooks(
            destination: activeDestination,
            formatFilter: formatFilter,
            searchQuery: searchQuery,
            sort: sortOption
        )
    }

    var body: some View {
        ZStack {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                sidebarContent
                    .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
            } detail: {
                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationSplitViewStyle(.balanced)
            .searchable(text: $searchQuery, placement: .toolbar, prompt: "Search")
            .toolbar {
                libraryToolbarContent
            }
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleFileDrop(providers: providers)
            }
            .overlay {
                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(NatsuThemeTokens.brandBlue, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                        .background(NatsuThemeTokens.brandBlue.opacity(0.08))
                        .padding(12)
                        .allowsHitTesting(false)
                }
            }

            if store.isCommandPalettePresented {
                CommandPaletteView(
                    store: store,
                    openReaderWindow: openReaderWindow,
                    openLibraryWindow: {},
                    presentImportPanel: presentImportPanel
                )
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                .zIndex(50)
            }
        }
        .animation(.easeOut(duration: 0.16), value: store.isCommandPalettePresented)
        .focusedSceneValue(
            \.libraryActions,
            LibraryWindowActions(
                viewMode: viewMode,
                setViewMode: { mode in viewMode = mode },
                toggleSidebar: {
                    withAnimation {
                        columnVisibility = (columnVisibility == .detailOnly) ? .all : .detailOnly
                    }
                },
                presentImportPanel: presentImportPanel,
                presentNewCollection: { store.isNewCollectionSheetPresented = true },
                presentOnlineSearch: { store.isOnlineSearchSheetPresented = true }
            )
        )
        .sheet(isPresented: $store.isNewCollectionSheetPresented) {
            newCollectionSheet
        }
        .sheet(isPresented: $store.isOnlineSearchSheetPresented) {
            onlineSearchSheet
        }
    }

    // MARK: - Liquid Glass Sidebar (Clears macOS Traffic Lights Automatically)

    private var sidebarContent: some View {
        VStack(spacing: 0) {
            // Brand header sits naturally inside NavigationSplitView's safe area below traffic lights
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(NatsuThemeTokens.brandBlue)
                        .frame(width: 26, height: 26)
                    Text("夏")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Natsu")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Local Archive")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 10)

            List(selection: $selectedDestination) {
                Section {
                    Label("Library", systemImage: "books.vertical")
                        .tag(LibrarySidebarDestination.library)
                    Label("Recent", systemImage: "clock")
                        .tag(LibrarySidebarDestination.recent)
                    Label("Stats", systemImage: "chart.bar.xaxis")
                        .tag(LibrarySidebarDestination.stats)
                }

                Section("Collections") {
                    ForEach(store.collections) { collection in
                        Label(collection.name, systemImage: collection.symbolName)
                            .badge(collection.bookIds.count)
                            .tag(LibrarySidebarDestination.collection(collection.id))
                            .contextMenu {
                                Button("Delete Collection", role: .destructive) {
                                    if selectedDestination == .collection(collection.id) {
                                        selectedDestination = .library
                                    }
                                    store.deleteCollection(collection.id)
                                }
                            }
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)

            Divider()

            Button {
                store.isNewCollectionSheetPresented = true
            } label: {
                Label("New Collection", systemImage: "plus")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(NatsuThemeTokens.brandBlue)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(.ultraThinMaterial)
    }

    // MARK: - Unified macOS Toolbar

    @ToolbarContentBuilder
    private var libraryToolbarContent: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Format", selection: $formatFilter) {
                ForEach(BookFormatFilter.allCases) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 280)
            .help("Filter library by format")
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Picker("Sort By", selection: $sortOption) {
                    ForEach(LibrarySortOption.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
            }
            .help("Sort books")

            Picker("View Mode", selection: $viewMode) {
                Label("Grid", systemImage: "square.grid.2x2").tag(LibraryViewMode.grid)
                Label("List", systemImage: "list.bullet").tag(LibraryViewMode.list)
            }
            .pickerStyle(.segmented)
            .help("Switch between Grid and List view")

            Button {
                store.isOnlineSearchSheetPresented = true
            } label: {
                Text("Online")
            }
            .help("Search online book sources")

            Button {
                presentImportPanel()
            } label: {
                Label("Import", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.borderedProminent)
            .tint(NatsuThemeTokens.brandBlue)
            .help("Import local books (⌘O)")
        }
    }

    // MARK: - Detail Content

    @ViewBuilder
    private var detailContent: some View {
        switch activeDestination {
        case .stats:
            LibraryStatsView(store: store)
        case .library, .recent, .collection:
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if activeDestination == .library, let current = store.continueReadingBook {
                        continueReadingBanner(book: current)
                    }

                    if displayedBooks.isEmpty {
                        ContentUnavailableView(
                            "No Books Found",
                            systemImage: "books.vertical",
                            description: Text("Import EPUB, PDF, CBZ, MOBI, or TXT files, or adjust your search filter.")
                        )
                        .frame(maxWidth: .infinity, minHeight: 320)
                    } else if viewMode == .grid {
                        booksGrid
                    } else {
                        booksList
                    }
                }
                .padding(20)
            }
            .background(.background)
        }
    }

    private func continueReadingBanner(book: BookRecord) -> some View {
        HStack(spacing: 14) {
            BookCoverThumbnail(book: book)
                .frame(width: 44, height: 60)

            VStack(alignment: .leading, spacing: 3) {
                Text("CONTINUE READING")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(NatsuThemeTokens.brandBlue)

                Text(book.title)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)

                let chapterLabel = book.progress?.label ?? "In progress"
                Text("\(chapterLabel) · \(Int(book.progressPercent.rounded()))% completed")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                openReaderWindow(book.id)
            } label: {
                HStack(spacing: 4) {
                    Text("Resume")
                    Image(systemName: "arrow.right")
                        .font(.system(size: 11, weight: .semibold))
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(NatsuThemeTokens.brandBlue)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(NatsuThemeTokens.brandBlue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .liquidGlassSurface(cornerRadius: 14)
    }

    private var booksGrid: some View {
        let columns = [GridItem(.adaptive(minimum: 150, maximum: 195), spacing: 18)]
        return LazyVGrid(columns: columns, spacing: 22) {
            ForEach(displayedBooks) { book in
                Button {
                    openReaderWindow(book.id)
                } label: {
                    BookGridTile(
                        book: book,
                        isOpenInWindow: store.openBookIDs.contains(book.id)
                    )
                }
                .buttonStyle(.plain)
                .contextMenu {
                    bookContextMenu(for: book)
                }
            }
        }
    }

    private var booksList: some View {
        LazyVStack(spacing: 8) {
            ForEach(displayedBooks) { book in
                Button {
                    openReaderWindow(book.id)
                } label: {
                    HStack(spacing: 12) {
                        BookCoverThumbnail(book: book)
                            .frame(width: 36, height: 48)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(book.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .lineLimit(1)
                                if store.openBookIDs.contains(book.id) {
                                    Text("Open")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(NatsuThemeTokens.brandBlue)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(NatsuThemeTokens.brandBlue.opacity(0.12), in: Capsule())
                                }
                            }
                            Text(book.author ?? book.fileName)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(book.format.displayName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.quaternary, in: Capsule())

                        ProgressView(value: book.progressPercent, total: 100)
                            .frame(width: 80)
                            .tint(NatsuThemeTokens.brandBlue)

                        Text("\(Int(book.progressPercent.rounded()))%")
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 38, alignment: .trailing)
                    }
                    .padding(10)
                    .liquidGlassSurface(cornerRadius: 10)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    bookContextMenu(for: book)
                }
            }
        }
    }

    @ViewBuilder
    private func bookContextMenu(for book: BookRecord) -> some View {
        Button("Open in Reader Window") {
            openReaderWindow(book.id)
        }
        Menu("Collections") {
            ForEach(store.collections) { col in
                let isMember = col.bookIds.contains(book.id)
                Button {
                    store.toggleBook(book.id, inCollection: col.id)
                } label: {
                    Label(col.name, systemImage: isMember ? "checkmark" : col.symbolName)
                }
            }
        }
        Divider()
        Button("Remove from Library", role: .destructive) {
            store.removeBook(book.id)
        }
    }

    // MARK: - Sheets

    private var newCollectionSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Collection")
                .font(.headline)

            TextField("Collection Name", text: $newCollectionName)
                .textFieldStyle(.roundedBorder)

            Picker("Icon", selection: $newCollectionSymbol) {
                Label("Folder", systemImage: "folder").tag("folder")
                Label("Sun", systemImage: "sun.max").tag("sun.max")
                Label("Manga", systemImage: "books.vertical").tag("books.vertical")
                Label("Novel", systemImage: "book.closed").tag("book.closed")
                Label("Star", systemImage: "star").tag("star")
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    newCollectionName = ""
                    store.isNewCollectionSheetPresented = false
                }
                .keyboardShortcut(.cancelAction)

                Button("Create") {
                    if let created = store.createCollection(name: newCollectionName, symbolName: newCollectionSymbol) {
                        selectedDestination = .collection(created.id)
                    }
                    newCollectionName = ""
                    store.isNewCollectionSheetPresented = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(newCollectionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 340)
    }

    private var onlineSearchSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Online Book Sources", systemImage: "globe")
                    .font(.headline)
                Spacer()
                Button("Done") {
                    store.isOnlineSearchSheetPresented = false
                }
                .keyboardShortcut(.cancelAction)
            }
            Text("Configured sources (\(store.preferences.onlineSources.filter(\.enabled).count) enabled):")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            List(store.preferences.onlineSources) { source in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(source.name)
                            .fontWeight(.medium)
                        Text(source.value)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(source.kind.displayName)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
            }
            .frame(height: 180)

            Text("Manage or add custom online sources in Settings (⌘,) → Online Sources.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 460)
    }

    private func handleFileDrop(providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            handled = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                Task { @MainActor in
                    store.handleOpenFileURLs([url], openNewWindow: openReaderWindow)
                }
            }
        }
        return handled
    }
}

private struct BookCoverThumbnail: View {
    let book: BookRecord

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(NatsuThemeTokens.coverGradient(seed: book.coverSeed))

            VStack(alignment: .leading, spacing: 2) {
                Text(book.format.displayName)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.28), in: Capsule())
                Spacer()
                Text(book.title)
                    .font(.system(size: 11, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            }
            .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(.white.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
    }
}

private struct BookGridTile: View {
    let book: BookRecord
    let isOpenInWindow: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                BookCoverThumbnail(book: book)
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)

                if isOpenInWindow {
                    Image(systemName: "macwindow")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(NatsuThemeTokens.brandBlue.opacity(0.9), in: Circle())
                        .padding(6)
                        .help("Open in a Reader window")
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(book.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)

                HStack(spacing: 8) {
                    ProgressView(value: book.progressPercent, total: 100)
                        .tint(NatsuThemeTokens.brandBlue)
                    Text("\(Int(book.progressPercent.rounded()))%")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct LibraryStatsView: View {
    let store: NatsuStore

    var body: some View {
        let stats = store.goalStats
        let weekly = store.weeklyStats
        let maxMinutes = max(1, weekly.map(\.minutes).max() ?? 1)

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Reading Statistics")
                    .font(.title2.weight(.semibold))

                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Daily Goal")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text("\(stats.todayMinutes) / \(stats.dailyGoalMinutes) min")
                            .font(.title3.weight(.bold).monospacedDigit())
                        ProgressView(value: stats.progressFraction)
                            .tint(NatsuThemeTokens.brandBlue)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .liquidGlassSurface(cornerRadius: 14)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Current Streak")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Label("\(stats.streak) days", systemImage: "flame.fill")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.orange)
                        Text(stats.goalReachedToday ? "Goal reached today" : "Keep reading to hit today's goal")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .liquidGlassSurface(cornerRadius: 14)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Last 7 Days")
                        .font(.headline)

                    HStack(alignment: .bottom, spacing: 14) {
                        ForEach(weekly) { day in
                            VStack(spacing: 6) {
                                Text("\(day.minutes)m")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(NatsuThemeTokens.brandBlue.gradient)
                                    .frame(height: max(8, CGFloat(day.minutes) / CGFloat(maxMinutes) * 140))
                                Text(day.date)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 185, alignment: .bottom)
                }
                .padding(16)
                .liquidGlassSurface(cornerRadius: 14)
            }
            .padding(24)
        }
    }
}
