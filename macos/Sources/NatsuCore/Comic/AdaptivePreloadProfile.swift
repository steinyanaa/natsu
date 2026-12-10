import Foundation

/// Adaptive preload parameters for the comic and PDF lazy pipelines.
/// Mirrors `src/reader/adaptivePreload.ts:L3-L10`.
public struct AdaptivePreloadProfile: Equatable, Hashable, Sendable {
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

/// Timestamped scroll offset sample for velocity estimation.
/// Mirrors `src/reader/adaptivePreload.ts:L12-L15`.
public struct ScrollVelocitySample: Equatable, Sendable {
    public let position: Double
    /// Timestamp in milliseconds.
    public let atMs: Double

    public init(position: Double, atMs: Double) {
        self.position = position
        self.atMs = atMs
    }
}

/// Velocity-aware preload profile resolver matching `src/reader/adaptivePreload.ts:L17-L127`.
public enum AdaptivePreloadEngine {
    /// Scroll velocity threshold (pt/s or px/s) above which fast-scroll windows engage.
    public static let fastScrollVelocityThreshold: Double = 1800

    public static func resolveAdaptivePreloadProfile(
        velocityPxPerSec: Double,
        intensity: ReaderPreloadIntensity = .balanced
    ) -> AdaptivePreloadProfile {
        let velocity = velocityPxPerSec.isFinite ? abs(velocityPxPerSec) : 0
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
        guard elapsedMs.isFinite, elapsedMs > 0 else { return 0 }
        return (abs(nextPosition - previousPosition) / elapsedMs) * 1000.0
    }

    public static func nextScrollVelocitySample(
        previous: ScrollVelocitySample?,
        current: ScrollVelocitySample
    ) -> (sample: ScrollVelocitySample, velocityPxPerSec: Double) {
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

    public static func profilesEqual(_ a: AdaptivePreloadProfile, _ b: AdaptivePreloadProfile) -> Bool {
        a == b
    }
}
