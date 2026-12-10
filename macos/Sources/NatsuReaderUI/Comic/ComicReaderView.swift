import CoreGraphics
import NatsuCore
import SwiftUI

/// Applies view-aligned scroll snapping when `mangaSnapToPage` is active outside `webtoon` and `manual` modes.
private struct ComicSnapScrollBehaviorModifier: ViewModifier {
    let isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.scrollTargetBehavior(.viewAligned)
        } else {
            content
        }
    }
}

/// Pure SwiftUI lazy scroll engine for local CBZ, ZIP, CBR, and RAR manga archives.
///
/// Uses macOS 15+ SwiftUI scroll primitives (`ScrollView`, `LazyVStack`, `ScrollPosition`,
/// `onScrollGeometryChange`, `.scrollTargetLayout()`, `.scrollTargetBehavior(.viewAligned)`)
/// backed by off-main-actor `ArchivePageEngine` and `ThumbnailCacheActor`.
public struct ComicReaderView: View {
    public let fileURL: URL
    public let format: BookFormat
    public let preferences: ReaderPreferences
    @Binding public var manualScale: Double
    public let initialProgress: ReaderProgress?
    public let onProgress: (ReaderProgress) -> Void

    @State private var viewModel = ComicReaderViewModel()

    public init(
        fileURL: URL,
        format: BookFormat,
        preferences: ReaderPreferences,
        manualScale: Binding<Double> = .constant(1.0),
        initialProgress: ReaderProgress? = nil,
        onProgress: @escaping (ReaderProgress) -> Void
    ) {
        self.fileURL = fileURL
        self.format = format
        self.preferences = preferences
        self._manualScale = manualScale
        self.initialProgress = initialProgress
        self.onProgress = onProgress
    }

    private var isSnapEnabled: Bool {
        ComicFitCalculator.isSnapEnabled(
            mangaSnapToPage: preferences.mangaSnapToPage,
            layout: preferences.comicLayout,
            fit: preferences.comicFit
        )
    }

    private var spreadSpacing: CGFloat {
        CGFloat(ComicFitCalculator.spreadSpacing(for: preferences.comicLayout))
    }

