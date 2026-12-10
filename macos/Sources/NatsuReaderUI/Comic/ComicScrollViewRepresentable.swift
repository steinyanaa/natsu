import AppKit
import NatsuCore
import QuartzCore
import SwiftUI

/// Custom transparent `NSScrollView` subclass that notifies its coordinator on AppKit
/// live-resize boundaries (`viewWillStartLiveResize` / `viewDidEndLiveResize`) so the
/// active reading anchor is preserved with zero visible drift.
final class ComicNSScrollView: NSScrollView {
    var onWillStartLiveResize: (() -> Void)?
    var onDidEndLiveResize: (() -> Void)?

    override func viewWillStartLiveResize() {
        super.viewWillStartLiveResize()
        onWillStartLiveResize?()
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        onDidEndLiveResize?()
    }
}

/// Flipped, transparent AppKit document view hosting reused `ComicSpreadSlotView`s.
final class ComicDocumentView: NSView {
    override var isFlipped: Bool { true }
}

/// Hybrid AppKit `NSScrollView` viewport wrapped in `NSViewRepresentable` driven by
/// `ComicVirtualLayout`, `ComicSpreadLayout`, `AdaptivePreloadEngine`,
/// `ComicLoadWindowPlanner`, and `ArchivePageEngine`.
public struct ComicScrollViewRepresentable: NSViewRepresentable {
    public let engine: ArchivePageEngine
    public let pageCount: Int
    public let preferences: ReaderPreferences
    public let manualScale: Double
    public let initialProgress: ReaderProgress?
    public let jumpToPageToken: Int
    public let jumpTargetPage: Int?
    public let onProgress: (ReaderProgress) -> Void
    public let onCurrentPageChange: (Int) -> Void

    public init(
        engine: ArchivePageEngine,
        pageCount: Int,
        preferences: ReaderPreferences,
        manualScale: Double = 1.0,
        initialProgress: ReaderProgress? = nil,
        jumpToPageToken: Int = 0,
        jumpTargetPage: Int? = nil,
        onProgress: @escaping (ReaderProgress) -> Void,
        onCurrentPageChange: @escaping (Int) -> Void
    ) {
        self.engine = engine
        self.pageCount = pageCount
        self.preferences = preferences
        self.manualScale = manualScale
        self.initialProgress = initialProgress
        self.jumpToPageToken = jumpToPageToken
        self.jumpTargetPage = jumpTargetPage
        self.onProgress = onProgress
        self.onCurrentPageChange = onCurrentPageChange
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeNSView(context: Context) -> NSScrollView {
        let scrollView = ComicNSScrollView(frame: .zero)
        // Transparent scroll host so SwiftUI Liquid Glass overlays composite cleanly.
        scrollView.drawsBackground = false
        scrollView.contentView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.postsFrameChangedNotifications = true

        let docView = ComicDocumentView(frame: .zero)
        docView.wantsLayer = true
        docView.layer?.backgroundColor = NSColor.clear.cgColor
        scrollView.documentView = docView

        context.coordinator.attach(scrollView: scrollView, documentView: docView)
        return scrollView
    }

    public func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.update(with: self)
    }

    public static func dismantleNSView(_ nsView: NSScrollView, coordinator: Coordinator) {
        coordinator.detach()
    }

    // MARK: - Coordinator

    @MainActor
    public final class Coordinator: NSObject {
        private var parent: ComicScrollViewRepresentable
        private weak var scrollView: ComicNSScrollView?
        private weak var documentView: ComicDocumentView?

        private var spreadLayout: ComicSpreadLayout
        private var virtualLayout: ComicVirtualLayout
        private var offsets: [Double] = [0]
        private var preloadProfile: AdaptivePreloadProfile
        private var velocitySample: ScrollVelocitySample?

        private var decodedPages: [Int: DecodedComicPage] = [:]
        private var requestedPages: Set<Int> = []
        private var inFlightPages: Set<Int> = []
        private var failedInWindow: Set<Int> = []
        private var hasMoreExtract: Bool = false

