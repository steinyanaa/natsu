import AppKit
import NatsuCore
import PDFKit
import SwiftUI

/// Native `PDFKit` `PDFView` wrapped in `NSViewRepresentable` with `ComicFitMode` scaling
/// (`width`, `height`, `page`, `original`, `manual`), crisp Retina vector rendering,
/// debounced resize anchor preservation, and `ReaderProgress` reporting.
/// Mirrors `src/reader/PdfPane.tsx:L130-L295`.
public struct PdfReaderView: NSViewRepresentable {
    public let fileURL: URL
    public let fitMode: ComicFitMode
    public let manualScale: Double
    public let initialProgress: ReaderProgress?
    public let jumpToProgress: ReaderProgress?
    public let onProgress: (ReaderProgress) -> Void

    public init(
        fileURL: URL,
        fitMode: ComicFitMode = .width,
        manualScale: Double = 1.05,
        initialProgress: ReaderProgress? = nil,
        jumpToProgress: ReaderProgress? = nil,
        onProgress: @escaping (ReaderProgress) -> Void
    ) {
        self.fileURL = fileURL
        self.fitMode = fitMode
        self.manualScale = manualScale
        self.initialProgress = initialProgress
        self.jumpToProgress = jumpToProgress
        self.onProgress = onProgress
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    public func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView(frame: .zero)
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.autoScales = false
        pdfView.interpolationQuality = .high
        pdfView.backgroundColor = .textBackgroundColor
        pdfView.postsFrameChangedNotifications = true

        context.coordinator.attach(to: pdfView)
        context.coordinator.loadDocument(at: fileURL)
        return pdfView
    }

    public func updateNSView(_ nsView: PDFView, context: Context) {
        let coordinator = context.coordinator
        let urlChanged = coordinator.loadedURL != fileURL
        let fitChanged = coordinator.lastFitMode != fitMode || abs(coordinator.lastManualScale - manualScale) > 0.001
        let jumpChanged = jumpToProgress != nil && jumpToProgress != coordinator.lastAppliedJump

        coordinator.parent = self

        if urlChanged {
            coordinator.loadDocument(at: fileURL)
        } else if fitChanged {
            coordinator.applyFitScale(preservingAnchor: true)
        }

        if jumpChanged, let target = jumpToProgress {
            coordinator.lastAppliedJump = target
            coordinator.restore(progress: target)
        }
    }

    public static func dismantleNSView(_ nsView: PDFView, coordinator: Coordinator) {
        coordinator.detach()
    }

    public final class Coordinator: NSObject {
        var parent: PdfReaderView
        weak var pdfView: PDFView?
        var loadedURL: URL?
        var lastFitMode: ComicFitMode?
        var lastManualScale: Double = 1.05
        var lastAppliedJump: ReaderProgress?

        private var observers: [NSObjectProtocol] = []
        private var stableAnchor: PdfScrollAnchor?
        private var resizeAnchor: PdfScrollAnchor?
        private var resizeWorkItem: DispatchWorkItem?
        private var hasRestoredInitial = false

        init(parent: PdfReaderView) {
            self.parent = parent
        }

        func attach(to pdfView: PDFView) {
            self.pdfView = pdfView
            let center = NotificationCenter.default

            observers.append(
                center.addObserver(
                    forName: .PDFViewPageChanged,
                    object: pdfView,
                    queue: .main
                ) { [weak self] _ in
                    self?.emitProgress()
                }
            )

            observers.append(
                center.addObserver(
                    forName: .PDFViewVisiblePagesChanged,
                    object: pdfView,
                    queue: .main
                ) { [weak self] _ in
                    self?.emitProgress()
                }
            )

            observers.append(
                center.addObserver(
                    forName: NSView.frameDidChangeNotification,
                    object: pdfView,
                    queue: .main
                ) { [weak self] _ in
                    self?.handleResize()
                }
            )
        }

        func detach() {
            resizeWorkItem?.cancel()
            resizeWorkItem = nil
            let center = NotificationCenter.default
            for observer in observers {
                center.removeObserver(observer)
            }
            observers.removeAll()
        }

        func loadDocument(at url: URL) {
            guard let pdfView else { return }
            loadedURL = url
            hasRestoredInitial = false
            stableAnchor = nil
            resizeAnchor = nil

            guard let document = PDFDocument(url: url) else {
                pdfView.document = nil
                return
            }

            pdfView.document = document
            applyFitScale(preservingAnchor: false)

            if !hasRestoredInitial, let initial = parent.initialProgress {
                hasRestoredInitial = true
                DispatchQueue.main.async { [weak self] in
                    self?.restore(progress: initial)
                }
            } else {
                emitProgress()
            }
        }