    private var scrollAxes: Axis.Set {
        switch preferences.comicFit {
        case .manual, .original:
            return [.vertical, .horizontal]
        case .width, .height, .page:
            return .vertical
        }
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            if let errorMessage = viewModel.errorMessage {
                ContentUnavailableView(
                    "Unable to Open Manga Archive",
                    systemImage: "exclamationmark.triangle",
                    description: Text(errorMessage)
                )
            } else if viewModel.isLoading || viewModel.pageCount == 0 {
                ProgressView("Opening \(fileURL.lastPathComponent)…")
                    .controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                comicScrollViewport
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                bottomOverlayChrome
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
            }
        }
        .background(.background)
        .focusable()
        .onKeyPress { press in
            handleKeyPress(press)
        }
        .task(id: fileURL) {
            viewModel.setManualScale(manualScale)
            await viewModel.open(
                fileURL: fileURL,
                format: format,
                preferences: preferences,
                savedProgress: initialProgress,
                onProgress: onProgress
            )
        }
        .onChange(of: preferences) { _, updated in
            viewModel.applyPreferences(updated, preserveAnchor: true)
        }
        .onChange(of: manualScale) { _, updated in
            viewModel.setManualScale(updated)
        }
        .onDisappear {
            Task {
                await viewModel.dispose()
            }
        }
    }

    // MARK: - Pure SwiftUI Lazy Scroll Viewport

    private var comicScrollViewport: some View {
        ScrollView(scrollAxes) {
            LazyVStack(alignment: .center, spacing: spreadSpacing) {
                ForEach(viewModel.spreads) { spread in
                    spreadRow(spread)
                        .id(spread.id)
                        .onAppear {
                            viewModel.spreadDidAppear(spread)
                        }
                }
            }
            .scrollTargetLayout()
            .padding(.top, preferences.comicLayout == .webtoon ? 0 : 72)
            .padding(.bottom, preferences.comicLayout == .webtoon ? 0 : 96)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition($viewModel.scrollPosition)
        .modifier(ComicSnapScrollBehaviorModifier(isEnabled: isSnapEnabled))
        .onScrollGeometryChange(for: ComicScrollGeometry.self) { geometry in
            ComicScrollGeometry(
                contentOffsetY: Double(geometry.contentOffset.y),
                contentHeight: Double(geometry.contentSize.height),
                containerWidth: Double(geometry.containerSize.width),
                containerHeight: Double(geometry.containerSize.height)
            )
        } action: { oldGeometry, newGeometry in
            viewModel.handleScrollGeometryChange(
                oldGeometry: oldGeometry,
                newGeometry: newGeometry
            )
        }
    }

    @ViewBuilder
    private func spreadRow(_ spread: ComicSpread) -> some View {
        let ordered = spread.orderedPages(rtl: preferences.readingDirection == .rtl)
        let placeholderHeight = viewModel.estimatedHeight(for: spread)

        HStack(alignment: .center, spacing: spread.isDouble ? CGFloat(ComicFitCalculator.doublePageGap) : 0) {
            ForEach(ordered, id: \.self) { pageIndex in
                if let decoded = viewModel.decodedPages[pageIndex] {
                    let size = ComicFitCalculator.displaySize(
                        naturalWidth: Double(decoded.naturalWidth),
                        naturalHeight: Double(decoded.naturalHeight),
                        fit: preferences.comicFit,
                        layout: preferences.comicLayout,
                        isDoubleSpread: spread.isDouble,
                        viewportSize: viewModel.viewportSize,
                        manualScale: viewModel.manualScale
                    )
                    Image(decorative: decoded.image, scale: 1.0, orientation: .up)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: size.width, height: size.height)
                        .comicNightFilter(preferences.comicNightFilter)
                        .accessibilityLabel("Page \(pageIndex + 1)")
                } else {
                    ZStack {
                        RoundedRectangle(
                            cornerRadius: preferences.comicLayout == .webtoon ? 0 : 6,
                            style: .continuous
                        )
                        .fill(Color.primary.opacity(0.05))
                        ProgressView()
                            .controlSize(.small)
                    }
                    .frame(
                        maxWidth: spread.isDouble
                            ? max(120, (viewModel.viewportSize.width - 32) / 2)
                            : max(200, viewModel.viewportSize.width - 24),
                        minHeight: placeholderHeight,
                        idealHeight: placeholderHeight
                    )
                    .accessibilityLabel("Loading page \(pageIndex + 1)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    // MARK: - Bottom HUD, Manual Zoom & Thumbnail Scrubber

    private var bottomOverlayChrome: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                if preferences.comicFit == .manual {
                    manualZoomPill
                }

                Spacer()

                ComicPageHudView(
                    currentPage: viewModel.currentPageIndex + 1,
                    totalPages: viewModel.pageCount
                )
            }

            ComicScrubberView(
                pageCount: viewModel.pageCount,
                currentPage: viewModel.currentPageIndex,
                rtl: preferences.readingDirection == .rtl,
                onSeek: { pageIndex in
                    viewModel.seekToPage(pageIndex)
                },
                requestThumbnail: { pageIndex in
                    await viewModel.requestThumbnail(forPage: pageIndex)
                }
            )
            .frame(maxWidth: 620)
        }
    }

    private var manualZoomPill: some View {
        HStack(spacing: 8) {
            Button {
                let next = ComicFitCalculator.clampManualScale(manualScale - ComicFitCalculator.manualScaleStep)
                manualScale = next
                viewModel.setManualScale(next)
            } label: {
                Image(systemName: "minus.magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Zoom Out")

            Text("\(Int((viewModel.manualScale * 100).rounded()))%")
                .font(.caption.monospacedDigit().weight(.semibold))
                .frame(minWidth: 40)

            Button {
                let next = ComicFitCalculator.clampManualScale(manualScale + ComicFitCalculator.manualScaleStep)
                manualScale = next
                viewModel.setManualScale(next)
            } label: {
                Image(systemName: "plus.magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Zoom In")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .liquidGlassSurface(cornerRadius: 12)
    }

    // MARK: - Keyboard Navigation

    private func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        let isRTL = preferences.readingDirection == .rtl
        switch press.key {
        case .leftArrow:
            if isRTL { viewModel.stepNextSpread() } else { viewModel.stepPreviousSpread() }
            return .handled
        case .rightArrow:
            if isRTL { viewModel.stepPreviousSpread() } else { viewModel.stepNextSpread() }
            return .handled
        case .pageDown, .space:
            viewModel.stepNextSpread()
            return .handled
        case .pageUp:
            viewModel.stepPreviousSpread()
            return .handled
        default:
            if preferences.comicFit == .manual {
                if press.characters == "+" || press.characters == "=" {
                    let next = ComicFitCalculator.clampManualScale(manualScale + ComicFitCalculator.manualScaleStep)
                    manualScale = next
                    viewModel.setManualScale(next)
                    return .handled
                }
                if press.characters == "-" {
                    let next = ComicFitCalculator.clampManualScale(manualScale - ComicFitCalculator.manualScaleStep)
                    manualScale = next
                    viewModel.setManualScale(next)
                    return .handled
                }
            }
            return .ignored
        }
    }
}