        private var activeSlots: [Int: ComicSpreadSlotView] = [:]
        private var reusePool: [ComicSpreadSlotView] = []
        private var observers: [NSObjectProtocol] = []

        private var stableAnchor: ComicScrollAnchor?
        private var resizeAnchor: ComicScrollAnchor?
        private var isLiveResizing: Bool = false
        private var isProgrammaticScroll: Bool = false
        private var resizeSettleWorkItem: DispatchWorkItem?
        private var progressThrottleWorkItem: DispatchWorkItem?
        private var lastProgressEmitTime: CFTimeInterval = 0
        private var lastAppliedJumpToken: Int = 0
        private var hasAppliedInitialProgress: Bool = false
        private var lastReportedPage: Int = -1
        private var activeDecodeTasks: [Int: Task<Void, Never>] = [:]

        init(parent: ComicScrollViewRepresentable) {
            self.parent = parent
            self.spreadLayout = ComicSpreadLayout(
                pageCount: parent.pageCount,
                layout: parent.preferences.comicLayout,
                coverSolo: parent.preferences.comicCoverSolo
            )
            self.virtualLayout = ComicVirtualLayout(
                spreadCount: spreadLayout.spreads.count,
                layout: parent.preferences.comicLayout,
                fit: parent.preferences.comicFit,
                viewportHeight: 900,
                manualScale: parent.manualScale
            )
            self.preloadProfile = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(
                velocityPtPerSec: 0,
                intensity: parent.preferences.preloadIntensity
            )
            super.init()
            self.offsets = virtualLayout.offsets()
        }

