import Foundation
import SwiftUI

/// Platform-independent sRGB color value supporting deterministic WCAG 2.1
/// contrast calculations and SwiftUI `Color` bridging.
public struct RGBAColor: Equatable, Hashable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = min(max(red, 0.0), 1.0)
        self.green = min(max(green, 0.0), 1.0)
        self.blue = min(max(blue, 0.0), 1.0)
        self.alpha = min(max(alpha, 0.0), 1.0)
    }

    /// Initializes from a 6-digit hex string such as `"#FFB86E"` or `"0F131D"`.
    public init(hex: String, alpha: Double = 1.0) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            self.init(red: 0, green: 0, blue: 0, alpha: alpha)
            return
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }

    /// Returns a copy with a different alpha channel.
    public func withAlpha(_ newAlpha: Double) -> RGBAColor {
        RGBAColor(red: red, green: green, blue: blue, alpha: newAlpha)
    }

    /// Bridges to a SwiftUI `Color` in the sRGB color space.
    public var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    /// Uppercase `#RRGGBB` string representation.
    public var hexString: String {
        let r = Int((red * 255.0).rounded())
        let g = Int((green * 255.0).rounded())
        let b = Int((blue * 255.0).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    /// Alpha-composites `self` over an opaque `background` color.
    public func composited(over background: RGBAColor) -> RGBAColor {
        let a = alpha
        return RGBAColor(
            red: red * a + background.red * (1.0 - a),
            green: green * a + background.green * (1.0 - a),
            blue: blue * a + background.blue * (1.0 - a),
            alpha: 1.0
        )
    }

    /// Linearly blends `self` toward `other` by `amount` in `0...1`.
    public func blended(with other: RGBAColor, amount: Double) -> RGBAColor {
        let t = min(max(amount, 0.0), 1.0)
        return RGBAColor(
            red: red + (other.red - red) * t,
            green: green + (other.green - green) * t,
            blue: blue + (other.blue - blue) * t,
            alpha: alpha + (other.alpha - alpha) * t
        )
    }

    /// WCAG 2.1 relative luminance in `[0, 1]`.
    public var relativeLuminance: Double {
        func linearize(_ channel: Double) -> Double {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(red) + 0.7152 * linearize(green) + 0.0722 * linearize(blue)
    }

    /// WCAG 2.1 contrast ratio against `background` in `[1, 21]`.
    public func contrastRatio(against background: RGBAColor) -> Double {
        let fg = alpha < 1.0 ? composited(over: background) : self
        let l1 = max(fg.relativeLuminance, background.relativeLuminance)
        let l2 = min(fg.relativeLuminance, background.relativeLuminance)
        return (l1 + 0.05) / (l2 + 0.05)
    }

    /// Returns `true` when the contrast ratio meets WCAG 2.1 AA for normal text (`>= 4.5:1`).
    public func passesWCAGAA(against background: RGBAColor) -> Bool {
        contrastRatio(against: background) >= 4.5
    }

    /// Returns `true` when the contrast ratio meets WCAG 2.1 AAA for normal text (`>= 7.0:1`).
    public func passesWCAGAAA(against background: RGBAColor) -> Bool {
        contrastRatio(against: background) >= 7.0
    }
}

/// Complete semantic color token set replacing the legacy 7-token web theme output.
/// Guarantees zero undefined tokens or opaque fallback dialogs in both light and dark modes.
public struct NatsuColorTokens: Equatable, Sendable {
    public let isDark: Bool
    public let canvasBackground: RGBAColor
    public let paperSurface: RGBAColor
    public let primaryInk: RGBAColor
    public let mutedInk: RGBAColor
    public let accent: RGBAColor
    public let onAccent: RGBAColor
    public let secondaryTint: RGBAColor
    public let tertiaryWarm: RGBAColor
    public let hairlineSeparator: RGBAColor
    public let outline: RGBAColor
    public let elevatedOverlay: RGBAColor
    public let elevatedOverlayHigh: RGBAColor
    public let elevatedOverlayHighest: RGBAColor
    public let surfaceContainerLowest: RGBAColor
    public let secondaryContainer: RGBAColor
    public let inverseSurface: RGBAColor
    public let inverseOnSurface: RGBAColor
    public let error: RGBAColor

    public init(
        isDark: Bool,
        canvasBackground: RGBAColor,
        paperSurface: RGBAColor,
        primaryInk: RGBAColor,
        mutedInk: RGBAColor,
        accent: RGBAColor,
        onAccent: RGBAColor,
        secondaryTint: RGBAColor,
        tertiaryWarm: RGBAColor,
        hairlineSeparator: RGBAColor,
        outline: RGBAColor,
        elevatedOverlay: RGBAColor,
        elevatedOverlayHigh: RGBAColor,
        elevatedOverlayHighest: RGBAColor,
        surfaceContainerLowest: RGBAColor,
        secondaryContainer: RGBAColor,
        inverseSurface: RGBAColor,
        inverseOnSurface: RGBAColor,
        error: RGBAColor
    ) {
        self.isDark = isDark
        self.canvasBackground = canvasBackground
        self.paperSurface = paperSurface
        self.primaryInk = primaryInk
        self.mutedInk = mutedInk
        self.accent = accent
        self.onAccent = onAccent
        self.secondaryTint = secondaryTint
        self.tertiaryWarm = tertiaryWarm
        self.hairlineSeparator = hairlineSeparator
        self.outline = outline
        self.elevatedOverlay = elevatedOverlay
        self.elevatedOverlayHigh = elevatedOverlayHigh
        self.elevatedOverlayHighest = elevatedOverlayHighest
        self.surfaceContainerLowest = surfaceContainerLowest
        self.secondaryContainer = secondaryContainer
        self.inverseSurface = inverseSurface
        self.inverseOnSurface = inverseOnSurface
        self.error = error
    }

    /// Returns a high-contrast variant for `accessibilityIncreaseContrast` / `.increased` contrast,
    /// raising ink and border separation to meet WCAG AAA where feasible and at least WCAG AA everywhere.
    public func withIncreasedContrast() -> NatsuColorTokens {
        let boostedPrimaryInk = isDark ? RGBAColor(hex: "#FFFFFF") : RGBAColor(hex: "#091016")
        let boostedMutedInk = isDark
            ? mutedInk.blended(with: RGBAColor(hex: "#FFFFFF"), amount: 0.45)
            : mutedInk.blended(with: RGBAColor(hex: "#091016"), amount: 0.45)
        let boostedHairline = isDark
            ? hairlineSeparator.blended(with: RGBAColor(hex: "#FFFFFF"), amount: 0.35)
            : hairlineSeparator.blended(with: RGBAColor(hex: "#091016"), amount: 0.38)
        let boostedOutline = isDark
            ? outline.blended(with: RGBAColor(hex: "#FFFFFF"), amount: 0.30)
            : outline.blended(with: RGBAColor(hex: "#091016"), amount: 0.32)
        let boostedAccent = isDark
            ? accent.blended(with: RGBAColor(hex: "#FFFFFF"), amount: 0.22)
            : accent.blended(with: RGBAColor(hex: "#000000"), amount: 0.24)
        let boostedOnAccent = isDark ? RGBAColor(hex: "#050A0E") : RGBAColor(hex: "#FFFFFF")

        return NatsuColorTokens(
            isDark: isDark,
            canvasBackground: canvasBackground,
            paperSurface: paperSurface,
            primaryInk: boostedPrimaryInk,
            mutedInk: boostedMutedInk,
            accent: boostedAccent,
            onAccent: boostedOnAccent,
            secondaryTint: secondaryTint,
            tertiaryWarm: tertiaryWarm,
            hairlineSeparator: boostedHairline,
            outline: boostedOutline,
            elevatedOverlay: elevatedOverlay,
            elevatedOverlayHigh: elevatedOverlayHigh,
            elevatedOverlayHighest: elevatedOverlayHighest,
            surfaceContainerLowest: surfaceContainerLowest,
            secondaryContainer: secondaryContainer,
            inverseSurface: inverseSurface,
            inverseOnSurface: inverseOnSurface,
            error: error
        )
    }

    /// Applies a pre-clamped cover tint to the accent and elevated overlay fills while
    /// preserving WCAG AA legibility on every glass tier.
    public func applyingCoverTint(_ tint: ClampedCoverTint) -> NatsuColorTokens {
        let blend = tint.tintOpacity
        return NatsuColorTokens(
            isDark: isDark,
            canvasBackground: canvasBackground,
            paperSurface: paperSurface,
            primaryInk: primaryInk,
            mutedInk: mutedInk,
            accent: tint.accentColor,
            onAccent: tint.onAccentColor,
            secondaryTint: secondaryTint,
            tertiaryWarm: tertiaryWarm,
            hairlineSeparator: hairlineSeparator.blended(with: tint.glassTintColor, amount: min(0.25, blend * 1.5)),
            outline: outline,
            elevatedOverlay: elevatedOverlay.blended(with: tint.glassTintColor, amount: blend * 0.5),
            elevatedOverlayHigh: elevatedOverlayHigh.blended(with: tint.glassTintColor, amount: blend * 0.45),
            elevatedOverlayHighest: elevatedOverlayHighest.blended(with: tint.glassTintColor, amount: blend * 0.4),
            surfaceContainerLowest: surfaceContainerLowest,
            secondaryContainer: secondaryContainer.blended(with: tint.glassTintColor, amount: blend * 0.5),
            inverseSurface: inverseSurface,
            inverseOnSurface: inverseOnSurface,
            error: error
        )
    }
}
