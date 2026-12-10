import AppKit
import Metal
import MetalKit
import NatsuCore
import QuartzCore
import SwiftUI

/// Explicit `NSAccessibility` proxy element for a rendered comic page inside `MTKView`,
/// allowing VoiceOver to navigate and inspect individual manga pages despite custom Metal rendering.
public final class ComicPageAccessibilityElement: NSAccessibilityElement {
    public let pageIndex: Int
    public let totalPages: Int
    public let viewportRect: CGRect

    public init(
        pageIndex: Int,
        totalPages: Int,
        viewportRect: CGRect,
        parent: NSView
    ) {
        self.pageIndex = pageIndex
        self.totalPages = totalPages
        self.viewportRect = viewportRect
        super.init()
        setAccessibilityParent(parent)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Page \(pageIndex + 1) of \(totalPages)")
        setAccessibilityIdentifier("natsu.comic.page.\(pageIndex)")
    }

    public override func accessibilityFrame() -> NSRect {
        guard let parentView = accessibilityParent() as? NSView,
              let window = parentView.window else {
            return .zero
        }
        // Convert top-left viewport rect to AppKit bottom-left view coordinates, then screen coordinates.
        let flippedY = parentView.bounds.height - viewportRect.origin.y - viewportRect.size.height
        let viewRect = NSRect(
            x: viewportRect.origin.x,
            y: flippedY,
            width: viewportRect.size.width,
            height: viewportRect.size.height
        )
        let windowRect = parentView.convert(viewRect, to: nil)
        return window.convertToScreen(windowRect)
    }
}

/// Custom `MTKView` hosting the GPU-tiled manga/comic renderer with native macOS
/// trackpad scroll momentum, pinch-to-zoom, HiDPI backing scale, P3/sRGB color space
/// matching, resize anchor locking, and `NSAccessibility` proxies.
public final class ComicMetalView: MTKView {
    public weak var comicRenderer: ComicMetalRenderer?

    private var lastScrollEventTime: CFTimeInterval = 0
    private var cachedAccessibilityChildren: [ComicPageAccessibilityElement] = []

    public override var acceptsFirstResponder: Bool { true }

    public override init(frame frameRect: CGRect, device: MTLDevice?) {
        super.init(frame: frameRect, device: device)
        configureMetalSurface()
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
        configureMetalSurface()
    }

