import NatsuCore
import SwiftUI

/// Unified native macOS SwiftUI reader supporting EPUB, TXT, MOBI, AZW3, and PDF
/// with Liquid Glass chrome, TOC sidebar, and native footnote overlays.
public struct NatsuReaderView: View {
    public let fileURL: URL
    public let format: BookFormat
    @Binding public var preferences: ReaderPreferences
    public let savedProgress: ReaderProgress?
    public let onProgress: (ReaderProgress) -> Void

    @State private var parsedDocument: ParsedTextDocument?
    @State private var epubParser: EpubArchiveParser?
    @State private var loadError: String?
    @State private var showToc: Bool = false
    @State private var jumpTargetId: String?
    @State private var noteOverlay: NoteOverlay?
    @State private var pinnedNotes: [PinnedNote] = []
    @State private var pdfManualScale: Double = 1.05
    @State private var comicManualScale: Double = 1.0
    @State private var currentProgressLabel: String = "0%"

    public init(
        fileURL: URL,
        format: BookFormat,
        preferences: Binding<ReaderPreferences>,
        savedProgress: ReaderProgress? = nil,
        onProgress: @escaping (ReaderProgress) -> Void
    ) {
        self.fileURL = fileURL
        self.format = format
        self._preferences = preferences
        self.savedProgress = savedProgress
        self.onProgress = onProgress
    }

    private var isMangaEpub: Bool {
        guard let doc = parsedDocument else { return false }
        return MangaEpubLayoutEngine.isMangaEpub(document: doc)
    }

    public var body: some View {
        ZStack(alignment: .top) {
            readerContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            ReaderLiquidGlassToolbar(
                title: parsedDocument?.title ?? fileURL.deletingPathExtension().lastPathComponent,
                format: format,
                isMangaEpub: isMangaEpub,
                preferences: $preferences,
                pdfManualScale: $pdfManualScale,
                comicManualScale: $comicManualScale,
                showToc: $showToc,
                progressLabel: currentProgressLabel
            )
            .padding(.horizontal, 16)
            .padding(.top, 12)

            if let overlay = noteOverlay {
                NoteHoverPopoverView(
                    overlay: overlay,
                    onDismiss: { noteOverlay = nil },
                    onPin: {
                        pin(PinnedNote(targetId: overlay.targetId, label: "Note", html: overlay.html))
                        noteOverlay = nil
                    }
                )
                .padding(.top, 72)
                .padding(.horizontal, 20)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            HStack {
                if showToc, let toc = parsedDocument?.toc, !toc.isEmpty {
                    tocSidebar(toc)
                        .padding(.top, 68)
                        .padding(.leading, 16)
                        .padding(.bottom, 16)
                }

                Spacer()

                if !pinnedNotes.isEmpty {
                    PinnedNotesDrawerView(
                        notes: pinnedNotes,
                        onRemove: { targetId in
                            pinnedNotes.removeAll { $0.targetId == targetId }
                        },
                        onJumpToTarget: { targetId in
                            jumpTargetId = targetId
                        }
                    )
                    .padding(.top, 68)
                    .padding(.trailing, 16)
                    .padding(.bottom, 16)
                }
            }
        }
        .task(id: fileURL) {
            loadBook()
        }
    }

    @ViewBuilder
    private var readerContent: some View {
        if let loadError {
            ContentUnavailableView(
                "Unable to Open Book",
                systemImage: "exclamationmark.triangle",
                description: Text(loadError)
            )
        } else if format.category == .comic {
            ComicReaderView(
                fileURL: fileURL,
                format: format,
                preferences: preferences,
                manualScale: $comicManualScale,
                initialProgress: savedProgress,
                onProgress: { progress in
                    currentProgressLabel = progress.label ?? "\(Int(round(progress.percent * 100)))%"
                    onProgress(progress)
                }
            )
        } else if format == .pdf {
            PdfReaderView(
                fileURL: fileURL,
                fitMode: preferences.comicFit,
                manualScale: pdfManualScale,
                initialProgress: savedProgress,
                onProgress: { progress in
                    currentProgressLabel = progress.label ?? "\(Int(round(progress.percent * 100)))%"
                    onProgress(progress)
                }
            )
        } else if let doc = parsedDocument {
            ReaderWebView(
                document: doc,
                epubParser: epubParser,
                preferences: preferences,
                initialProgress: savedProgress,
                jumpTargetId: jumpTargetId,
                onProgress: { progress in
                    currentProgressLabel = "\(Int(round(progress.percent * 100)))%"
                    onProgress(progress)
                },
                onNoteHover: { overlay in
                    withAnimation(.easeOut(duration: 0.14)) {
                        noteOverlay = overlay
                    }
                },
                onNotePin: { note in
                    pin(note)
                }
            )
        } else {
            ProgressView("Opening \(fileURL.lastPathComponent)...")
                .controlSize(.large)
        }
    }

    private func tocSidebar(_ items: [TocItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Contents")
                .font(.headline)
            Divider()
            List(items) { item in
                Button(item.label) {
                    jumpTargetId = item.id
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
        }
        .padding(14)
        .frame(width: 260)
        .liquidGlassSurface(cornerRadius: 16)
    }

    private func pin(_ note: PinnedNote) {
        guard !pinnedNotes.contains(where: { $0.targetId == note.targetId }) else { return }
        pinnedNotes.append(note)
    }

    private func loadBook() {
        loadError = nil
        parsedDocument = nil
        epubParser = nil
        noteOverlay = nil
        pinnedNotes = []

        guard format != .pdf && format.category != .comic else { return }

        do {
            switch format {
            case .epub:
                let parser = try EpubArchiveParser(fileURL: fileURL)
                let doc = try parser.buildLazyDocument()
                self.epubParser = parser
                self.parsedDocument = doc
            case .txt:
                self.parsedDocument = try TxtDocumentParser.parse(fileURL: fileURL)
            case .mobi, .azw3:
                self.parsedDocument = try MobiDocumentParser.parse(fileURL: fileURL)
            case .pdf:
                break
            case .cbz, .zip, .cbr, .rar:
                self.loadError = "Unsupported text reader format: \(format.rawValue)"
            }
        } catch {
            self.loadError = error.localizedDescription
        }
    }
}
