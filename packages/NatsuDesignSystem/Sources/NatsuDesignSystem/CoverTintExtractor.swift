import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

/// A legibility-safe cover tint derived from book cover artwork.
public struct ClampedCoverTint: Equatable, Sendable {
    /// Subtle tint color applied to Liquid Glass chrome.
    public let glassTintColor: RGBAColor
    /// Contrast-checked accent color for active states and scrubber handles.
    public let accentColor: RGBAColor
    /// Foreground color guaranteed to meet WCAG AA contrast on `accentColor`.
    public let onAccentColor: RGBAColor
    /// Capped opacity applied to the glass surface wash (always `<= maxTintOpacity`).
    public let tintOpacity: Double
    /// Clamped saturation value after normalization.
    public let clampedSaturation: Double

    public init(
        glassTintColor: RGBAColor,
        accentColor: RGBAColor,
        onAccentColor: RGBAColor,
        tintOpacity: Double,
        clampedSaturation: Double
    ) {
        self.glassTintColor = glassTintColor
        self.accentColor = accentColor
        self.onAccentColor = onAccentColor
        self.tintOpacity = tintOpacity
        self.clampedSaturation = clampedSaturation
    }
}

/// Native Core Image cover tint extractor using `CIAreaAverage` and saturation/opacity clamping
/// to replace the web Material Utilities `extractSeedFromImage` helper.
public struct CoverTintExtractor: Sendable {
    /// Maximum saturation permitted for glass tint washes so neon covers never overpower chrome.
    public static let maxGlassSaturation: Double = 0.42
    /// Maximum tint opacity permitted on dark glass chrome.
    public static let maxDarkTintOpacity: Double = 0.14
    /// Maximum tint opacity permitted on light glass chrome.
    public static let maxLightTintOpacity: Double = 0.10

    private let context: CIContext

    public init(context: CIContext = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])) {
        self.context = context
    }

    /// Extracts a clamped, legibility-safe cover tint from a `CGImage` using `CIAreaAverage`.
    public func extractTint(
        from cgImage: CGImage,
        appearance: NatsuAppearance
    ) -> ClampedCoverTint? {
        let ciImage = CIImage(cgImage: cgImage)
        return extractTint(from: ciImage, appearance: appearance)
    }

    /// Extracts a clamped, legibility-safe cover tint from a `CIImage` using `CIAreaAverage`.
    public func extractTint(
        from ciImage: CIImage,
        appearance: NatsuAppearance
    ) -> ClampedCoverTint? {
        guard !ciImage.extent.isEmpty else { return nil }

        let filter = CIFilter.areaAverage()
        filter.inputImage = ciImage
        filter.extent = ciImage.extent

        guard let outputImage = filter.outputImage else { return nil }

        var bitmap = [UInt8](repeating: 0, count: 4)
        context.render(
            outputImage,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        )

        let raw = RGBAColor(
            red: Double(bitmap[0]) / 255.0,
            green: Double(bitmap[1]) / 255.0,
            blue: Double(bitmap[2]) / 255.0,
            alpha: 1.0
        )
        return Self.clampCoverTint(raw, appearance: appearance)
    }

    /// Pure, deterministic clamping pipeline that normalizes any raw cover RGB color into
    /// a subtle glass tint and WCAG AA-compliant accent/onAccent pairing.
    public static func clampCoverTint(
        _ rawColor: RGBAColor,
        appearance: NatsuAppearance
    ) -> ClampedCoverTint {
        let (h, s, b) = rgbToHSB(r: rawColor.red, g: rawColor.green, b: rawColor.blue)

        // Clamp saturation for glass chrome wash and keep brightness within a calm, legible band.
        let clampedGlassSat = min(max(s, 0.14), maxGlassSaturation)
        let glassBrightness = appearance.isDark
            ? min(max(b, 0.56), 0.78)
            : min(max(b, 0.36), 0.58)
        let glassTint = hsbToRGB(h: h, s: clampedGlassSat, b: glassBrightness)

        // Derive an accent color with guaranteed WCAG AA contrast on elevated overlays.
        let accentSat = min(max(s, 0.28), 0.62)
        let referenceOverlay = appearance.isDark
            ? RGBAColor(hex: "#313540")
            : RGBAColor(hex: "#D8C8B6")

        var accentBrightness = appearance.isDark ? 0.86 : 0.40
        var adjustedSat = accentSat
        var accent = hsbToRGB(h: h, s: adjustedSat, b: accentBrightness)

        // Iteratively adjust brightness (and gently relax saturation if needed) until WCAG AA >= 5.2:1 on worst-case overlay.
        for _ in 0..<24 {
            if accent.contrastRatio(against: referenceOverlay) >= 5.2 {
                break
            }
            if appearance.isDark {
                accentBrightness = min(1.0, accentBrightness + 0.04)
                if accentBrightness >= 0.96 {
                    adjustedSat = max(0.14, adjustedSat - 0.06)
                }
                accent = hsbToRGB(h: h, s: adjustedSat, b: accentBrightness)
            } else {
                accentBrightness = max(0.12, accentBrightness - 0.03)
                accent = hsbToRGB(h: h, s: adjustedSat, b: accentBrightness)
            }
        }

        // Choose dark or light foreground on the accent badge based on higher WCAG contrast.
        let darkOnAccent = RGBAColor(hex: "#14100C")
        let lightOnAccent = RGBAColor(hex: "#FFFFFF")
        let onAccent = darkOnAccent.contrastRatio(against: accent) >= lightOnAccent.contrastRatio(against: accent)
            ? darkOnAccent
            : lightOnAccent

        let maxOpacity = appearance.isDark ? maxDarkTintOpacity : maxLightTintOpacity
        // Scale opacity gently with source saturation, never exceeding the tier guardrail.
        let tintOpacity = min(maxOpacity, max(0.05, clampedGlassSat * maxOpacity / maxGlassSaturation))

        return ClampedCoverTint(
            glassTintColor: glassTint,
            accentColor: accent,
            onAccentColor: onAccent,
            tintOpacity: tintOpacity,
            clampedSaturation: clampedGlassSat
        )
    }

    private static func rgbToHSB(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC

        var hue: Double = 0
        if delta > 0.00001 {
            if maxC == r {
                hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0)
            } else if maxC == g {
                hue = ((b - r) / delta) + 2.0
            } else {
                hue = ((r - g) / delta) + 4.0
            }
            hue /= 6.0
            if hue < 0 { hue += 1.0 }
        }

        let saturation = maxC <= 0.00001 ? 0 : delta / maxC
        return (hue, saturation, maxC)
    }

    private static func hsbToRGB(h: Double, s: Double, b: Double) -> RGBAColor {
        let sector = floor(h * 6.0)
        let f = h * 6.0 - sector
        let p = b * (1.0 - s)
        let q = b * (1.0 - f * s)
        let t = b * (1.0 - (1.0 - f) * s)

        switch Int(sector) % 6 {
        case 0: return RGBAColor(red: b, green: t, blue: p)
        case 1: return RGBAColor(red: q, green: b, blue: p)
        case 2: return RGBAColor(red: p, green: b, blue: t)
        case 3: return RGBAColor(red: p, green: q, blue: b)
        case 4: return RGBAColor(red: t, green: p, blue: b)
        default: return RGBAColor(red: b, green: p, blue: q)
        }
    }
}