    private func configureMetalSurface() {
        colorPixelFormat = .bgra8Unorm
        clearColor = MTLClearColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0)
        preferredFramesPerSecond = 120
        framebufferOnly = true
        enableSetNeedsDisplay = false
        isPaused = false
        layer?.isOpaque = true
        updateBackingProperties()
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateBackingProperties()
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateBackingProperties()
    }

    public func updateBackingProperties() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        if let metalLayer = layer as? CAMetalLayer {
            metalLayer.contentsScale = scale
            let supportsP3 = window?.screen?.canRepresent(.P3) ?? true
            metalLayer.colorspace = supportsP3
                ? CGColorSpace(name: CGColorSpace.displayP3)
                : CGColorSpace(name: CGColorSpace.sRGB)
        }
        let size = bounds.size
        if size.width > 0 && size.height > 0 {
            drawableSize = CGSize(width: size.width * scale, height: size.height * scale)
        }
        comicRenderer?.updateBackingScale(Double(scale))
    }

    public override func setFrameSize(_ newSize: NSSize) {
        let sizeChanged = abs(newSize.width - frame.size.width) > 0.5
            || abs(newSize.height - frame.size.height) > 0.5
        if sizeChanged {
            comicRenderer?.beginResizeAnchorLock()
        }
        super.setFrameSize(newSize)
        updateBackingProperties()
        if sizeChanged {
            comicRenderer?.endResizeAnchorLock(newViewportSize: newSize)
        }
    }

    // MARK: - Trackpad Scroll, Pinch-to-Zoom & Keyboard Events

    public override func scrollWheel(with event: NSEvent) {
        let now = CACurrentMediaTime()
        let dt = lastScrollEventTime > 0 ? min(0.05, max(0.001, now - lastScrollEventTime)) : (1.0 / 60.0)
        lastScrollEventTime = now

        let deltaY: Double
        if event.hasPreciseScrollingDeltas {
            deltaY = -Double(event.scrollingDeltaY)
        } else {
            deltaY = -Double(event.scrollingDeltaY) * 24.0
        }

        let isBeginOrActive = event.phase == .began || event.phase == .changed
        let isEnded = event.phase == .ended || event.phase == .cancelled
        let isMomentum = event.momentumPhase != []

        comicRenderer?.handleScrollWheel(
            deltaY: deltaY,
            dt: dt,
            isUserTouching: isBeginOrActive,
            didEndTouch: isEnded,
            isSystemMomentum: isMomentum
        )
    }

    public override func magnify(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        let topLeftY = Double(bounds.height - localPoint.y)
        comicRenderer?.handlePinchMagnification(
            delta: Double(event.magnification),
            focalYInViewport: topLeftY
        )
    }

    public override func keyDown(with event: NSEvent) {
        guard let renderer = comicRenderer else {
            super.keyDown(with: event)
            return
        }
        switch event.keyCode {
        case 123: // Left arrow
            renderer.stepSpread(direction: renderer.isRTL ? 1 : -1)
        case 124: // Right arrow
            renderer.stepSpread(direction: renderer.isRTL ? -1 : 1)
        case 125, 121, 49: // Down arrow, Page Down, Space
            renderer.stepSpread(direction: 1)
        case 126, 116: // Up arrow, Page Up
            renderer.stepSpread(direction: -1)
        case 115: // Home
            renderer.jumpToPage(0)
        case 119: // End
            renderer.jumpToPage(max(0, renderer.pageCount - 1))
        default:
            super.keyDown(with: event)
        }
    }

    // MARK: - NSAccessibility Proxy Hierarchy & VoiceOver Announcements

    public func refreshAccessibilityChildren(from quads: [SpreadQuadLayout], totalPages: Int) {
        var elements: [ComicPageAccessibilityElement] = []
        for spread in quads {
            for page in spread.pages {
                elements.append(
                    ComicPageAccessibilityElement(
                        pageIndex: page.pageIndex,
                        totalPages: totalPages,
                        viewportRect: page.viewportFrame,
                        parent: self
                    )
                )
            }
        }
        cachedAccessibilityChildren = elements
        NSAccessibility.post(element: self, notification: .layoutChanged)
    }

    public func announcePageTurn(pageIndex: Int, totalPages: Int) {
        guard totalPages > 0 else { return }
        let message = "Page \(pageIndex + 1) of \(totalPages)"
        NSAccessibility.post(
            element: self,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.medium.rawValue
            ]
        )
    }

    public override func isAccessibilityElement() -> Bool {
        false
    }

    public override func accessibilityRole() -> NSAccessibility.Role? {
        .scrollArea
    }

    public override func accessibilityLabel() -> String? {
        "Comic Reader Canvas"
    }

    public override func accessibilityValue() -> Any? {
        guard let renderer = comicRenderer, renderer.pageCount > 0 else {
            return nil
        }
        return "Page \(renderer.currentPageIndex + 1) of \(renderer.pageCount)"
    }

    public override func accessibilityChildren() -> [Any]? {
        cachedAccessibilityChildren
    }
}

