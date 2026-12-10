import SwiftUI

/// Four semantic Liquid Glass elevation tiers used across all Natsu chrome,
/// floating controls, inspector sheets, and modal dialogs.
public enum GlassElevationTier: String, CaseIterable, Sendable, Hashable {
    /// Tier 1: Persistent navigation chrome (navigation sidebar / side rail).
    case navigationChrome
    /// Tier 2: Floating reader chrome (reader toolbar, bottom scrubber, selection menu, TTS bar, batch bar).
    case floatingToolbar
    /// Tier 3: Detached sheets and popovers (Table of Contents drawer, Appearance popover, tag dropdown).
    case inspectorSheet
    /// Tier 4: High-priority modal overlays (command palette, confirmation & metadata dialogs).
    case modalDialog

    /// Default corner radius for the elevation tier.
    public var defaultCornerRadius: CGFloat {
        switch self {
        case .navigationChrome:
            return 0
        case .floatingToolbar:
            return 28
        case .inspectorSheet:
            return 16
        case .modalDialog:
            return 20
        }
    }

    /// Maximum cover-derived tint opacity allowed on this tier so foreground labels stay legible.
    public func maxTintOpacity(isDark: Bool) -> Double {
        switch self {
        case .navigationChrome:
            return isDark ? 0.08 : 0.06
        case .floatingToolbar:
            return isDark ? 0.12 : 0.08
        case .inspectorSheet:
            return isDark ? 0.14 : 0.10
        case .modalDialog:
            return isDark ? 0.10 : 0.07
        }
    }

    /// Top-edge specular highlight opacity for macOS 15 material fallback.
    public func specularRimOpacity(isDark: Bool, highContrast: Bool) -> Double {
        let base: Double
        switch self {
        case .navigationChrome:
            base = isDark ? 0.10 : 0.36
        case .floatingToolbar:
            base = isDark ? 0.14 : 0.46
        case .inspectorSheet:
            base = isDark ? 0.16 : 0.50
        case .modalDialog:
            base = isDark ? 0.20 : 0.56
        }
        return highContrast ? min(1.0, base + 0.24) : base
    }

    /// Drop shadow radius for depth separation.
    public var shadowRadius: CGFloat {
        switch self {
        case .navigationChrome:
            return 0
        case .floatingToolbar:
            return 24
        case .inspectorSheet:
            return 32
        case .modalDialog:
            return 44
        }
    }

    /// Drop shadow vertical offset.
    public var shadowYOffset: CGFloat {
        switch self {
        case .navigationChrome:
            return 0
        case .floatingToolbar:
            return 10
        case .inspectorSheet:
            return 14
        case .modalDialog:
            return 20
        }
    }

    /// Drop shadow opacity for light or dark appearance.
    public func shadowOpacity(isDark: Bool) -> Double {
        switch self {
        case .navigationChrome:
            return 0
        case .floatingToolbar:
            return isDark ? 0.42 : 0.12
        case .inspectorSheet:
            return isDark ? 0.48 : 0.16
        case .modalDialog:
            return isDark ? 0.56 : 0.22
        }
    }

    /// Whether this tier uses `.ultraThinMaterial` (lighter chrome) or `.regularMaterial` (dense overlays) on macOS 15.
    public var usesUltraThinFallback: Bool {
        switch self {
        case .navigationChrome, .floatingToolbar:
            return true
        case .inspectorSheet, .modalDialog:
            return false
        }
    }

    /// Resolves the macOS 15 SwiftUI `Material` fallback for this tier.
    public var fallbackMaterial: Material {
        usesUltraThinFallback ? .ultraThinMaterial : .regularMaterial
    }

    /// Resolves the opaque semantic surface fill when `accessibilityReduceTransparency` is enabled.
    public func opaqueSurfaceColor(from tokens: NatsuColorTokens) -> RGBAColor {
        switch self {
        case .navigationChrome:
            return tokens.elevatedOverlay
        case .floatingToolbar:
            return tokens.elevatedOverlay
        case .inspectorSheet:
            return tokens.elevatedOverlayHigh
        case .modalDialog:
            return tokens.elevatedOverlayHighest
        }
    }
}
