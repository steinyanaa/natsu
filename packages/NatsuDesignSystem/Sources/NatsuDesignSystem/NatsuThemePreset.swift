import SwiftUI

/// Explicit light/dark appearance mode for resolving `NatsuColorTokens`.
public enum NatsuAppearance: String, CaseIterable, Sendable {
    case light
    case dark

    public var isDark: Bool {
        self == .dark
    }

    public init(colorScheme: ColorScheme) {
        self = colorScheme == .dark ? .dark : .light
    }
}

/// All four Natsu preset themes ported from `src/themes.ts` with explicit light and dark adaptive palettes.
public enum NatsuThemePreset: String, CaseIterable, Identifiable, Sendable {
    case ramune
    case seaside
    case natsumatsuri
    case googleNight = "google-night"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ramune:
            return "Ramune"
        case .seaside:
            return "Seaside"
        case .natsumatsuri:
            return "Natsumatsuri"
        case .googleNight:
            return "Google Night"
        }
    }

    /// Seed color matching the legacy preset definition in `src/themes.ts`.
    public var seedColor: RGBAColor {
        switch self {
        case .ramune:
            return RGBAColor(hex: "#35A7D8")
        case .seaside:
            return RGBAColor(hex: "#2C9C87")
        case .natsumatsuri:
            return RGBAColor(hex: "#FFB86E")
        case .googleNight:
            return RGBAColor(hex: "#8AB4F8")
        }
    }

    /// Resolves adaptive color tokens for the requested appearance and optional contrast boost.
    public func tokens(
        for appearance: NatsuAppearance,
        highContrast: Bool = false
    ) -> NatsuColorTokens {
        let base: NatsuColorTokens
        switch (self, appearance) {
        case (.ramune, .light):
            base = NatsuColorTokens(
                isDark: false,
                canvasBackground: RGBAColor(hex: "#F4FAFD"),
                paperSurface: RGBAColor(hex: "#FFFFFF"),
                primaryInk: RGBAColor(hex: "#142A35"),
                mutedInk: RGBAColor(hex: "#415B68"),
                accent: RGBAColor(hex: "#0B6E99"),
                onAccent: RGBAColor(hex: "#FFFFFF"),
                secondaryTint: RGBAColor(hex: "#B53E66"),
                tertiaryWarm: RGBAColor(hex: "#9A6B00"),
                hairlineSeparator: RGBAColor(hex: "#B9D5E2"),
                outline: RGBAColor(hex: "#668594"),
                elevatedOverlay: RGBAColor(hex: "#EAF5FA"),
                elevatedOverlayHigh: RGBAColor(hex: "#E0EFF7"),
                elevatedOverlayHighest: RGBAColor(hex: "#D4E8F3"),
                surfaceContainerLowest: RGBAColor(hex: "#FFFFFF"),
                secondaryContainer: RGBAColor(hex: "#D5ECF6"),
                inverseSurface: RGBAColor(hex: "#162630"),
                inverseOnSurface: RGBAColor(hex: "#EFF7FB"),
                error: RGBAColor(hex: "#B3261E")
            )
        case (.ramune, .dark):
            base = NatsuColorTokens(
                isDark: true,
                canvasBackground: RGBAColor(hex: "#0B141A"),
                paperSurface: RGBAColor(hex: "#101B23"),
                primaryInk: RGBAColor(hex: "#E6F2F8"),
                mutedInk: RGBAColor(hex: "#A5C0CE"),
                accent: RGBAColor(hex: "#63C8F2"),
                onAccent: RGBAColor(hex: "#06202C"),
                secondaryTint: RGBAColor(hex: "#F4A6C1"),
                tertiaryWarm: RGBAColor(hex: "#F5D66B"),
                hairlineSeparator: RGBAColor(hex: "#2E4654"),
                outline: RGBAColor(hex: "#6F8E9F"),
                elevatedOverlay: RGBAColor(hex: "#16242E"),
                elevatedOverlayHigh: RGBAColor(hex: "#1E2E3A"),
                elevatedOverlayHighest: RGBAColor(hex: "#273A48"),
                surfaceContainerLowest: RGBAColor(hex: "#070E13"),
                secondaryContainer: RGBAColor(hex: "#233B4B"),
                inverseSurface: RGBAColor(hex: "#E6F2F8"),
                inverseOnSurface: RGBAColor(hex: "#142A35"),
                error: RGBAColor(hex: "#FFB4AB")
            )
        case (.seaside, .light):
            base = NatsuColorTokens(
                isDark: false,
                canvasBackground: RGBAColor(hex: "#F4FBF8"),
                paperSurface: RGBAColor(hex: "#FFFDF7"),
                primaryInk: RGBAColor(hex: "#123030"),
                mutedInk: RGBAColor(hex: "#3E5D57"),
                accent: RGBAColor(hex: "#147160"),
                onAccent: RGBAColor(hex: "#FFFFFF"),
                secondaryTint: RGBAColor(hex: "#B84E32"),
                tertiaryWarm: RGBAColor(hex: "#8F6506"),
                hairlineSeparator: RGBAColor(hex: "#B6D8CE"),
                outline: RGBAColor(hex: "#60827A"),
                elevatedOverlay: RGBAColor(hex: "#E8F5F0"),
                elevatedOverlayHigh: RGBAColor(hex: "#DCEEE7"),
                elevatedOverlayHighest: RGBAColor(hex: "#CEE6DD"),
                surfaceContainerLowest: RGBAColor(hex: "#FFFFFF"),
                secondaryContainer: RGBAColor(hex: "#D2ECE3"),
                inverseSurface: RGBAColor(hex: "#142C2B"),
                inverseOnSurface: RGBAColor(hex: "#EDF8F4"),
                error: RGBAColor(hex: "#B3261E")
            )
        case (.seaside, .dark):
            base = NatsuColorTokens(
                isDark: true,
                canvasBackground: RGBAColor(hex: "#0B1717"),
                paperSurface: RGBAColor(hex: "#102020"),
                primaryInk: RGBAColor(hex: "#E4F4F0"),
                mutedInk: RGBAColor(hex: "#A4C4BC"),
                accent: RGBAColor(hex: "#5CD4BC"),
                onAccent: RGBAColor(hex: "#06241F"),
                secondaryTint: RGBAColor(hex: "#FFB094"),
                tertiaryWarm: RGBAColor(hex: "#F5D470"),
                hairlineSeparator: RGBAColor(hex: "#2E4D4A"),
                outline: RGBAColor(hex: "#6E948E"),
                elevatedOverlay: RGBAColor(hex: "#162A29"),
                elevatedOverlayHigh: RGBAColor(hex: "#1E3534"),
                elevatedOverlayHighest: RGBAColor(hex: "#274240"),
                surfaceContainerLowest: RGBAColor(hex: "#071010"),
                secondaryContainer: RGBAColor(hex: "#23413F"),
                inverseSurface: RGBAColor(hex: "#E4F4F0"),
                inverseOnSurface: RGBAColor(hex: "#123030"),
                error: RGBAColor(hex: "#FFB4AB")
            )
        case (.natsumatsuri, .light):
            base = NatsuColorTokens(
                isDark: false,
                canvasBackground: RGBAColor(hex: "#FDF8F2"),
                paperSurface: RGBAColor(hex: "#FFFCF8"),
                primaryInk: RGBAColor(hex: "#241C16"),
                mutedInk: RGBAColor(hex: "#5C4C3E"),
                accent: RGBAColor(hex: "#9A5500"),
                onAccent: RGBAColor(hex: "#FFFFFF"),
                secondaryTint: RGBAColor(hex: "#B53D38"),
                tertiaryWarm: RGBAColor(hex: "#6A4FA8"),
                hairlineSeparator: RGBAColor(hex: "#D8C3AE"),
                outline: RGBAColor(hex: "#8A735E"),
                elevatedOverlay: RGBAColor(hex: "#F6ECE0"),
                elevatedOverlayHigh: RGBAColor(hex: "#EEE0D0"),
                elevatedOverlayHighest: RGBAColor(hex: "#E4D3BE"),
                surfaceContainerLowest: RGBAColor(hex: "#FFFFFF"),
                secondaryContainer: RGBAColor(hex: "#F0DFCB"),
                inverseSurface: RGBAColor(hex: "#1B1F2A"),
                inverseOnSurface: RGBAColor(hex: "#DFE2F1"),
                error: RGBAColor(hex: "#B3261E")
            )
        case (.natsumatsuri, .dark):
            base = NatsuColorTokens(
                isDark: true,
                canvasBackground: RGBAColor(hex: "#0F131D"),
                paperSurface: RGBAColor(hex: "#171B26"),
                primaryInk: RGBAColor(hex: "#DFE2F1"),
                mutedInk: RGBAColor(hex: "#D7C3B2"),
                accent: RGBAColor(hex: "#FFB86E"),
                onAccent: RGBAColor(hex: "#492900"),
                secondaryTint: RGBAColor(hex: "#C2C6D9"),
                tertiaryWarm: RGBAColor(hex: "#CAC6BE"),
                hairlineSeparator: RGBAColor(hex: "#524437"),
                outline: RGBAColor(hex: "#9F8E7E"),
                elevatedOverlay: RGBAColor(hex: "#1B1F2A"),
                elevatedOverlayHigh: RGBAColor(hex: "#262A35"),
                elevatedOverlayHighest: RGBAColor(hex: "#313540"),
                surfaceContainerLowest: RGBAColor(hex: "#0A0E18"),
                secondaryContainer: RGBAColor(hex: "#414656"),
                inverseSurface: RGBAColor(hex: "#DFE2F1"),
                inverseOnSurface: RGBAColor(hex: "#2C303B"),
                error: RGBAColor(hex: "#FFB4AB")
            )
        case (.googleNight, .light):
            base = NatsuColorTokens(
                isDark: false,
                canvasBackground: RGBAColor(hex: "#F6F8FC"),
                paperSurface: RGBAColor(hex: "#FFFFFF"),
                primaryInk: RGBAColor(hex: "#1B1E24"),
                mutedInk: RGBAColor(hex: "#4E5663"),
                accent: RGBAColor(hex: "#1A56B8"),
                onAccent: RGBAColor(hex: "#FFFFFF"),
                secondaryTint: RGBAColor(hex: "#7A42B5"),
                tertiaryWarm: RGBAColor(hex: "#8F6500"),
                hairlineSeparator: RGBAColor(hex: "#C4CDD9"),
                outline: RGBAColor(hex: "#707A89"),
                elevatedOverlay: RGBAColor(hex: "#EDF1F8"),
                elevatedOverlayHigh: RGBAColor(hex: "#E3E9F3"),
                elevatedOverlayHighest: RGBAColor(hex: "#D8E0EE"),
                surfaceContainerLowest: RGBAColor(hex: "#FFFFFF"),
                secondaryContainer: RGBAColor(hex: "#DCE5F5"),
                inverseSurface: RGBAColor(hex: "#202124"),
                inverseOnSurface: RGBAColor(hex: "#E8EAED"),
                error: RGBAColor(hex: "#B3261E")
            )
        case (.googleNight, .dark):
            base = NatsuColorTokens(
                isDark: true,
                canvasBackground: RGBAColor(hex: "#111418"),
                paperSurface: RGBAColor(hex: "#171A1F"),
                primaryInk: RGBAColor(hex: "#E8EAED"),
                mutedInk: RGBAColor(hex: "#BDC1C6"),
                accent: RGBAColor(hex: "#8AB4F8"),
                onAccent: RGBAColor(hex: "#0B1D34"),
                secondaryTint: RGBAColor(hex: "#C58AF9"),
                tertiaryWarm: RGBAColor(hex: "#FDD663"),
                hairlineSeparator: RGBAColor(hex: "#3C4043"),
                outline: RGBAColor(hex: "#8E9196"),
                elevatedOverlay: RGBAColor(hex: "#202124"),
                elevatedOverlayHigh: RGBAColor(hex: "#292A2D"),
                elevatedOverlayHighest: RGBAColor(hex: "#35363A"),
                surfaceContainerLowest: RGBAColor(hex: "#0B0D10"),
                secondaryContainer: RGBAColor(hex: "#363D49"),
                inverseSurface: RGBAColor(hex: "#E8EAED"),
                inverseOnSurface: RGBAColor(hex: "#202124"),
                error: RGBAColor(hex: "#F28B82")
            )
        }
        return highContrast ? base.withIncreasedContrast() : base
    }
}