/// Dedicated Metal render coordinator executing the prefix-sum layout solver,
/// velocity-adaptive preload & eviction pipeline, scroll physics, and single-pass
/// Lanczos + night-filter GPU rendering.
public final class ComicMetalRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let pipelineState: MTLRenderPipelineState
    private let samplerState: MTLSamplerState
    public let textureCache: ComicTextureCache

    private weak var metalView: ComicMetalView?
    private var engine: ArchivePageEngine?

    public private(set) var pageCount: Int = 0
    public private(set) var currentPageIndex: Int = 0
    public private(set) var backingScaleFactor: Double = 2.0
    public private(set) var lastFrameDurationMs: Double = 0

    private var preferences: ReaderPreferences = ReaderPreferences()
    private var physics = ComicScrollPhysics()
    private var widePages: Set<Int> = []
    private var spreads: [[Int]] = []
    private var spreadOfPage: [Int] = []
    private var spreadHeights: [Int: Double] = [:]
    private var offsets: [Double] = [0]
    private var contentHeight: Double = 0
    private var viewportSize: CGSize = CGSize(width: 900, height: 900)

    private var velocitySample: ScrollVelocitySample?
    private var currentVelocityPtPerSec: Double = 0
    private var preloadProfile: AdaptivePreloadProfile = ComicPreloadPlanner.resolveAdaptivePreloadProfile(
        velocityPtPerSec: 0,
        intensity: .balanced
    )
    private var requestedPages: Set<Int> = []
    private var inFlightCount: Int = 0
    private var skippedPages: Set<Int> = []

    private var lockedResizeAnchor: ComicScrollAnchor?
    private var lastAnnouncedPage: Int = -1
    private var lastDrawTime: CFTimeInterval = 0
    private var memoryPressureSource: DispatchSourceMemoryPressure?

    public var onProgress: ((ReaderProgress) -> Void)?
    public var onManualScaleChanged: ((Double) -> Void)?

    public var isRTL: Bool {
        preferences.readingDirection == .rtl
    }

    public init?(device: MTLDevice, pixelFormat: MTLPixelFormat = .bgra8Unorm) {
        guard let queue = device.makeCommandQueue(),
              let pipeline = try? ComicMetalShaders.makePipelineState(device: device, pixelFormat: pixelFormat),
              let cache = ComicTextureCache(device: device) else {
            return nil
        }
        queue.label = "Natsu.ComicRenderCommandQueue"

        let samplerDesc = MTLSamplerDescriptor()
        samplerDesc.minFilter = .linear
        samplerDesc.magFilter = .linear
        samplerDesc.mipFilter = .notMipmapped
        samplerDesc.sAddressMode = .clampToEdge
        samplerDesc.tAddressMode = .clampToEdge
        guard let sampler = device.makeSamplerState(descriptor: samplerDesc) else {
            return nil
        }

        self.device = device
        self.commandQueue = queue
        self.pipelineState = pipeline
        self.samplerState = sampler
        self.textureCache = cache
        super.init()

        installMemoryPressureHandler()
    }

    deinit {
        dispose()
    }

    public func attach(to view: ComicMetalView) {
        self.metalView = view
        view.comicRenderer = self
        view.delegate = self
        if view.bounds.size.width > 0 && view.bounds.size.height > 0 {
            viewportSize = view.bounds.size
        }
        backingScaleFactor = Double(view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0)
    }

    public func configure(
        engine: ArchivePageEngine?,
        pageCount: Int,
        preferences: ReaderPreferences,
        manualScale: Double,
        initialProgress: ReaderProgress? = nil
    ) {
        let engineChanged = self.engine !== engine
        let layoutChanged = self.preferences.comicLayout != preferences.comicLayout
            || self.preferences.comicFit != preferences.comicFit
            || self.preferences.comicCoverSolo != preferences.comicCoverSolo
            || self.preferences.readingDirection != preferences.readingDirection
            || abs(self.physics.manualScale - ComicLayoutSolver.clampManualScale(manualScale)) > 0.001

        let savedAnchor: ComicScrollAnchor? = (!engineChanged && layoutChanged)
            ? readCurrentAnchor()
            : nil

        self.preferences = preferences
        self.physics.manualScale = ComicLayoutSolver.clampManualScale(manualScale)

        if engineChanged {
            textureCache.evict(pages: Array(textureCache.cachedPageIndices))
            requestedPages.removeAll()
            skippedPages.removeAll()
            inFlightCount = 0
            widePages.removeAll()
            spreadHeights.removeAll()
            self.engine = engine
            self.pageCount = pageCount
            self.lastAnnouncedPage = -1
            self.velocitySample = nil
            self.currentVelocityPtPerSec = 0
        }

        if engineChanged || layoutChanged {
            spreadHeights.removeAll()
            recomputeSpreadsAndOffsets()
            if let savedAnchor {
                restore(anchor: savedAnchor)
            } else if engineChanged, let initialProgress {
                restore(anchor: ComicScrollAnchor(
                    pageIndex: initialProgress.pageIndex,
                    pageOffset: initialProgress.pageOffset,
                    percent: initialProgress.percent
                ))
            }
            scheduleWindowWork()
        }

        metalView?.isPaused = false
    }

    public func updateBackingScale(_ scale: Double) {
        backingScaleFactor = max(1.0, scale)
    }

    // MARK: - Resize Anchor Lock (`{ pageIndex, pageOffset, percent }`)

    public func beginResizeAnchorLock() {
        if lockedResizeAnchor == nil {
            lockedResizeAnchor = readCurrentAnchor()
        }
    }

    public func endResizeAnchorLock(newViewportSize: CGSize) {
        guard newViewportSize.width > 0 && newViewportSize.height > 0 else { return }
        viewportSize = newViewportSize
        spreadHeights.removeAll()
        recomputeSpreadsAndOffsets()
        if let anchor = lockedResizeAnchor {
            restore(anchor: anchor)
            lockedResizeAnchor = nil
        }
        scheduleWindowWork()
        emitProgress()
    }

    public func readCurrentAnchor() -> ComicScrollAnchor {
        let topPad = ComicLayoutSolver.effectiveTopPad(for: preferences.comicLayout)
        return ComicLayoutSolver.readScrollAnchor(
            scrollTop: physics.scrollTop,
            contentHeight: contentHeight,
            viewportHeight: Double(viewportSize.height),
            offsets: offsets,
            spreads: spreads,
            topPad: topPad
        )
    }

    public func restore(anchor: ComicScrollAnchor) {
        let topPad = ComicLayoutSolver.effectiveTopPad(for: preferences.comicLayout)
        physics.scrollTop = ComicLayoutSolver.resolveScrollTop(
            for: anchor,
            contentHeight: contentHeight,
            viewportHeight: Double(viewportSize.height),
            offsets: offsets,
            spreadOfPage: spreadOfPage,
            topPad: topPad
        )
        physics.velocityY = 0
        physics.snapTargetY = nil
    }

    // MARK: - Navigation & Input

    public func jumpToPage(_ pageIndex: Int) {
        guard pageCount > 0 else { return }
        let clamped = max(0, min(pageCount - 1, pageIndex))
        let topPad = ComicLayoutSolver.effectiveTopPad(for: preferences.comicLayout)
        let s = clamped < spreadOfPage.count ? spreadOfPage[clamped] : 0
        let targetY = (s < offsets.count) ? (topPad + offsets[s]) : 0
        let maxScroll = max(0, contentHeight - Double(viewportSize.height))
        physics.scrollTop = max(0, min(maxScroll, targetY))
        physics.velocityY = 0
        physics.snapTargetY = nil
        scheduleWindowWork()
        emitProgress()
    }

    public func stepSpread(direction: Int) {
        guard !spreads.isEmpty else { return }
        let topPad = ComicLayoutSolver.effectiveTopPad(for: preferences.comicLayout)
        let currentSpread = ComicLayoutSolver.anchorSpread(
            offsets: offsets,
            scrollTop: physics.scrollTop + Double(viewportSize.height) * 0.35 - topPad
        )
        let targetSpread = max(0, min(spreads.count - 1, currentSpread + direction))
        if let firstPage = spreads[targetSpread].first {
            jumpToPage(firstPage)
        }
    }

    public func handleScrollWheel(
        deltaY: Double,
        dt: Double,
        isUserTouching: Bool,
        didEndTouch: Bool,
        isSystemMomentum: Bool
    ) {
        let maxScroll = max(0, contentHeight - Double(viewportSize.height))
        physics.isInteracting = isUserTouching
        physics.applyScrollDelta(
            deltaY: deltaY,
            dt: dt,
            maxScroll: maxScroll,
            viewportHeight: Double(viewportSize.height),
            allowRubberBand: !isSystemMomentum
        )

        let nowMs = CACurrentMediaTime() * 1000.0
        let nextSample = ComicPreloadPlanner.nextScrollVelocitySample(
            previous: velocitySample,
            current: ScrollVelocitySample(position: physics.scrollTop, atMs: nowMs)
        )
        velocitySample = nextSample.sample
        currentVelocityPtPerSec = nextSample.velocityPtPerSec

        if didEndTouch {
            physics.isInteracting = false
            let topPad = ComicLayoutSolver.effectiveTopPad(for: preferences.comicLayout)
            physics.scheduleSnapIfNeeded(
                snapEnabled: preferences.mangaSnapToPage,
                layout: preferences.comicLayout,
                fit: preferences.comicFit,
                offsets: offsets,
                topPad: topPad,
                maxScroll: maxScroll
            )
        }

        scheduleWindowWork()
        emitProgress()
    }

    public func handlePinchMagnification(delta: Double, focalYInViewport: Double) {
        let newScale = physics.applyPinchMagnification(
            magnificationDelta: delta,
            focalYInViewport: focalYInViewport
        )
        preferences.comicFit = .manual
        spreadHeights.removeAll()
        recomputeSpreadsAndOffsets()
        let maxScroll = max(0, contentHeight - Double(viewportSize.height))
        physics.scrollTop = max(0, min(maxScroll, physics.scrollTop))
        onManualScaleChanged?(newScale)
        scheduleWindowWork()
        emitProgress()
    }

    // MARK: - MTKViewDelegate

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        guard size.width > 0 && size.height > 0 else { return }
        let scale = max(1.0, backingScaleFactor)
        viewportSize = CGSize(width: Double(size.width) / scale, height: Double(size.height) / scale)
    }

    public func draw(in view: MTKView) {
        let frameStart = CACurrentMediaTime()
        let dt = lastDrawTime > 0 ? min(0.05, max(0.001, frameStart - lastDrawTime)) : (1.0 / 120.0)
        lastDrawTime = frameStart

        let maxScroll = max(0, contentHeight - Double(viewportSize.height))
        let stillMoving = physics.step(dt: dt, maxScroll: maxScroll)
        if stillMoving {
            scheduleWindowWork()
            emitProgress()
        }

        guard let drawable = view.currentDrawable,
              let renderPassDescriptor = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor) else {
            return
        }

        encoder.label = "Natsu.ComicTiledRenderPass"
        encoder.setRenderPipelineState(pipelineState)
        encoder.setFragmentSamplerState(samplerState, index: 0)

        let topPad = ComicLayoutSolver.effectiveTopPad(for: preferences.comicLayout)
        let visibleRange = ComicLayoutSolver.findSpreadRange(
            offsets: offsets,
            top: physics.scrollTop - topPad,
            bottom: physics.scrollTop + Double(viewportSize.height) - topPad,
            overscan: 0
        )

        let visibleQuads = ComicLayoutSolver.computeVisibleSpreadQuads(
            spreads: spreads,
            offsets: offsets,
            visibleRange: visibleRange,
            pageNaturalSizes: textureCache.allNaturalSizes(),
            fit: preferences.comicFit,
            layout: preferences.comicLayout,
            readingDirection: preferences.readingDirection,
            manualScale: physics.manualScale,
            viewportSize: viewportSize,
            scrollTop: physics.scrollTop,
            topPad: topPad
        )

        let drawableW = Float(view.drawableSize.width)
        let drawableH = Float(view.drawableSize.height)
        let scaleF = Float(backingScaleFactor)
        let useLanczos = !stillMoving && currentVelocityPtPerSec < ComicPreloadPlanner.fastScrollVelocityThreshold

        for spread in visibleQuads {
            for pageQuad in spread.pages {
                guard let uploaded = textureCache.uploadedPage(for: pageQuad.pageIndex) else {
                    continue
                }
                let pageFrame = pageQuad.viewportFrame
                for tile in uploaded.tiles {
                    let norm = tile.spec.normalizedRect
                    let tileX = Float(pageFrame.origin.x + norm.origin.x * pageFrame.size.width) * scaleF
                    let tileY = Float(pageFrame.origin.y + norm.origin.y * pageFrame.size.height) * scaleF
                    let tileW = Float(norm.size.width * pageFrame.size.width) * scaleF
                    let tileH = Float(norm.size.height * pageFrame.size.height) * scaleF

                    // Frustum cull tiles completely outside the drawable viewport
                    if tileY + tileH < 0 || tileY > drawableH || tileX + tileW < 0 || tileX > drawableW {
                        continue
                    }

                    var uniforms = ComicTileUniforms(
                        quadRect: SIMD4<Float>(tileX, tileY, tileW, tileH),
                        viewportSize: SIMD2<Float>(drawableW, drawableH),
                        textureSize: SIMD2<Float>(Float(tile.texture.width), Float(tile.texture.height)),
                        nightFilter: preferences.comicNightFilter,
                        useLanczos: useLanczos
                    )

                    encoder.setVertexBytes(&uniforms, length: MemoryLayout<ComicTileUniforms>.stride, index: 0)
                    encoder.setFragmentBytes(&uniforms, length: MemoryLayout<ComicTileUniforms>.stride, index: 0)
                    encoder.setFragmentTexture(tile.texture, index: 0)
                    encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                }
            }
        }

        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()

        lastFrameDurationMs = (CACurrentMediaTime() - frameStart) * 1000.0
        metalView?.refreshAccessibilityChildren(from: visibleQuads, totalPages: pageCount)
    }

    // MARK: - Disposal & Memory Pressure

    public func dispose() {
        memoryPressureSource?.cancel()
        memoryPressureSource = nil
        textureCache.disposeAll()
        requestedPages.removeAll()
        skippedPages.removeAll()
        inFlightCount = 0
        let engineToDispose = engine
        engine = nil
        if let engineToDispose {
            Task {
                await engineToDispose.dispose()
            }
        }
    }

    private func installMemoryPressureHandler() {
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.handleMemoryPressure()
        }
        source.resume()
        memoryPressureSource = source
    }

    public func handleMemoryPressure() {
        let topPad = ComicLayoutSolver.effectiveTopPad(for: preferences.comicLayout)
        let range = ComicLayoutSolver.findSpreadRange(
            offsets: offsets,
            top: physics.scrollTop - topPad,
            bottom: physics.scrollTop + Double(viewportSize.height) - topPad,
            overscan: 0
        )
        var visiblePages: Set<Int> = []
        if range.start <= range.end {
            for s in range.start...range.end where s >= 0 && s < spreads.count {
                visiblePages.formUnion(spreads[s])
            }
        }
        textureCache.purgeOutside(visiblePages: visiblePages)
        requestedPages = requestedPages.intersection(visiblePages)
    }

    // MARK: - Layout & Preload Pipeline

    private func recomputeSpreadsAndOffsets() {
        spreads = ComicLayoutSolver.computeSpreads(
            pageCount: pageCount,
            layout: preferences.comicLayout,
            coverSolo: preferences.comicCoverSolo,
            widePages: preferences.comicLayout == .double ? widePages : []
        )
        spreadOfPage = ComicLayoutSolver.spreadOfPageMap(spreads: spreads, pageCount: pageCount)

        let estHeight = ComicLayoutSolver.estimatedSpreadHeight(
            fit: preferences.comicFit,
            layout: preferences.comicLayout,
            manualScale: physics.manualScale,
            viewportHeight: Double(viewportSize.height)
        )
        let naturalSizes = textureCache.allNaturalSizes()
        let heights: [Double] = spreads.enumerated().map { sIdx, pages in
            if let measured = spreadHeights[sIdx] {
                return measured
            }
            let isDoubleSlot = preferences.comicLayout == .double && pages.count == 2
            var maxH: Double = 0
            for pIdx in pages {
                if let nat = naturalSizes[pIdx] {
                    let disp = ComicLayoutSolver.displaySize(
                        naturalSize: nat,
                        fit: preferences.comicFit,
                        layout: preferences.comicLayout,
                        manualScale: physics.manualScale,
                        viewportSize: viewportSize,
                        isDoubleSpreadSlot: isDoubleSlot
                    )
                    maxH = max(maxH, Double(disp.height))
                }
            }
            return maxH > 0 ? maxH : estHeight
        }

        let gap = ComicLayoutSolver.effectiveGap(for: preferences.comicLayout)
        let topPad = ComicLayoutSolver.effectiveTopPad(for: preferences.comicLayout)
        offsets = ComicLayoutSolver.cumulativeOffsets(heights: heights, gap: gap)
        contentHeight = topPad + (offsets.last ?? 0) + (preferences.comicLayout == .webtoon ? 0 : topPad)
    }

    private func scheduleWindowWork() {
        guard let engine, pageCount > 0, !spreads.isEmpty else { return }

        preloadProfile = ComicPreloadPlanner.resolveAdaptivePreloadProfile(
            velocityPtPerSec: currentVelocityPtPerSec,
            intensity: preferences.preloadIntensity
        )

        let topPad = ComicLayoutSolver.effectiveTopPad(for: preferences.comicLayout)
        let visibleRange = ComicLayoutSolver.findSpreadRange(
            offsets: offsets,
            top: physics.scrollTop - topPad,
            bottom: physics.scrollTop + Double(viewportSize.height) - topPad,
            overscan: preloadProfile.renderWindow
        )
        let currentSpread = ComicLayoutSolver.anchorSpread(
            offsets: offsets,
            scrollTop: physics.scrollTop + Double(viewportSize.height) * 0.35 - topPad
        )

        let plan = ComicPreloadPlanner.planComicWindow(
            spreads: spreads,
            currentSpread: currentSpread,
            prioritizedSpread: currentSpread,
            visibleStart: visibleRange.start,
            visibleEnd: visibleRange.end,
            preloadWindow: preloadProfile.preloadWindow,
            retainPages: preloadProfile.retainPages,
            extracted: textureCache.cachedPageIndices
        )

        if !plan.release.isEmpty {
            textureCache.evict(pages: plan.release)
            for idx in plan.release {
                requestedPages.remove(idx)
                Task {
                    await engine.releasePage(at: idx)
                }
            }
        }

        let batchResult = ComicPreloadPlanner.selectComicExtractionBatch(
            extract: plan.extract,
            requested: requestedPages,
            inFlightCount: inFlightCount,
            maxExtractPerTick: preloadProfile.maxExtractPerTick,
            skipped: skippedPages
        )

        for pageIndex in batchResult.batch {
            requestedPages.insert(pageIndex)
            inFlightCount += 1
            textureCache.scheduleUpload(pageIndex: pageIndex, engine: engine) { [weak self] uploaded in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.inFlightCount = max(0, self.inFlightCount - 1)
                    if let uploaded {
                        if ComicLayoutSolver.isWidePage(
                            width: Double(uploaded.naturalSize.width),
                            height: Double(uploaded.naturalSize.height)
                        ) && !self.widePages.contains(pageIndex) {
                            let anchor = self.readCurrentAnchor()
                            self.widePages.insert(pageIndex)
                            self.recomputeSpreadsAndOffsets()
                            self.restore(anchor: anchor)
                        } else {
                            self.recomputeSpreadsAndOffsets()
                        }
                    } else {
                        self.requestedPages.remove(pageIndex)
                        self.skippedPages.insert(pageIndex)
                    }
                    if batchResult.hasMore {
                        self.scheduleWindowWork()
                    }
                }
            }
        }
    }

    private func emitProgress() {
        guard pageCount > 0 else { return }
        let anchor = readCurrentAnchor()
        let pageIndex = max(0, min(pageCount - 1, anchor.pageIndex ?? 0))
        currentPageIndex = pageIndex

        if pageIndex != lastAnnouncedPage {
            lastAnnouncedPage = pageIndex
            metalView?.announcePageTurn(pageIndex: pageIndex, totalPages: pageCount)
        }

        let maxScroll = max(0, contentHeight - Double(viewportSize.height))
        let progress = ReaderProgress(
            kind: .page,
            current: physics.scrollTop,
            total: maxScroll,
            percent: anchor.percent,
            label: "\(pageIndex + 1) / \(pageCount)",
            pageIndex: pageIndex,
            pageOffset: anchor.pageOffset
        )
        onProgress?(progress)
    }
}

