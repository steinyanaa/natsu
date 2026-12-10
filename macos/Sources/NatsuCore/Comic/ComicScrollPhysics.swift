import Foundation

/// Native macOS trackpad scroll momentum, rubber-banding, pinch-to-zoom,
/// and snap-to-page physics state machine.
public struct ComicScrollPhysics: Equatable, Sendable {
    public var scrollTop: Double
    public var velocityY: Double
    public var manualScale: Double
    public var snapTargetY: Double?
    public var isInteracting: Bool

    /// Friction per 60 Hz frame (~0.95 feels consistent with AppKit NSScrollView momentum).
    public static let momentumDecayPer60Hz: Double = 0.945
    /// Minimum velocity (pt/s) below which momentum comes to rest.
    public static let stopVelocityThreshold: Double = 8.0
    /// Rubber-band elasticity coefficient matching macOS scroll views.
    public static let rubberBandCoefficient: Double = 0.55
    /// Spring stiffness for snap-to-page settling and overscroll bounce-back.
    public static let springStiffness: Double = 220.0
    /// Critical damping ratio for snap-to-page settling.
    public static let springDamping: Double = 28.0

    public init(
        scrollTop: Double = 0,
        velocityY: Double = 0,
        manualScale: Double = 1.0,
        snapTargetY: Double? = nil,
        isInteracting: Bool = false
    ) {
        self.scrollTop = scrollTop
        self.velocityY = velocityY
        self.manualScale = ComicLayoutSolver.clampManualScale(manualScale)
        self.snapTargetY = snapTargetY
        self.isInteracting = isInteracting
    }

    /// Standard iOS/macOS rubber-band formula for overscroll resistance.
    public static func rubberBand(offset: Double, dimension: Double) -> Double {
        let d = max(1.0, dimension)
        let absOffset = abs(offset)
        let banded = (1.0 - (1.0 / ((absOffset * rubberBandCoefficient / d) + 1.0))) * d
        return offset >= 0 ? banded : -banded
    }

    /// Applies an incremental scroll delta (from `NSEvent.scrollingDeltaY`),
    /// applying rubber-banding beyond `[0, maxScroll]` when `allowRubberBand` is true.
    public mutating func applyScrollDelta(
        deltaY: Double,
        dt: Double,
        maxScroll: Double,
        viewportHeight: Double,
        allowRubberBand: Bool = true
    ) {
        snapTargetY = nil
        let clampedMax = max(0, maxScroll)

        if allowRubberBand {
            var next = scrollTop + deltaY
            if next < 0 {
                let over = -next
                next = -Self.rubberBand(offset: over, dimension: viewportHeight)
            } else if next > clampedMax {
                let over = next - clampedMax
                next = clampedMax + Self.rubberBand(offset: over, dimension: viewportHeight)
            }
            scrollTop = next
        } else {
            scrollTop = max(0, min(clampedMax, scrollTop + deltaY))
        }

        if dt > 0.0001 {
            let instantVelocity = deltaY / dt
            velocityY = velocityY * 0.35 + instantVelocity * 0.65
        }
    }

    /// Applies a pinch-to-zoom magnification delta, clamping scale to `[0.45, 1.80]`
    /// and anchoring `scrollTop` around `focalYInViewport` so the artwork under the cursor stays fixed.
    @discardableResult
    public mutating func applyPinchMagnification(
        magnificationDelta: Double,
        focalYInViewport: Double,
        maxScrollAfterZoom: Double? = nil
    ) -> Double {
        let oldScale = manualScale
        let targetScale = ComicLayoutSolver.clampManualScale(oldScale * (1.0 + magnificationDelta))
        guard abs(targetScale - oldScale) > 0.0001 else {
            return manualScale
        }
        let ratio = targetScale / oldScale
        let docFocalY = scrollTop + focalYInViewport
        var nextScroll = docFocalY * ratio - focalYInViewport
        if let maxScrollAfterZoom {
            nextScroll = max(0, min(max(0, maxScrollAfterZoom), nextScroll))
        } else {
            nextScroll = max(0, nextScroll)
        }
        manualScale = targetScale
        scrollTop = nextScroll
        snapTargetY = nil
        return manualScale
    }

    /// Schedules a snap-to-page target when the user releases scroll/trackpad gesture.
    /// Matches `ComicPane.tsx:L63`: disabled for `.webtoon` and `.manual` fit.
    public mutating func scheduleSnapIfNeeded(
        snapEnabled: Bool,
        layout: ComicLayout,
        fit: ComicFitMode,
        offsets: [Double],
        topPad: Double,
        maxScroll: Double
    ) {
        guard snapEnabled, layout != .webtoon, fit != .manual, offsets.count > 1 else {
            snapTargetY = nil
            return
        }

        // Project slightly ahead using current momentum to feel responsive to flicks.
        let projectedY = scrollTop + velocityY * 0.14
        let spreadIndex = ComicLayoutSolver.anchorSpread(offsets: offsets, scrollTop: projectedY - topPad)
        let candidateA = topPad + offsets[spreadIndex]
        let nextIndex = min(offsets.count - 2, spreadIndex + 1)
        let candidateB = topPad + offsets[nextIndex]

        let nearest = abs(projectedY - candidateB) < abs(projectedY - candidateA) ? candidateB : candidateA
        snapTargetY = max(0, min(max(0, maxScroll), nearest))
    }

    /// Advances momentum, rubber-band spring-back, and snap-to-page animation by `dt` seconds.
    /// Returns `true` if the view is still animating and needs another frame.
    @discardableResult
    public mutating func step(dt: Double, maxScroll: Double) -> Bool {
        guard dt > 0, dt.isFinite else { return false }
        let clampedDt = min(dt, 1.0 / 20.0)
        let clampedMax = max(0, maxScroll)

        if isInteracting {
            return false
        }

        // 1. Overscroll rubber-band bounce-back
        if scrollTop < 0 || scrollTop > clampedMax {
            let target = scrollTop < 0 ? 0.0 : clampedMax
            let displacement = scrollTop - target
            let accel = -Self.springStiffness * displacement - Self.springDamping * velocityY
            velocityY += accel * clampedDt
            scrollTop += velocityY * clampedDt

            if abs(scrollTop - target) < 0.25 && abs(velocityY) < Self.stopVelocityThreshold {
                scrollTop = target
                velocityY = 0
                return false
            }
            return true
        }

        // 2. Snap-to-page spring settling
        if let target = snapTargetY {
            let clampedTarget = max(0, min(clampedMax, target))
            let displacement = scrollTop - clampedTarget
            let accel = -Self.springStiffness * displacement - Self.springDamping * velocityY
            velocityY += accel * clampedDt
            scrollTop += velocityY * clampedDt

            if abs(scrollTop - clampedTarget) < 0.25 && abs(velocityY) < Self.stopVelocityThreshold {
                scrollTop = clampedTarget
                velocityY = 0
                snapTargetY = nil
                return false
            }
            return true
        }

        // 3. Free inertial momentum decay
        if abs(velocityY) >= Self.stopVelocityThreshold {
            scrollTop += velocityY * clampedDt
            let decay = pow(Self.momentumDecayPer60Hz, clampedDt * 60.0)
            velocityY *= decay

            if scrollTop < 0 {
                scrollTop = 0
                velocityY = 0
                return false
            } else if scrollTop > clampedMax {
                scrollTop = clampedMax
                velocityY = 0
                return false
            }

            if abs(velocityY) < Self.stopVelocityThreshold {
                velocityY = 0
                return false
            }
            return true
        }

        velocityY = 0
        return false
    }
}