        func applyFitScale(preservingAnchor: Bool) {
            guard let pdfView,
                  let document = pdfView.document,
                  let firstPage = document.page(at: 0) else {
                return
            }

            let anchorToRestore = preservingAnchor ? (readCurrentAnchor() ?? stableAnchor) : nil
            let pageBounds = firstPage.bounds(for: .mediaBox)
            let containerSize = pdfView.bounds.size

            let nextScale = PdfFitCalculator.computeScale(
                fit: parent.fitMode,
                pageSize: pageBounds.size,
                containerSize: containerSize.width > 0 && containerSize.height > 0
                    ? containerSize
                    : CGSize(width: 900, height: 900),
                manualScale: parent.manualScale
            )

            lastFitMode = parent.fitMode
            lastManualScale = parent.manualScale
            pdfView.scaleFactor = CGFloat(nextScale)

            if let anchorToRestore {
                restore(anchor: anchorToRestore)
            }
        }

        func restore(progress: ReaderProgress) {
            let anchor = PdfScrollAnchor(
                pageIndex: progress.pageIndex ?? 0,
                pageOffset: progress.pageOffset ?? 0,
                percent: progress.percent
            )
            restore(anchor: anchor)
        }

        private func handleResize() {
            if resizeAnchor == nil {
                resizeAnchor = stableAnchor ?? readCurrentAnchor()
            }

            resizeWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                let saved = self.resizeAnchor
                self.applyFitScale(preservingAnchor: false)
                if let saved {
                    self.restore(anchor: saved)
                }
                self.resizeAnchor = nil
                self.emitProgress()
            }
            resizeWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: item)
        }

        private func readCurrentAnchor() -> PdfScrollAnchor? {
            guard let pdfView,
                  let document = pdfView.document,
                  document.pageCount > 0,
                  let currentPage = pdfView.currentPage else {
                return nil
            }

            let pageIndex = document.index(for: currentPage)
            let (scrollOffset, maxScroll) = scrollMetrics(in: pdfView)
            let pageBounds = currentPage.bounds(for: .mediaBox)
            let topLeftInView = CGPoint(x: 0, y: pdfView.bounds.maxY)
            let pagePoint = pdfView.convert(topLeftInView, to: currentPage)
            let pageOffset = max(0, Double(pageBounds.maxY - pagePoint.y))
            let percent = maxScroll > 0
                ? max(0, min(1, scrollOffset / maxScroll))
                : (document.pageCount > 1 ? Double(pageIndex) / Double(document.pageCount - 1) : 0)

            return PdfScrollAnchor(pageIndex: pageIndex, pageOffset: pageOffset, percent: percent)
        }

        private func restore(anchor: PdfScrollAnchor) {
            guard let pdfView,
                  let document = pdfView.document,
                  document.pageCount > 0 else {
                return
            }

            let clampedIndex = max(0, min(document.pageCount - 1, anchor.pageIndex))
            guard let page = document.page(at: clampedIndex) else { return }
            let bounds = page.bounds(for: .mediaBox)
            let targetY = max(bounds.minY, bounds.maxY - CGFloat(anchor.pageOffset))
            let destination = PDFDestination(page: page, at: CGPoint(x: bounds.minX, y: targetY))
            pdfView.go(to: destination)
        }

        private func emitProgress() {
            guard let pdfView,
                  let document = pdfView.document,
                  document.pageCount > 0,
                  let anchor = readCurrentAnchor() else {
                return
            }

            stableAnchor = anchor
            let (scrollOffset, maxScroll) = scrollMetrics(in: pdfView)
            let progress = PdfFitCalculator.progress(
                pageIndex: anchor.pageIndex,
                pageCount: document.pageCount,
                pageOffset: anchor.pageOffset,
                scrollOffset: scrollOffset,
                maxScrollOffset: maxScroll
            )
            parent.onProgress(progress)
        }

        private func scrollMetrics(in pdfView: PDFView) -> (current: Double, max: Double) {
            guard let scrollView = pdfView.subviews.first(where: { $0 is NSScrollView }) as? NSScrollView,
                  let docView = scrollView.documentView else {
                return (0, 0)
            }
            let maxOffset = max(0, Double(docView.bounds.height - scrollView.contentView.bounds.height))
            let currentOffset = max(0, Double(scrollView.contentView.bounds.origin.y))
            return (currentOffset, maxOffset)
        }
    }
}