        func attach(scrollView: ComicNSScrollView, documentView: ComicDocumentView) {
            self.scrollView = scrollView
            self.documentView = documentView

            scrollView.onWillStartLiveResize = { [weak self] in
                Task { @MainActor in
                    self?.handleWillStartLiveResize()
                }
            }
            scrollView.onDidEndLiveResize = { [weak self] in
                Task { @MainActor in
                    self?.handleDidEndLiveResize()
                }
            }

            let center = NotificationCenter.default
            observers.append(
                center.addObserver(
                    forName: NSView.boundsDidChangeNotification,
                    object: scrollView.contentView,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in
                        self?.handleBoundsDidChange()
                    }
                }
            )
            observers.append(
                center.addObserver(
                    forName: NSView.frameDidChangeNotification,
                    object: scrollView,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in
                        self?.handleFrameDidChange()
                    }
                }
            )
            observers.append(
                center.addObserver(
                    forName: NSScrollView.didEndLiveScrollNotification,
                    object: scrollView,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in
                        self?.handleDidEndLiveScroll()
                    }
                }
            )

            rebuildLayoutAndRender(preservingAnchor: false)

            if !hasAppliedInitialProgress, let initial = parent.initialProgress {
                hasAppliedInitialProgress = true
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    let anchor = ComicScrollAnchor(
                        pageIndex: initial.pageIndex ?? 0,
                        pageOffset: initial.pageOffset ?? 0,
                        percent: initial.percent
                    )
                    self.restoreAnchor(anchor)
                    self.syncViewportAndPipeline()
                }
            } else {
                syncViewportAndPipeline()
            }
        }

        func detach() {
            resizeSettleWorkItem?.cancel()
            resizeSettleWorkItem = nil
            progressThrottleWorkItem?.cancel()
            progressThrottleWorkItem = nil

            for task in activeDecodeTasks.values {
                task.cancel()
            }
            activeDecodeTasks.removeAll()

            let center = NotificationCenter.default
            for observer in observers {
                center.removeObserver(observer)
            }
            observers.removeAll()

            for slotView in activeSlots.values {
                slotView.prepareForReuse()
                slotView.removeFromSuperview()
            }
            activeSlots.removeAll()
            reusePool.removeAll()
            decodedPages.removeAll()
            requestedPages.removeAll()
            inFlightPages.removeAll()
            failedInWindow.removeAll()
        }

        func update(with nextParent: ComicScrollViewRepresentable) {
            let prev = self.parent
            self.parent = nextParent

            let layoutModelChanged =
                prev.pageCount != nextParent.pageCount ||
                prev.preferences.comicLayout != nextParent.preferences.comicLayout ||
                prev.preferences.comicFit != nextParent.preferences.comicFit ||
                prev.preferences.comicCoverSolo != nextParent.preferences.comicCoverSolo ||
                abs(prev.manualScale - nextParent.manualScale) > 0.001

            let visualOnlyChanged =
                prev.preferences.readingDirection != nextParent.preferences.readingDirection ||
                prev.preferences.comicNightFilter != nextParent.preferences.comicNightFilter ||
                prev.preferences.preloadIntensity != nextParent.preferences.preloadIntensity

            if layoutModelChanged {
                let anchor = stableAnchor ?? readCurrentAnchor()
                spreadLayout = ComicSpreadLayout(
                    pageCount: nextParent.pageCount,
                    layout: nextParent.preferences.comicLayout,
                    coverSolo: nextParent.preferences.comicCoverSolo,
                    widePages: spreadLayout.widePages
                )
                virtualLayout = ComicVirtualLayout(
                    spreadCount: spreadLayout.spreads.count,
                    layout: nextParent.preferences.comicLayout,
                    fit: nextParent.preferences.comicFit,
                    viewportHeight: currentViewportSize().height,
                    manualScale: nextParent.manualScale
                )
                offsets = virtualLayout.offsets()
                updateHorizontalScrollerPolicy()
                rebuildLayoutAndRender(preservingAnchor: false)
                if let anchor {
                    restoreAnchor(anchor)
                }
                syncViewportAndPipeline()
            } else if visualOnlyChanged {
                preloadProfile = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(
                    velocityPtPerSec: 0,
                    intensity: nextParent.preferences.preloadIntensity
                )
                syncViewportAndPipeline()
            }

            if nextParent.jumpToPageToken != lastAppliedJumpToken,
               let targetPage = nextParent.jumpTargetPage {
                lastAppliedJumpToken = nextParent.jumpToPageToken
                jumpToPage(targetPage)
            }
        }

        // MARK: - Live Resize Anchor Preservation

        private func handleWillStartLiveResize() {
            isLiveResizing = true
            if resizeAnchor == nil {
                resizeAnchor = stableAnchor ?? readCurrentAnchor()
            }
        }

        private func handleFrameDidChange() {
            if resizeAnchor == nil {
                resizeAnchor = stableAnchor ?? readCurrentAnchor()
            }

            // Recompute layout geometry for the new viewport size and immediately
            // lock the scroll position to `resizeAnchor` (zero visible drift).
            virtualLayout = ComicVirtualLayout(
                spreadCount: spreadLayout.spreads.count,
                layout: parent.preferences.comicLayout,
                fit: parent.preferences.comicFit,
                viewportHeight: currentViewportSize().height,
                manualScale: parent.manualScale
            )
            offsets = virtualLayout.offsets()
            updateDocumentFrame()
            if let anchor = resizeAnchor {
                restoreAnchor(anchor)
            }
            syncViewportAndPipeline(skipVelocitySample: true)

            if !isLiveResizing {
                scheduleResizeSettle()
            }
        }

        private func handleDidEndLiveResize() {
            isLiveResizing = false
            scheduleResizeSettle()
        }

        private func scheduleResizeSettle() {
            resizeSettleWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                if let anchor = self.resizeAnchor {
                    self.restoreAnchor(anchor)
                }
                self.resizeAnchor = nil
                self.syncViewportAndPipeline(skipVelocitySample: true)
                self.emitProgressNow()
            }
            resizeSettleWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04, execute: item)
        }

        // MARK: - Scrolling & Page Snapping

        private func handleBoundsDidChange() {
            if isProgrammaticScroll { return }
            if isLiveResizing, let anchor = resizeAnchor {
                restoreAnchor(anchor)
                return
            }
            syncViewportAndPipeline()
            scheduleThrottledProgressEmit()
        }

        private func handleDidEndLiveScroll() {
            guard ComicVirtualLayout.shouldSnapToPage(
                mangaSnapToPage: parent.preferences.mangaSnapToPage,
                layout: parent.preferences.comicLayout,
                fit: parent.preferences.comicFit
            ) else {
                return
            }

            guard let scrollView else { return }
            let viewportTop = Double(scrollView.contentView.bounds.origin.y)
            let viewportHeight = Double(scrollView.contentView.bounds.height)
            let targetSpread = ComicVirtualLayout.anchorSpread(
                offsets: offsets,
                scrollTop: viewportTop + viewportHeight * 0.35 - virtualLayout.topPad
            )
            guard targetSpread >= 0, targetSpread < offsets.count - 1 else { return }
            let snapY = max(0, virtualLayout.topPad + offsets[targetSpread])
            if abs(snapY - viewportTop) > 1.0 {
                scrollToY(snapY, animated: !parent.preferences.reduceMotion)
            }
        }

        // MARK: - Virtualization & Lazy Decode Pipeline

        private func rebuildLayoutAndRender(preservingAnchor: Bool) {
            let anchor = preservingAnchor ? (stableAnchor ?? readCurrentAnchor()) : nil
            updateHorizontalScrollerPolicy()
            updateDocumentFrame()
            if let anchor {
                restoreAnchor(anchor)
            }
        }

        private func updateHorizontalScrollerPolicy() {
            guard let scrollView else { return }
            let needsHorizontal =
                parent.preferences.comicFit == .original ||
                (parent.preferences.comicFit == .manual && parent.manualScale > 1.01)
            scrollView.hasHorizontalScroller = needsHorizontal
        }

        private func updateDocumentFrame() {
            guard let documentView else { return }
            let viewportSize = currentViewportSize()
            let totalH = max(viewportSize.height, virtualLayout.totalDocumentHeight(offsets: offsets, bottomPad: 96))
            let newFrame = NSRect(x: 0, y: 0, width: viewportSize.width, height: totalH)
            if abs(documentView.frame.width - newFrame.width) > 0.5 ||
               abs(documentView.frame.height - newFrame.height) > 0.5 {
                documentView.frame = newFrame
            }
        }

        private func syncViewportAndPipeline(skipVelocitySample: Bool = false) {
            guard let scrollView, let documentView else { return }
            let viewportTop = max(0, Double(scrollView.contentView.bounds.origin.y))
            let viewportSize = currentViewportSize()
            let viewportHeight = viewportSize.height

            if !skipVelocitySample {
                let nowMs = CACurrentMediaTime() * 1000.0
                let sample = ScrollVelocitySample(position: viewportTop, atMs: nowMs)
                let (nextSample, velocity) = AdaptivePreloadEngine.nextScrollVelocitySample(
                    previous: velocitySample,
                    current: sample
                )
                velocitySample = nextSample
                let nextProfile = AdaptivePreloadEngine.resolveAdaptivePreloadProfile(
                    velocityPtPerSec: velocity,
                    intensity: parent.preferences.preloadIntensity
                )
                if !AdaptivePreloadEngine.adaptivePreloadProfilesEqual(preloadProfile, nextProfile) {
                    preloadProfile = nextProfile
                }
            }

            let range = ComicVirtualLayout.findSpreadRange(
                offsets: offsets,
                top: viewportTop - virtualLayout.topPad,
                bottom: viewportTop + viewportHeight - virtualLayout.topPad,
                overscan: preloadProfile.renderWindow
            )
            let currentSpread = ComicVirtualLayout.anchorSpread(
                offsets: offsets,
                scrollTop: viewportTop + viewportHeight * 0.35 - virtualLayout.topPad
            )

            // Recycle spread views outside [range.start, range.end]
            for (spreadIdx, slotView) in activeSlots where spreadIdx < range.start || spreadIdx > range.end {
                slotView.prepareForReuse()
                slotView.removeFromSuperview()
                reusePool.append(slotView)
                activeSlots.removeValue(forKey: spreadIdx)
            }

            // Mount/update visible spreads and capture measured height deltas > 1pt
            var anyHeightChanged = false
            var visiblePages: Set<Int> = []

            if range.start <= range.end {
                for spreadIdx in range.start...range.end {
                    guard spreadIdx >= 0, spreadIdx < spreadLayout.spreads.count else { continue }
                    let pages = spreadLayout.spreads[spreadIdx]
                    for p in pages { visiblePages.insert(p) }

                    let slotView: ComicSpreadSlotView
                    if let existing = activeSlots[spreadIdx] {
                        slotView = existing
                    } else if let recycled = reusePool.popLast() {
                        slotView = recycled
                        activeSlots[spreadIdx] = slotView
                        documentView.addSubview(slotView)
                    } else {
                        slotView = ComicSpreadSlotView(frame: .zero)
                        activeSlots[spreadIdx] = slotView
                        documentView.addSubview(slotView)
                    }

                    let measuredH = slotView.configure(
                        spreadIndex: spreadIdx,
                        pages: pages,
                        direction: parent.preferences.readingDirection,
                        fit: parent.preferences.comicFit,
                        layout: parent.preferences.comicLayout,
                        manualScale: parent.manualScale,
                        containerSize: viewportSize,
                        nightFilter: parent.preferences.comicNightFilter,
                        decodedPages: decodedPages,
                        estimatedHeight: virtualLayout.estimatedHeight
                    )

                    if virtualLayout.recordMeasuredHeight(measuredH, forSpread: spreadIdx) {
                        anyHeightChanged = true
                    }

                    let yPos = virtualLayout.topPad + offsets[spreadIdx]
                    slotView.frame = NSRect(
                        x: 0,
                        y: yPos,
                        width: viewportSize.width,
                        height: measuredH
                    )
                }
            }

            if anyHeightChanged {
                let anchorBefore = isLiveResizing ? resizeAnchor : (stableAnchor ?? readCurrentAnchor())
                offsets = virtualLayout.offsets()
                updateDocumentFrame()
                for (spreadIdx, slotView) in activeSlots where spreadIdx < offsets.count - 1 {
                    var frame = slotView.frame
                    frame.origin.y = virtualLayout.topPad + offsets[spreadIdx]
                    slotView.frame = frame
                }
                if let anchorBefore, isLiveResizing {
                    restoreAnchor(anchorBefore)
                }
            }

            // Notify current page to HUD / Scrubber
            let leadingPage = spreadLayout.firstPageIndex(forSpread: currentSpread) ?? 0
            if leadingPage != lastReportedPage {
                lastReportedPage = leadingPage
                parent.onCurrentPageChange(leadingPage)
            }

            // Plan extractions and evictions via ComicLoadWindowPlanner
            failedInWindow.removeAll(keepingCapacity: true)
            let engineRef = parent.engine
            Task {
                await engineRef.setVisiblePages(visiblePages)
            }
            scheduleExtractionWindow(
                currentSpread: currentSpread,
                visibleStart: range.start,
                visibleEnd: range.end
            )
        }

        private func scheduleExtractionWindow(
            currentSpread: Int,
            visibleStart: Int,
            visibleEnd: Int
        ) {
            let plan = ComicLoadWindowPlanner.planComicWindow(
                ComicWindowParams(
                    spreads: spreadLayout.spreads,
                    currentSpread: currentSpread,
                    prioritizedSpread: currentSpread,
                    visibleStart: visibleStart,
                    visibleEnd: visibleEnd,
                    preloadWindow: preloadProfile.preloadWindow,
                    retainPages: preloadProfile.retainPages,
                    extracted: Set(decodedPages.keys)
                )
            )

            // Evict pages beyond retainPages
            if !plan.release.isEmpty {
                for pageIndex in plan.release {
                    decodedPages.removeValue(forKey: pageIndex)
                    requestedPages.remove(pageIndex)
                    activeDecodeTasks.removeValue(forKey: pageIndex)?.cancel()
                }
                let toRelease = plan.release
                let engineRef = parent.engine
                Task {
                    await engineRef.releasePages(toRelease)
                }
            }

            // Cancel stale in-flight decodes no longer wanted
            let wantedSet = Set(plan.extract)
            for (pageIndex, task) in activeDecodeTasks where !wantedSet.contains(pageIndex) {
                task.cancel()
                activeDecodeTasks.removeValue(forKey: pageIndex)
                inFlightPages.remove(pageIndex)
                requestedPages.remove(pageIndex)
            }
            let engineRef = parent.engine
            Task {
                await engineRef.cancelStaleTasks(keeping: wantedSet)
            }

            let batchResult = ComicLoadWindowPlanner.selectComicExtractionBatch(
                ComicExtractionBatchParams(
                    extract: plan.extract,
                    requested: requestedPages,
                    inFlightCount: inFlightPages.count,
                    maxExtractPerTick: preloadProfile.maxExtractPerTick,
                    skipped: failedInWindow
                )
            )
            hasMoreExtract = batchResult.hasMore

            for pageIndex in batchResult.batch {
                requestedPages.insert(pageIndex)
                inFlightPages.insert(pageIndex)

                let task = Task { [weak self] in
                    do {
                        let decoded = try await engineRef.decodePage(at: pageIndex)
                        guard !Task.isCancelled else { return }
                        await MainActor.run {
                            self?.handleDecodedPage(decoded)
                        }
                    } catch {
                        guard !Task.isCancelled else { return }
                        await MainActor.run {
                            self?.handleDecodeFailure(pageIndex: pageIndex)
                        }
                    }
                }
                activeDecodeTasks[pageIndex] = task
            }
        }

        private func handleDecodedPage(_ decoded: DecodedComicPage) {
            let pageIndex = decoded.pageIndex
            activeDecodeTasks.removeValue(forKey: pageIndex)
            inFlightPages.remove(pageIndex)
            decodedPages[pageIndex] = decoded

            // Dynamic landscape spread detection & realignment (naturalWidth > naturalHeight * 1.2)
            if parent.preferences.comicLayout == .double,
               decoded.isWideSpread,
               !spreadLayout.widePages.contains(pageIndex) {
                let anchor = stableAnchor ?? readCurrentAnchor()
                spreadLayout = spreadLayout.registeringWidePage(pageIndex)
                virtualLayout = ComicVirtualLayout(
                    spreadCount: spreadLayout.spreads.count,
                    layout: parent.preferences.comicLayout,
                    fit: parent.preferences.comicFit,
                    viewportHeight: currentViewportSize().height,
                    manualScale: parent.manualScale
                )
                offsets = virtualLayout.offsets()
                updateDocumentFrame()
                if let anchor {
                    restoreAnchor(anchor)
                }
            }

            syncViewportAndPipeline(skipVelocitySample: true)
        }

        private func handleDecodeFailure(pageIndex: Int) {
            activeDecodeTasks.removeValue(forKey: pageIndex)
            inFlightPages.remove(pageIndex)
            requestedPages.remove(pageIndex)
            failedInWindow.insert(pageIndex)
            if hasMoreExtract {
                syncViewportAndPipeline(skipVelocitySample: true)
            }
        }

        // MARK: - Anchor Read / Restore / Jump / Progress

        private func readCurrentAnchor() -> ComicScrollAnchor? {
            guard let scrollView, let documentView, !spreadLayout.spreads.isEmpty else {
                return nil
            }
            let currentY = max(0, Double(scrollView.contentView.bounds.origin.y))
            let maxScroll = max(0, Double(documentView.bounds.height - scrollView.contentView.bounds.height))
            let spreadIdx = ComicVirtualLayout.anchorSpread(
                offsets: offsets,
                scrollTop: currentY - virtualLayout.topPad
            )
            let pageIdx = spreadLayout.firstPageIndex(forSpread: spreadIdx) ?? 0
            let spreadTop = spreadIdx < offsets.count ? offsets[spreadIdx] : 0
            let pageOffset = max(0, currentY - virtualLayout.topPad - spreadTop)
            let percent = maxScroll > 0 ? max(0, min(1, currentY / maxScroll)) : 0
            return ComicScrollAnchor(pageIndex: pageIdx, pageOffset: pageOffset, percent: percent)
        }

        private func restoreAnchor(_ anchor: ComicScrollAnchor) {
            guard let scrollView, let documentView else { return }
            let maxScroll = max(0, Double(documentView.bounds.height - scrollView.contentView.bounds.height))
            let targetY: Double
            if let spreadIdx = spreadLayout.spreadIndex(forPage: anchor.pageIndex),
               spreadIdx < offsets.count {
                targetY = virtualLayout.topPad + offsets[spreadIdx] + anchor.pageOffset
            } else {
                targetY = anchor.percent * maxScroll
            }
            scrollToY(max(0, min(maxScroll, targetY)), animated: false)
        }

        private func jumpToPage(_ pageIndex: Int) {
            guard let spreadIdx = spreadLayout.spreadIndex(forPage: pageIndex),
                  spreadIdx < offsets.count else {
                return
            }
            let targetY = max(0, virtualLayout.topPad + offsets[spreadIdx])
            scrollToY(targetY, animated: false)
            syncViewportAndPipeline(skipVelocitySample: true)
            emitProgressNow()
        }

        private func scrollToY(_ y: Double, animated: Bool) {
            guard let scrollView else { return }
            let point = NSPoint(x: scrollView.contentView.bounds.origin.x, y: CGFloat(y))
            isProgrammaticScroll = true
            if animated {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.16
                    scrollView.contentView.animator().setBoundsOrigin(point)
                } completionHandler: { [weak self] in
                    Task { @MainActor in
                        self?.isProgrammaticScroll = false
                    }
                }
            } else {
                scrollView.contentView.scroll(to: point)
                scrollView.reflectScrolledClipView(scrollView.contentView)
                isProgrammaticScroll = false
            }
        }

        private func scheduleThrottledProgressEmit() {
            let now = CACurrentMediaTime()
            if now - lastProgressEmitTime >= 0.05 {
                emitProgressNow()
                return
            }
            guard progressThrottleWorkItem == nil else { return }
            let item = DispatchWorkItem { [weak self] in
                self?.progressThrottleWorkItem = nil
                self?.emitProgressNow()
            }
            progressThrottleWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: item)
        }

        private func emitProgressNow() {
            guard let scrollView, let documentView, let anchor = readCurrentAnchor() else { return }
            lastProgressEmitTime = CACurrentMediaTime()
            stableAnchor = anchor

            let currentY = max(0, Double(scrollView.contentView.bounds.origin.y))
            let maxScroll = max(0, Double(documentView.bounds.height - scrollView.contentView.bounds.height))
            let totalPages = max(1, parent.pageCount)

            let progress = ReaderProgress(
                kind: .page,
                current: currentY,
                total: maxScroll,
                percent: anchor.percent,
                label: "\(anchor.pageIndex + 1) / \(totalPages)",
                pageIndex: anchor.pageIndex,
                pageOffset: anchor.pageOffset
            )
            parent.onProgress(progress)
        }

        private func currentViewportSize() -> CGSize {
            guard let scrollView else { return CGSize(width: 900, height: 900) }
            let bounds = scrollView.contentView.bounds.size
            return CGSize(
                width: bounds.width > 0 ? bounds.width : 900,
                height: bounds.height > 0 ? bounds.height : 900
            )
        }
    }
}
