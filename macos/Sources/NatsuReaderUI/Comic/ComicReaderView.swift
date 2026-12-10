import NatsuCore
import SwiftUI

/// Native SwiftUI comic/manga archive reader hosting `ComicScrollViewRepresentable`,
/// `ArchivePageEngine`, `ThumbnailCacheActor`, `ComicPageHudView`, and `ComicScrubberView`.
public struct ComicReaderView: View {
    public let fileURL: URL
    public let format: BookFormat
    public let preferences: ReaderPreferences
    public let manualScale: Double
    public let initialProgress: ReaderProgress?
    public let onProgress: (ReaderProgress) -> Void

    @State private var engine: ArchivePageEngine?
    @State private var thumbnailCache: ThumbnailCacheActor?
    @State private var pageCount: Int = 0
    @State private var currentPage: Int = 0
    @State private var jumpToken: Int = 0
    @State private var jumpTargetPage: Int?
    @State private var loadError: String?

    public init(
        fileURL: URL,
        format: BookFormat,
        preferences: ReaderPreferences,
        manualScale: Double = 1.0,
        initialProgress: ReaderProgress? = nil,
        onProgress: @escaping (ReaderProgress) -> Void
    ) {
        self.fileURL = fileURL
        self.format = format
        self.preferences = preferences
        self.manualScale = manualScale
        self.initialProgress = initialProgress
        self.onProgress = onProgress
    }

    public var body: some View {
        ZStack {
            if let loadError {
                ContentUnavailableView(
                    "Unable to Open Archive",
                    systemImage: "exclamationmark.triangle",
                    description: Text(loadError)
                )
            } else if let engine, let thumbnailCache, pageCount > 0 {
                ComicScrollViewRepresentable(
                    engine: engine,
                    pageCount: pageCount,
                    preferences: preferences,
                    manualScale: manualScale,
                    initialProgress: initialProgress,
                    jumpToPageToken: jumpToken,
                    jumpTargetPage: jumpTargetPage,
                    onProgress: onProgress,
                    onCurrentPageChange: { page in
                        currentPage = page
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack {
                    Spacer()

                    HStack {
                        Spacer()
                        ComicPageHudView(currentPage: currentPage, pageCount: pageCount)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)

                    ComicScrubberView(
                        pageCount: pageCount,
                        currentPage: currentPage,
                        rtl: preferences.readingDirection == .rtl,
                        thumbnailCache: thumbnailCache,
                        onSeek: { page in
                            jumpTargetPage = page
                            jumpToken &+= 1
                        }
                    )
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                }
            } else {
                ProgressView("Indexing \(fileURL.lastPathComponent)...")
                    .controlSize(.large)
            }
        }
        .task(id: fileURL) {
            await openArchive()
        }
        .onDisappear {
            let currentEngine = engine
            let currentThumbs = thumbnailCache
            engine = nil
            thumbnailCache = nil
            Task {
                await currentThumbs?.dispose()
                await currentEngine?.dispose()
            }
        }
    }

    private func openArchive() async {
        // Dispose any previous archive cleanly before opening a new one.
        if let prevThumbs = thumbnailCache {
            await prevThumbs.dispose()
        }
        if let prevEngine = engine {
            await prevEngine.dispose()
        }

        loadError = nil
        engine = nil
        thumbnailCache = nil
        pageCount = 0
        currentPage = 0

        do {
            let newEngine = try ArchivePageEngine(fileURL: fileURL, format: format)
            await newEngine.installMemoryPressureMonitor()
            let count = await newEngine.pageCount
            guard count > 0 else {
                await newEngine.dispose()
                loadError = "No supported image pages found in \(fileURL.lastPathComponent)."
                return
            }
            let newThumbCache = ThumbnailCacheActor(engine: newEngine)
            self.engine = newEngine
            self.thumbnailCache = newThumbCache
            self.pageCount = count
            self.currentPage = min(count - 1, max(0, initialProgress?.pageIndex ?? 0))
        } catch {
            self.loadError = error.localizedDescription
        }
    }
}