/// SwiftUI `NSViewRepresentable` wrapper hosting `ComicMetalView`.
public struct ComicMetalCanvasView: NSViewRepresentable {
    public let engine: ArchivePageEngine?
    public let pageCount: Int
    public let preferences: ReaderPreferences
    public let manualScale: Double
    public let initialProgress: ReaderProgress?
    public let jumpToPageIndex: Int?
    public let jumpToken: Int
    public let onProgress: (ReaderProgress) -> Void
    public let onManualScaleChanged: (Double) -> Void

    public init(
        engine: ArchivePageEngine?,
        pageCount: Int,
        preferences: ReaderPreferences,
        manualScale: Double,
        initialProgress: ReaderProgress? = nil,
        jumpToPageIndex: Int? = nil,
        jumpToken: Int = 0,
        onProgress: @escaping (ReaderProgress) -> Void,
        onManualScaleChanged: @escaping (Double) -> Void
    ) {
        self.engine = engine
        self.pageCount = pageCount
        self.preferences = preferences
        self.manualScale = manualScale
        self.initialProgress = initialProgress
        self.jumpToPageIndex = jumpToPageIndex
        self.jumpToken = jumpToken
        self.onProgress = onProgress
        self.onManualScaleChanged = onManualScaleChanged
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeNSView(context: Context) -> ComicMetalView {
        let device = MTLCreateSystemDefaultDevice()
        let view = ComicMetalView(frame: .zero, device: device)
        if let device, let renderer = ComicMetalRenderer(device: device, pixelFormat: view.colorPixelFormat) {
            renderer.onProgress = onProgress
            renderer.onManualScaleChanged = onManualScaleChanged
            renderer.attach(to: view)
            renderer.configure(
                engine: engine,
                pageCount: pageCount,
                preferences: preferences,
                manualScale: manualScale,
                initialProgress: initialProgress
            )
            context.coordinator.renderer = renderer
        }
        return view
    }

    public func updateNSView(_ nsView: ComicMetalView, context: Context) {
        guard let renderer = context.coordinator.renderer else { return }
        renderer.onProgress = onProgress
        renderer.onManualScaleChanged = onManualScaleChanged
        renderer.configure(
            engine: engine,
            pageCount: pageCount,
            preferences: preferences,
            manualScale: manualScale,
            initialProgress: initialProgress
        )

        if let targetPage = jumpToPageIndex, jumpToken != context.coordinator.lastJumpToken {
            context.coordinator.lastJumpToken = jumpToken
            renderer.jumpToPage(targetPage)
        }
    }

    public static func dismantleNSView(_ nsView: ComicMetalView, coordinator: Coordinator) {
        coordinator.renderer?.dispose()
        coordinator.renderer = nil
    }

    public final class Coordinator {
        var renderer: ComicMetalRenderer?
        var lastJumpToken: Int = 0
    }
}
