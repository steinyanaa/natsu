import CoreGraphics
import Foundation
import NatsuCore
import Observation
import SwiftUI

/// Snapshot of SwiftUI `ScrollGeometry` captured via `onScrollGeometryChange`.
public struct ComicScrollGeometry: Equatable, Sendable {
    public let contentOffsetY: Double
    public let contentHeight: Double
    public let containerWidth: Double
    public let containerHeight: Double

    public var maxOffsetY: Double {
        max(0, contentHeight - containerHeight)
    }

    public init(
        contentOffsetY: Double = 0,
        contentHeight: Double = 0,
        containerWidth: Double = 900,
        containerHeight: Double = 900
    ) {
        self.contentOffsetY = contentOffsetY
        self.contentHeight = contentHeight
        self.containerWidth = containerWidth
        self.containerHeight = containerHeight
    }
}

/// `@MainActor` observable state coordinator for `ComicReaderView`.
/// Bridges pure SwiftUI scroll state (`ScrollPosition`, `onScrollGeometryChange`) with
/// the off-main-actor `ArchivePageEngine` and `ThumbnailCacheActor`.
@MainActor
@Observable
public final class ComicReaderViewModel {
    // MARK: - Published Reader State

    public private(set) var pageCount: Int = 0
    public private(set) var spreads: [ComicSpread] = []
    public private(set) var widePages: Set<Int> = []
    public private(set) var decodedPages: [Int: DecodedComicPage] = [:]
    public private(set) var knownAspectRatios: [Int: Double] = [:]

    public private(set) var currentSpreadIndex: Int = 0
    public private(set) var currentPageIndex: Int = 0
    public private(set) var visibleStartSpread: Int = 0
    public private(set) var visibleEndSpread: Int = 0

    public private(set) var preloadProfile: AdaptivePreloadProfile =
        AdaptivePreloadEngine.resolveAdaptivePreloadProfile(velocityPxPerSec: 0, intensity: .balanced)
    public private(set) var lastVelocityPtPerSec: Double = 0

    public var scrollPosition = ScrollPosition(idType: Int.self)
    public private(set) var lastRestoredSpreadID: Int?

    public private(set) var viewportSize: CGSize = CGSize(width: 900, height: 900)
    public private(set) var isLoading: Bool = false
    public private(set) var errorMessage: String?

    public var manualScale: Double = 1.0 {
        didSet {
            let clamped = ComicFitCalculator.clampManualScale(manualScale)
            if abs(clamped - manualScale) > 0.0001 {
                manualScale = clamped
            }
        }
    }

    // MARK: - Internal Configuration & Actors

    public private(set) var layout: ComicLayout = .single
    public private(set) var fit: ComicFitMode = .width
    public private(set) var coverSolo: Bool = true
    public private(set) var rtl: Bool = false
    public private(set) var preloadIntensity: ReaderPreloadIntensity = .balanced

    private var engine: ArchivePageEngine?
    private var thumbnailCache: ThumbnailCacheActor?
    private var spreadIndexByPage: [Int] = []
    private var velocitySample: ScrollVelocitySample?
    private var velocityResetTask: Task<Void, Never>?
    private var windowDrainTask: Task<Void, Never>?
    private var onProgressCallback: ((ReaderProgress) -> Void)?

    public init() {}

    // MARK: - Lifecycle

