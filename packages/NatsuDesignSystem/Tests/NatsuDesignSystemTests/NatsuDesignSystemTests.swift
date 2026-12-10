import XCTest
@testable import NatsuDesignSystem

final class NatsuDesignSystemTests: XCTestCase {
    func testAllPresetPalettesMeetWCAGAAContrastInLightAndDarkModes() {
        for preset in NatsuThemePreset.allCases {
            for appearance in NatsuAppearance.allCases {
                let tokens = preset.tokens(for: appearance, highContrast: false)
                let surfaces: [(String, RGBAColor)] = [
                    ("canvasBackground", tokens.canvasBackground),
                    ("paperSurface", tokens.paperSurface),
                    ("elevatedOverlay", tokens.elevatedOverlay),
                    ("elevatedOverlayHigh", tokens.elevatedOverlayHigh),
                    ("elevatedOverlayHighest", tokens.elevatedOverlayHighest)
                ]

                for (surfaceName, surface) in surfaces {
                    let primaryRatio = tokens.primaryInk.contrastRatio(against: surface)
                    XCTAssertGreaterThanOrEqual(
                        primaryRatio,
                        4.5,
                        "\(preset.rawValue) (\(appearance.rawValue)) primaryInk on \(surfaceName) failed WCAG AA (\(primaryRatio))"
                    )

                    let mutedRatio = tokens.mutedInk.contrastRatio(against: surface)
                    XCTAssertGreaterThanOrEqual(
                        mutedRatio,
                        4.5,
                        "\(preset.rawValue) (\(appearance.rawValue)) mutedInk on \(surfaceName) failed WCAG AA (\(mutedRatio))"
                    )
                }

                let accentOnPaper = tokens.accent.contrastRatio(against: tokens.paperSurface)
                XCTAssertGreaterThanOrEqual(
                    accentOnPaper,
                    4.5,
                    "\(preset.rawValue) (\(appearance.rawValue)) accent on paperSurface failed WCAG AA (\(accentOnPaper))"
                )

                let onAccentRatio = tokens.onAccent.contrastRatio(against: tokens.accent)
                XCTAssertGreaterThanOrEqual(
                    onAccentRatio,
                    4.5,
                    "\(preset.rawValue) (\(appearance.rawValue)) onAccent on accent failed WCAG AA (\(onAccentRatio))"
                )
            }
        }
    }

    func testIncreaseContrastMeetsWCAGAAAForPrimaryInk() {
        for preset in NatsuThemePreset.allCases {
            for appearance in NatsuAppearance.allCases {
                let tokens = preset.tokens(for: appearance, highContrast: true)
                let primaryOnCanvas = tokens.primaryInk.contrastRatio(against: tokens.canvasBackground)
                XCTAssertGreaterThanOrEqual(primaryOnCanvas, 7.0)

                let primaryOnOverlay = tokens.primaryInk.contrastRatio(against: tokens.elevatedOverlayHigh)
                XCTAssertGreaterThanOrEqual(primaryOnOverlay, 7.0)

                let mutedOnOverlay = tokens.mutedInk.contrastRatio(against: tokens.elevatedOverlayHigh)
                XCTAssertGreaterThanOrEqual(mutedOnOverlay, 6.0)
            }
        }
    }

    func testClampedCoverTintsPreserveContrastAndCapOpacity() {
        let extremeCovers: [RGBAColor] = [
            RGBAColor(hex: "#FFFFFF"),
            RGBAColor(hex: "#000000"),
            RGBAColor(hex: "#FF00FF"),
            RGBAColor(hex: "#FFFF00"),
            RGBAColor(hex: "#00FF66"),
            RGBAColor(hex: "#E59A46"),
            RGBAColor(hex: "#1A237E")
        ]

        for appearance in NatsuAppearance.allCases {
            let maxOpacity = appearance.isDark
                ? CoverTintExtractor.maxDarkTintOpacity
                : CoverTintExtractor.maxLightTintOpacity

            for cover in extremeCovers {
                let clamped = CoverTintExtractor.clampCoverTint(cover, appearance: appearance)
                XCTAssertLessThanOrEqual(clamped.clampedSaturation, CoverTintExtractor.maxGlassSaturation)
                XCTAssertLessThanOrEqual(clamped.tintOpacity, maxOpacity)

                let tinted = NatsuThemePreset.natsumatsuri
                    .tokens(for: appearance)
                    .applyingCoverTint(clamped)

                XCTAssertGreaterThanOrEqual(
                    tinted.primaryInk.contrastRatio(against: tinted.elevatedOverlayHigh),
                    4.5
                )
                XCTAssertGreaterThanOrEqual(
                    tinted.mutedInk.contrastRatio(against: tinted.elevatedOverlayHigh),
                    4.5
                )
                XCTAssertGreaterThanOrEqual(
                    tinted.accent.contrastRatio(against: tinted.elevatedOverlayHigh),
                    4.5
                )
                XCTAssertGreaterThanOrEqual(
                    tinted.onAccent.contrastRatio(against: tinted.accent),
                    4.5
                )
            }
        }
    }

    func testAllFourGlassElevationTiersHaveOpaqueFallbacks() {
        XCTAssertEqual(GlassElevationTier.allCases.count, 4)
        for preset in NatsuThemePreset.allCases {
            for appearance in NatsuAppearance.allCases {
                let tokens = preset.tokens(for: appearance)
                for tier in GlassElevationTier.allCases {
                    let opaque = tier.opaqueSurfaceColor(from: tokens)
                    XCTAssertEqual(opaque.alpha, 1.0)
                    XCTAssertGreaterThanOrEqual(
                        tokens.primaryInk.contrastRatio(against: opaque),
                        4.5
                    )
                }
            }
        }
    }
}
