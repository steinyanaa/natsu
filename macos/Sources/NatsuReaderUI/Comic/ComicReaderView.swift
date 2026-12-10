import NatsuCore
import SwiftUI

/// Native macOS Metal GPU-tiled comic/manga reader supporting CBZ, ZIP, CBR, and RAR
/// archives with Liquid Glass scrubber previews, continuous zoom (45%–180%),
/// night-mode shaders, and exact resize anchor preservation.
public struct ComicReaderView: View {
    public let fileURL: URL
    public let format: BookFormat
    @Binding public var preferences: ReaderPreferences
    @Binding public var manualScale: Double
    public let initialProgress: ReaderProgress?
    public let onProgress: (ReaderProgress) -> Void

    @State private var engine: ArchivePageEngine?
    @State private var pageCount: Int = 0
    @State private var currentPage: Int = 0
    @State private var jumpToPageIndex: Int?
    @State private var jumpToken: Int = 0
    @State private var loadError: String?
    @State private var thumbnailCache = ThumbnailCacheActor()

    public init(
        fileURL: URL,
        format: BookFormat,
        preferences: Binding<ReaderPreferences>,
        manualScale: Binding<Double>,
        initialProgress: ReaderProgress? = nil,
        onProgress: @escaping (ReaderProgress) -> Void
    ) {
        self.fileURL = fileURL
        self.format = format
        self._preferences = preferences
        self._manualScale = manualScale
        self.initialProgress = initialProgress
        self.onProgress = onProgress
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            if let loadError {
                ContentUnavailableView(
                    "Unable to Open Comic",
                    systemImage: "exclamationmark.triangle",
                    description: Text(loadError)
                )
            } else if let engine, pageCount > 0 {
                ComicMetalCanvasView(
                    engine: engine,
                    pageCount: pageCount,
                    preferences: preferences,
                    manualScale: manualScale,
                    initialProgress: initialProgress,
                    jumpToPageIndex: jumpToPageIndex,
                    jumpToken: jumpToken,
                    onProgress: { progress in
                        if let idx = progress.pageIndex {
                            currentPage = idx
                        }
                        onProgress(progress)
                    },
                    onManualScaleChanged: { nextScale in
                        manualScale = nextScale
                        if preferences.comicFit != .manual {
                            preferences.comicFit = .manual
                        }
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                ComicScrubberView(
                    pageCount: pageCount,
                    currentPage: currentPage,
                    rtl: preferences.readingDirection == .rtl,
                    engine: engine,
                    thumbnailCache: thumbnailCache,
                    onSeek: { pageIndex in
                        jumpToPageIndex = pageIndex
                        jumpToken += 1
                    }
                )
                .padding(.horizontal, 28)
                .padding(.bottom, 18)
            } else {
                ProgressView("Opening \(fileURL.lastPathComponent)...")
                    .controlSize(.large)
            }
        }
        .task(id: fileURL) {
            await openArchive()
        }
        .onDisappear {
            let engineToClose = engine
            let cacheToClear = thumbnailCache
            engine = nil
            Task {
                await cacheToClear.clear()
                await engineToClose?.dispose()
            }
        }
    }

    private func openArchive() async {
        loadError = nil
        pageCount = 0
        currentPage = initialProgress?.pageIndex ?? 0
        await thumbnailCache.clear()
        if let existing = engine {
            await existing.dispose()
            engine = nil
        }

        do {
            let opened = try ArchivePageEngine(fileURL: fileURL, format: format)
            let count = await opened.pageCount
            if count == 0 {
                await opened.dispose()
                loadError = "No supported image pages found in archive."
                return
            }
            self.engine = opened
            self.pageCount = count
        } catch {
            self.loadError = error.localizedDescription
        }
    }
}
