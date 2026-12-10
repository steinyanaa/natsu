import Foundation

/// Velocity-adaptive preload & retention profile for the comic reader.
/// Mirrors `src/reader/adaptivePreload.ts:L3-L127`.
public struct AdaptivePreloadProfile: Equatable, Sendable {
    /// Scroll velocity threshold (pt/s) above which the fast-scroll profile activates.
    public static let fastScrollThresholdPtPerSec: Double = 1800.0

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
    /// Timestamp in milliseconds (e.g. monotonic clock ms).
    public let atMs: Double

    public init(position: Double, atMs: Double) {
        self.position = position
        self.atMs = atMs
    }
}

/// Pure scroll-velocity sampler and adaptive profile resolver.
/// Mirrors `src/reader/adaptivePreload.ts:L17-L127`.
public enum AdaptivePreloadEngine {
    /// Selects normal or fast-scroll preload parameters across `low`, `balanced`, and `high`
    /// intensity levels, switching at `1800 pt/s`.
    public static func resolveAdaptivePreloadProfile(
        velocityPtPerSec: Double,
        intensity: ReaderPreloadIntensity = .balanced
    ) -> AdaptivePreloadProfile {
        let velocity = velocityPtPerSec.isFinite ? abs(velocityPtPerSec) : 0
        let fast = velocity >= AdaptivePreloadProfile.fastScrollThresholdPtPerSec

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

    /// Computes absolute scroll velocity in points per second.
    /// Mirrors `measureScrollVelocity` in `src/reader/adaptivePreload.ts:L86-L95`.
    public static func measureScrollVelocity(
        previousPosition: Double,
        nextPosition: Double,
        elapsedMs: Double
    ) -> Double {
        guard elapsedMs.isFinite, elapsedMs > 0 else { return 0 }
        return (abs(nextPosition - previousPosition) / elapsedMs) * 1000.0
    }

    /// Advances a velocity sample pair and returns the measured velocity in pt/s.
    /// Mirrors `nextScrollVelocitySample` in `src/reader/adaptivePreload.ts:L97-L113`.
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

    public static func adaptivePreloadProfilesEqual(
        _ a: AdaptivePreloadProfile,
        _ b: AdaptivePreloadProfile
    ) -> Bool {
        a == b
    }
}