    public func open(
        fileURL: URL,
        format: BookFormat,
        preferences: ReaderPreferences,
        savedProgress: ReaderProgress? = nil,
        onProgress: ((ReaderProgress) -> Void)? = nil
    ) async {
        await dispose()

        self.onProgressCallback = onProgress
        applyPreferences(preferences, preserveAnchor: false)
        isLoading = true
        errorMessage = nil

        do {
            let openedEngine = try await Task.detached(priority: .userInitiated) {
                try ArchivePageEngine(fileURL: fileURL, format: format)
            }.value
            await attach(engine: openedEngine, savedProgress: savedProgress)
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    /// Attaches an already-opened `ArchivePageEngine` (used by tests and in-memory archives).
    public func attach(
        engine: ArchivePageEngine,
        savedProgress: ReaderProgress? = nil,
        onProgress: ((ReaderProgress) -> Void)? = nil
    ) async {
        if let onProgress {
            self.onProgressCallback = onProgress
        }
        self.engine = engine
        self.thumbnailCache = ThumbnailCacheActor(engine: engine)

        let count = await engine.pageCount
        self.pageCount = count
        self.widePages = []
        self.decodedPages = [:]
        self.knownAspectRatios = [:]
        rebuildSpreads(preservingPageIndex: nil)

        if let saved = savedProgress, let savedPage = saved.pageIndex, count > 0 {
            let clamped = max(0, min(count - 1, savedPage))
            seekToPage(clamped)
        } else if count > 0 {
            currentSpreadIndex = 0
            currentPageIndex = 0
            visibleStartSpread = 0
            visibleEndSpread = min(max(0, spreads.count - 1), preloadProfile.renderWindow)
            if let firstID = spreads.first?.id {
                scrollPosition.scrollTo(id: firstID, anchor: .top)
                lastRestoredSpreadID = firstID
            }
        }

        isLoading = false
        scheduleWindowSync()
    }

    public func dispose() async {
        velocityResetTask?.cancel()
        velocityResetTask = nil
        windowDrainTask?.cancel()
        windowDrainTask = nil

        if let thumbnailCache {
            await thumbnailCache.clear()
        }
        if let engine {
            await engine.dispose()
        }
        thumbnailCache = nil
        engine = nil
        decodedPages.removeAll()
        knownAspectRatios.removeAll()
        widePages.removeAll()
        spreads.removeAll()
        spreadIndexByPage.removeAll()
        pageCount = 0
        currentSpreadIndex = 0
        currentPageIndex = 0
        velocitySample = nil
    }

    // MARK: - Preferences & Manual Zoom

    public func applyPreferences(_ preferences: ReaderPreferences, preserveAnchor: Bool = true) {
        let anchorPage = preserveAnchor ? currentPageIndex : nil
        let layoutChanged = layout != preferences.comicLayout || coverSolo != preferences.comicCoverSolo
        let intensityChanged = preloadIntensity != preferences.preloadIntensity

        layout = preferences.comicLayout
        fit = preferences.comicFit
        coverSolo = preferences.comicCoverSolo
        rtl = preferences.readingDirection == .rtl
        preloadIntensity = preferences.preloadIntensity

        if intensityChanged {
            preloadProfile = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(
                velocityPxPerSec: lastVelocityPtPerSec,
                intensity: preloadIntensity
            )
        }

        if layoutChanged, pageCount > 0 {
            rebuildSpreads(preservingPageIndex: anchorPage)
            scheduleWindowSync()
        } else if let anchorPage, pageCount > 0 {
            restoreAnchor(forPage: anchorPage)
        }
    }

    public func zoomIn() {
        manualScale = ComicFitCalculator.clampManualScale(manualScale + ComicFitCalculator.manualScaleStep)
    }

    public func zoomOut() {
        manualScale = ComicFitCalculator.clampManualScale(manualScale - ComicFitCalculator.manualScaleStep)
    }

    public func setManualScale(_ scale: Double) {
        manualScale = ComicFitCalculator.clampManualScale(scale)
    }

    // MARK: - Scroll Geometry, Velocity & Resize Anchor Preservation

    /// Processes a `ScrollGeometry` update from SwiftUI `.onScrollGeometryChange`.
    public func handleScrollGeometryChange(
        oldGeometry: ComicScrollGeometry,
        newGeometry: ComicScrollGeometry,
        timestampMs: Double = Date().timeIntervalSinceReferenceDate * 1000.0
    ) {
        let widthChanged = abs(newGeometry.containerWidth - oldGeometry.containerWidth) > 1.0
        let heightChanged = abs(newGeometry.containerHeight - oldGeometry.containerHeight) > 1.0

        if newGeometry.containerWidth > 0, newGeometry.containerHeight > 0 {
            viewportSize = CGSize(width: newGeometry.containerWidth, height: newGeometry.containerHeight)
        }

        // Preserve active spread when resizing window or toggling the Liquid Glass sidebar/inspector.
        // Return early so stale scroll offsets during live resize never clobber the active anchor.
        if (widthChanged || heightChanged), pageCount > 0 {
            restoreAnchor(forPage: currentPageIndex)
            return
        }

        // Sample scroll velocity against the 1800 pt/s threshold.
        let sample = ScrollVelocitySample(position: newGeometry.contentOffsetY, atMs: timestampMs)
        let result = AdaptivePreloadEngine.nextScrollVelocitySample(previous: velocitySample, current: sample)
        velocitySample = result.sample
        lastVelocityPtPerSec = result.velocityPxPerSec

        let nextProfile = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(
            velocityPxPerSec: result.velocityPxPerSec,
            intensity: preloadIntensity
        )
        if !AdaptivePreloadEngine.profilesEqual(preloadProfile, nextProfile) {
            preloadProfile = nextProfile
        }
        scheduleVelocityReset()

        // Update active spread & visible range from geometry when spreads exist.
        guard !spreads.isEmpty else { return }

        let anchorSpreadIndex: Int
        if let activeID = scrollPosition.viewID(type: Int.self),
           let idx = spreads.firstIndex(where: { $0.id == activeID }) {
            anchorSpreadIndex = idx
        } else if newGeometry.maxOffsetY > 0 {
            let ratio = max(0, min(1, newGeometry.contentOffsetY / newGeometry.maxOffsetY))
            anchorSpreadIndex = max(0, min(spreads.count - 1, Int((ratio * Double(spreads.count - 1)).rounded())))
        } else {
            anchorSpreadIndex = 0
        }

        updateActiveSpread(anchorSpreadIndex, geometry: newGeometry)
    }

    /// Directly handles container resize or sidebar toggle events.
    public func handleContainerResize(to newSize: CGSize) {
        guard newSize.width > 0, newSize.height > 0 else { return }
        let changed = abs(newSize.width - viewportSize.width) > 1.0 || abs(newSize.height - viewportSize.height) > 1.0
        viewportSize = newSize
        if changed, pageCount > 0 {
            restoreAnchor(forPage: currentPageIndex)
        }
    }

    /// Called when a spread enters the SwiftUI `LazyVStack` viewport (`onAppear`).
    public func spreadDidAppear(_ spread: ComicSpread) {
        guard !spreads.isEmpty else { return }
        let idx = max(0, min(spreads.count - 1, spread.spreadIndex))
        let radius = preloadProfile.renderWindow
        visibleStartSpread = max(0, idx - radius)
        visibleEndSpread = min(spreads.count - 1, idx + radius)
        scheduleWindowSync()
    }

    // MARK: - Navigation & Scrubber Seek

    public func seekToPage(_ pageIndex: Int) {
        guard pageCount > 0, !spreads.isEmpty else { return }
        let clampedPage = max(0, min(pageCount - 1, pageIndex))
        let spreadIndex = spreadIndex(forPage: clampedPage)
        currentPageIndex = clampedPage
        currentSpreadIndex = spreadIndex

        let targetID = spreads[spreadIndex].id
        scrollPosition.scrollTo(id: targetID, anchor: .top)
        lastRestoredSpreadID = targetID

        let radius = preloadProfile.renderWindow
        visibleStartSpread = max(0, spreadIndex - radius)
        visibleEndSpread = min(spreads.count - 1, spreadIndex + radius)

        emitProgress(scrollOffset: Double(spreadIndex), maxScrollOffset: Double(max(1, spreads.count - 1)))
        scheduleWindowSync()
    }

    public func stepNextSpread() {
        guard !spreads.isEmpty else { return }
        let nextIndex = min(spreads.count - 1, currentSpreadIndex + 1)
        seekToPage(spreads[nextIndex].firstPageIndex)
    }

    public func stepPreviousSpread() {
        guard !spreads.isEmpty else { return }
        let prevIndex = max(0, currentSpreadIndex - 1)
        seekToPage(spreads[prevIndex].firstPageIndex)
    }

    /// Fetches a 160x220 downscaled thumbnail from the independent `ThumbnailCacheActor`.
    public func requestThumbnail(forPage index: Int) async -> CGImage? {
        guard let thumbnailCache else { return nil }
        return await thumbnailCache.thumbnail(at: index)
    }

    // MARK: - Spread Realignment & Wide-Page Isolation

    /// Registers a landscape page (`naturalWidth > naturalHeight * 1.2`) and realigns double spreads
    /// while preserving `currentPageIndex` via `ScrollPosition`.
    public func registerWidePageIfNeeded(_ page: DecodedComicPage) {
        knownAspectRatios[page.index] = page.aspectRatio
        guard page.isWidePage, !widePages.contains(page.index) else { return }
        let anchorPage = currentPageIndex
        widePages.insert(page.index)
        if layout == .double {
            rebuildSpreads(preservingPageIndex: anchorPage)
        }
    }

    public func spreadIndex(forPage pageIndex: Int) -> Int {
        guard pageIndex >= 0, pageIndex < spreadIndexByPage.count else { return 0 }
        return spreadIndexByPage[pageIndex]
    }

    public func spreadID(forPage pageIndex: Int) -> Int? {
        let sIdx = spreadIndex(forPage: pageIndex)
        guard sIdx >= 0, sIdx < spreads.count else { return nil }
        return spreads[sIdx].id
    }

    public func estimatedHeight(for spread: ComicSpread) -> CGFloat {
        let aspect: Double?
        if spread.isDouble {
            let ratios = spread.pages.compactMap { knownAspectRatios[$0] }
            aspect = ratios.isEmpty ? nil : ratios.reduce(0, +)
        } else {
            aspect = knownAspectRatios[spread.firstPageIndex]
        }
        return CGFloat(
            ComicFitCalculator.estimatedPlaceholderHeight(
                fit: fit,
                layout: layout,
                manualScale: manualScale,
                viewportHeight: Double(viewportSize.height),
                knownAspectRatio: aspect,
                viewportWidth: Double(viewportSize.width)
            )
        )
    }

    // MARK: - Private Helpers

    private func rebuildSpreads(preservingPageIndex anchorPage: Int?) {
        let built = ComicLayoutEngine.buildSpreads(
            pageCount: pageCount,
            layout: layout,
            coverSolo: coverSolo,
            widePages: widePages
        )
        self.spreads = built
        self.spreadIndexByPage = ComicLayoutEngine.spreadIndexByPage(
            spreads: built.map(\.pages),
            pageCount: pageCount
        )

        if let anchorPage, !built.isEmpty {
            restoreAnchor(forPage: anchorPage)
        }
    }

    private func restoreAnchor(forPage pageIndex: Int) {
        guard !spreads.isEmpty else { return }
        let clampedPage = max(0, min(pageCount - 1, pageIndex))
        let sIdx = spreadIndex(forPage: clampedPage)
        currentPageIndex = clampedPage
        currentSpreadIndex = sIdx
        let targetID = spreads[sIdx].id
        scrollPosition.scrollTo(id: targetID, anchor: .top)
        lastRestoredSpreadID = targetID
    }

    private func updateActiveSpread(_ spreadIndex: Int, geometry: ComicScrollGeometry) {
        let clamped = max(0, min(spreads.count - 1, spreadIndex))
        let spreadChanged = clamped != currentSpreadIndex
        currentSpreadIndex = clamped
        currentPageIndex = spreads[clamped].firstPageIndex

        let radius = preloadProfile.renderWindow
        visibleStartSpread = max(0, clamped - radius)
        visibleEndSpread = min(spreads.count - 1, clamped + radius)

        emitProgress(scrollOffset: geometry.contentOffsetY, maxScrollOffset: geometry.maxOffsetY)

        if spreadChanged {
            scheduleWindowSync()
        }
    }

    private func emitProgress(scrollOffset: Double, maxScrollOffset: Double) {
        guard pageCount > 0 else { return }
        let progress = PdfFitCalculator.progress(
            pageIndex: currentPageIndex,
            pageCount: pageCount,
            pageOffset: 0,
            scrollOffset: max(0, scrollOffset),
            maxScrollOffset: max(0, maxScrollOffset)
        )
        onProgressCallback?(progress)
    }

    private func scheduleVelocityReset() {
        velocityResetTask?.cancel()
        let intensity = preloadIntensity
        velocityResetTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled, let self else { return }
            self.lastVelocityPtPerSec = 0
            let settled = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(
                velocityPxPerSec: 0,
                intensity: intensity
            )
            if !AdaptivePreloadEngine.profilesEqual(self.preloadProfile, settled) {
                self.preloadProfile = settled
                self.scheduleWindowSync()
            }
        }
    }

    /// Synchronizes the `ArchivePageEngine` decode cache with the current visible + preload window,
    /// releasing pages outside `retainPages` and draining `maxExtractPerTick` batches.
    public func scheduleWindowSync() {
        guard let engine, !spreads.isEmpty else { return }

        windowDrainTask?.cancel()
        let spreadGroups = spreads.map(\.pages)
        let currentSpread = currentSpreadIndex
        let vStart = visibleStartSpread
        let vEnd = visibleEndSpread
        let profile = preloadProfile

        windowDrainTask = Task { [weak self] in
            guard let self else { return }
            await engine.clearWindowFailures()

            while !Task.isCancelled {
                let (plan, batch) = await engine.planWindow(
                    spreads: spreadGroups,
                    currentSpread: currentSpread,
                    prioritizedSpread: currentSpread,
                    visibleStart: vStart,
                    visibleEnd: vEnd,
                    profile: profile
                )

                for released in plan.release {
                    self.decodedPages.removeValue(forKey: released)
                }

                if batch.batch.isEmpty {
                    break
                }

                await withTaskGroup(of: DecodedComicPage?.self) { group in
                    for pageIndex in batch.batch {
                        group.addTask {
                            try? await engine.extractPage(at: pageIndex)
                        }
                    }
                    for await decoded in group {
                        guard !Task.isCancelled, let decoded else { continue }
                        self.decodedPages[decoded.index] = decoded
                        self.registerWidePageIfNeeded(decoded)
                    }
                }

                if !batch.hasMore {
                    break
                }
            }
        }
    }
}
