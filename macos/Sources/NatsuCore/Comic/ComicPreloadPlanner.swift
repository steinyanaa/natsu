import Foundation

/// Velocity-adaptive preload & texture retention budget.
/// Exact parity with `AdaptivePreloadProfile` in `src/reader/adaptivePreload.ts:L3-L84`.
public struct AdaptivePreloadProfile: Equatable, Sendable {
    public let renderWindow: Int
    public let preloadWindow: Int
    public let retainPages: Int
    public let maxExtractPerTick: Int
    public let pdfRenderWindow: Int
    public let pdfConcurrency: Int

    public init(
        renderWindow: Int,
        preloadWindow: Int,
        retainPages: Int,
        maxExtractPerTick: Int,
        pdfRenderWindow: Int,
        pdfConcurrency: Int
    ) {
        self.renderWindow = renderWindow
        self.preloadWindow = preloadWindow
        self.retainPages = retainPages
        self.maxExtractPerTick = maxExtractPerTick
        self.pdfRenderWindow = pdfRenderWindow
        self.pdfConcurrency = pdfConcurrency
    }
}

public struct ScrollVelocitySample: Equatable, Sendable {
    public let position: Double
    public let atMs: Double

    public init(position: Double, atMs: Double) {
        self.position = position
        self.atMs = atMs
    }
}

public struct ComicWindowPlan: Equatable, Sendable {
    /// Page indices to extract/upload next, ordered by priority (visible first, then expanding ring).
    public let extract: [Int]
    /// Page indices whose textures/buffers should be evicted immediately.
    public let release: [Int]

    public init(extract: [Int], release: [Int]) {
        self.extract = extract
        self.release = release
    }
}

public struct ComicExtractionBatch: Equatable, Sendable {
    /// Page indices to schedule right now without exceeding `maxExtractPerTick`.
    public let batch: [Int]
    /// Whether additional eligible pages remain once in-flight slots free up.
    public let hasMore: Bool

    public init(batch: [Int], hasMore: Bool) {
        self.batch = batch
        self.hasMore = hasMore
    }
}

/// Velocity-adaptive preload profile resolver and comic page window planner.
/// Exact parity with `src/reader/adaptivePreload.ts:L17-L127` and
/// `src/reader/comicLoadWindow.ts:L36-L136`.
public enum ComicPreloadPlanner {
    /// Velocity threshold (points/sec) above which fast-scroll budgets activate.
    public static let fastScrollVelocityThreshold: Double = 1800.0

    public static func resolveAdaptivePreloadProfile(
        velocityPtPerSec: Double,
        intensity: ReaderPreloadIntensity = .balanced
    ) -> AdaptivePreloadProfile {
        let velocity = velocityPtPerSec.isFinite ? abs(velocityPtPerSec) : 0
        let fast = velocity >= fastScrollVelocityThreshold

        switch intensity {
        case .low:
            return fast
                ? AdaptivePreloadProfile(
                    renderWindow: 4,
                    preloadWindow: 6,
                    retainPages: 22,
                    maxExtractPerTick: 8,
                    pdfRenderWindow: 4,
                    pdfConcurrency: 2
                )
                : AdaptivePreloadProfile(
                    renderWindow: 3,
                    preloadWindow: 4,
                    retainPages: 18,
                    maxExtractPerTick: 6,
                    pdfRenderWindow: 3,
                    pdfConcurrency: 2
                )

        case .high:
            return fast
                ? AdaptivePreloadProfile(
                    renderWindow: 8,
                    preloadWindow: 14,
                    retainPages: 48,
                    maxExtractPerTick: 16,
                    pdfRenderWindow: 8,
                    pdfConcurrency: 3
                )
                : AdaptivePreloadProfile(
                    renderWindow: 5,
                    preloadWindow: 9,
                    retainPages: 32,
                    maxExtractPerTick: 10,
                    pdfRenderWindow: 5,
                    pdfConcurrency: 2
                )

        case .balanced:
            return fast
                ? AdaptivePreloadProfile(
                    renderWindow: 6,
                    preloadWindow: 10,
                    retainPages: 36,
                    maxExtractPerTick: 12,
                    pdfRenderWindow: 6,
                    pdfConcurrency: 2
                )
                : AdaptivePreloadProfile(
                    renderWindow: 4,
                    preloadWindow: 6,
                    retainPages: 24,
                    maxExtractPerTick: 8,
                    pdfRenderWindow: 4,
                    pdfConcurrency: 2
                )
        }
    }

