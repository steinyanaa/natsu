import Foundation

/// Inputs to `ComicLoadWindowPlanner.planComicWindow`.
/// Mirrors `src/reader/comicLoadWindow.ts:L10-L27`.
public struct ComicWindowParams: Equatable, Sendable {
    public let spreads: [[Int]]
    public let currentSpread: Int
    public let prioritizedSpread: Int?
    public let visibleStart: Int
    public let visibleEnd: Int
    public let preloadWindow: Int
    public let retainPages: Int
    public let extracted: Set<Int>

    public init(
        spreads: [[Int]],
        currentSpread: Int,
        prioritizedSpread: Int? = nil,
        visibleStart: Int,
        visibleEnd: Int,
        preloadWindow: Int,
        retainPages: Int,
        extracted: Set<Int>
    ) {
        self.spreads = spreads
        self.currentSpread = currentSpread
        self.prioritizedSpread = prioritizedSpread
        self.visibleStart = visibleStart
        self.visibleEnd = visibleEnd
        self.preloadWindow = preloadWindow
        self.retainPages = retainPages
        self.extracted = extracted
    }
}

/// Output of `ComicLoadWindowPlanner.planComicWindow`.
/// Mirrors `src/reader/comicLoadWindow.ts:L29-L34`.
public struct ComicWindowPlan: Equatable, Sendable {
    /// Page indices to extract, ordered by priority (prioritized, visible, then nearest).
    public let extract: [Int]
    /// Page indices to release/evict, sorted ascending.
    public let release: [Int]

    public init(extract: [Int], release: [Int]) {
        self.extract = extract
        self.release = release
    }
}

/// Inputs to `ComicLoadWindowPlanner.selectComicExtractionBatch`.
/// Mirrors `src/reader/comicLoadWindow.ts:L90-L101`.
public struct ComicExtractionBatchParams: Equatable, Sendable {
    public let extract: [Int]
    public let requested: Set<Int>
    public let inFlightCount: Int
    public let maxExtractPerTick: Int
    public let skipped: Set<Int>

    public init(
        extract: [Int],
        requested: Set<Int>,
        inFlightCount: Int,
        maxExtractPerTick: Int,
        skipped: Set<Int> = []
    ) {
        self.extract = extract
        self.requested = requested
        self.inFlightCount = inFlightCount
        self.maxExtractPerTick = maxExtractPerTick
        self.skipped = skipped
    }
}

/// Output of `ComicLoadWindowPlanner.selectComicExtractionBatch`.
/// Mirrors `src/reader/comicLoadWindow.ts:L103-L108`.
public struct ComicExtractionBatch: Equatable, Sendable {
    public let batch: [Int]
    public let hasMore: Bool

    public init(batch: [Int], hasMore: Bool) {
        self.batch = batch
        self.hasMore = hasMore
    }
}

/// Pure windowing and batch-throttling planner for lazy comic page extraction and eviction.
/// Exact port of `src/reader/comicLoadWindow.ts:L36-L136`.
public enum ComicLoadWindowPlanner {
    public static func planComicWindow(_ params: ComicWindowParams) -> ComicWindowPlan {
        let spreadCount = params.spreads.count
        guard spreadCount > 0 else {
            return ComicWindowPlan(extract: [], release: [])
        }

        func clampSpread(_ index: Int) -> Int {
            max(0, min(spreadCount - 1, index))
        }

        let currentPage = params.spreads[clampSpread(params.currentSpread)].first ?? 0

        var wanted = Set<Int>()
        var ordered: [Int] = []

        func want(_ spreadIndex: Int) {
            guard spreadIndex >= 0, spreadIndex < spreadCount else { return }
            for page in params.spreads[spreadIndex] {
                if wanted.insert(page).inserted {
                    ordered.append(page)
                }
            }
        }

        let vStart = clampSpread(params.visibleStart)
        let vEnd = clampSpread(params.visibleEnd)

        if let prioritized = params.prioritizedSpread {
            want(clampSpread(prioritized))
        }
        if vStart <= vEnd {
            for s in vStart...vEnd {
                want(s)
            }
        }

        let center = clampSpread(params.currentSpread)
        if params.preloadWindow >= 1 {
            for distance in 1...params.preloadWindow {
                want(center + distance)
                want(center - distance)
            }
        }

        let extract = ordered.filter { !params.extracted.contains($0) }

        var release: [Int] = []
        for page in params.extracted {
            if wanted.contains(page) { continue }
            if abs(page - currentPage) > params.retainPages {
                release.append(page)
            }
        }
        release.sort()

        return ComicWindowPlan(extract: extract, release: release)
    }

    public static func selectComicExtractionBatch(
        _ params: ComicExtractionBatchParams
    ) -> ComicExtractionBatch {
        let cap = max(1, params.maxExtractPerTick)
        let inFlight = max(0, params.inFlightCount)
        let available = max(0, cap - inFlight)

        var batch: [Int] = []
        var hasMore = false

        for index in params.extract {
            if params.requested.contains(index) || params.skipped.contains(index) {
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