    public static func measureScrollVelocity(
        previousPosition: Double,
        nextPosition: Double,
        elapsedMs: Double
    ) -> Double {
        guard elapsedMs.isFinite, elapsedMs > 0 else {
            return 0
        }
        return (abs(nextPosition - previousPosition) / elapsedMs) * 1000.0
    }

    public static func nextScrollVelocitySample(
        previous: ScrollVelocitySample?,
        current: ScrollVelocitySample
    ) -> (sample: ScrollVelocitySample, velocityPtPerSec: Double) {
        guard let previous else {
            return (current, 0)
        }
        let velocity = measureScrollVelocity(
            previousPosition: previous.position,
            nextPosition: current.position,
            elapsedMs: current.atMs - previous.atMs
        )
        return (current, velocity)
    }

    /// Computes which pages to decode/upload next and which textures to evict.
    /// Exact parity with `planComicWindow` in `src/reader/comicLoadWindow.ts:L36-L88`.
    public static func planComicWindow(
        spreads: [[Int]],
        currentSpread: Int,
        prioritizedSpread: Int? = nil,
        visibleStart: Int,
        visibleEnd: Int,
        preloadWindow: Int,
        retainPages: Int,
        extracted: Set<Int>
    ) -> ComicWindowPlan {
        let spreadCount = spreads.count
        guard spreadCount > 0 else {
            return ComicWindowPlan(extract: [], release: [])
        }

        func clampSpread(_ index: Int) -> Int {
            max(0, min(spreadCount - 1, index))
        }

        let center = clampSpread(currentSpread)
        let currentPage = spreads[center].first ?? 0

        var wanted: Set<Int> = []
        var ordered: [Int] = []

        func want(_ spreadIndex: Int) {
            guard spreadIndex >= 0, spreadIndex < spreadCount else { return }
            for page in spreads[spreadIndex] {
                if wanted.insert(page).inserted {
                    ordered.append(page)
                }
            }
        }

        let vStart = clampSpread(visibleStart)
        let vEnd = clampSpread(visibleEnd)

        if let prioritizedSpread {
            want(clampSpread(prioritizedSpread))
        }
        if vStart <= vEnd {
            for s in vStart...vEnd {
                want(s)
            }
        }

        if preloadWindow > 0 {
            for distance in 1...preloadWindow {
                want(center + distance)
                want(center - distance)
            }
        }

        let extract = ordered.filter { !extracted.contains($0) }

        var release: [Int] = []
        for page in extracted {
            if wanted.contains(page) { continue }
            if abs(page - currentPage) > retainPages {
                release.append(page)
            }
        }
        release.sort()

        return ComicWindowPlan(extract: extract, release: release)
    }

    /// Caps concurrent extractions per tick while preserving priority order.
    /// Exact parity with `selectComicExtractionBatch` in `src/reader/comicLoadWindow.ts:L110-L136`.
    public static func selectComicExtractionBatch(
        extract: [Int],
        requested: Set<Int>,
        inFlightCount: Int,
        maxExtractPerTick: Int,
        skipped: Set<Int> = []
    ) -> ComicExtractionBatch {
        let cap = max(1, maxExtractPerTick)
        let inFlight = max(0, inFlightCount)
        let available = max(0, cap - inFlight)

        var batch: [Int] = []
        batch.reserveCapacity(available)
        var hasMore = false

        for index in extract {
            if requested.contains(index) || skipped.contains(index) {
                continue
            }
            if batch.count < available {
                batch.append(index)
            } else {
                hasMore = true
                break
            }
        }

        return ComicExtractionBatch(batch: batch, hasMore: hasMore)
    }
}
