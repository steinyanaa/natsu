import { describe, expect, it } from "vitest";
import { applyReaderTheme, resolveSeed, resolveThemeTokens } from "./themeEngine";
import {
  applyCoverTintToTokens,
  clampCoverTintHex,
  contrastRatio,
  getPresetTokens,
  MAX_DARK_TINT_OPACITY,
  MAX_GLASS_SATURATION,
  MAX_LIGHT_TINT_OPACITY,
  withIncreasedContrast
} from "./designSystem";
import type { ReaderPreferences, ThemeName } from "./types";

function prefs(patch: Partial<ReaderPreferences>): ReaderPreferences {
  return {
    theme: "ramune",
    themeMode: "system",
    themeSource: "preset",
    themeSeedColor: "#35a7d8",
    customColors: {
      primary: "#35a7d8",
      secondary: "#ffc4d6",
      tertiary: "#ffe27a",
      surface: "#f7fcff"
    },
    ...patch
  } as ReaderPreferences;
}

const ALL_THEMES: ThemeName[] = ["ramune", "seaside", "natsumatsuri", "google-night"];

const REQUIRED_MD_TOKENS = [
  "--md-sys-color-primary",
  "--md-sys-color-primary-rgb",
  "--md-sys-color-on-primary",
  "--md-sys-color-secondary",
  "--md-sys-color-secondary-container",
  "--md-sys-color-tertiary",
  "--md-sys-color-surface",
  "--md-sys-color-surface-variant",
  "--md-sys-color-surface-container-lowest",
  "--md-sys-color-surface-container",
  "--md-sys-color-surface-container-high",
  "--md-sys-color-surface-container-highest",
  "--md-sys-color-on-surface",
  "--md-sys-color-on-surface-variant",
  "--md-sys-color-outline",
  "--md-sys-color-outline-variant",
  "--md-sys-color-inverse-surface",
  "--md-sys-color-inverse-on-surface",
  "--md-sys-color-error",
  "--md-sys-color-on-error"
];

const REQUIRED_SEMANTIC_STATUS_TOKENS = [
  "--reader-danger",
  "--reader-streak",
  "--segmented-indicator-bg",
  "--segmented-indicator-shadow"
];

const REQUIRED_GLASS_TIER_TOKENS = [
  "--glass-tier-chrome-bg",
  "--glass-tier-chrome-opaque",
  "--glass-tier-chrome-blur",
  "--glass-tier-toolbar-bg",
  "--glass-tier-toolbar-opaque",
  "--glass-tier-toolbar-blur",
  "--glass-tier-sheet-bg",
  "--glass-tier-sheet-opaque",
  "--glass-tier-sheet-blur",
  "--glass-tier-modal-bg",
  "--glass-tier-modal-opaque",
  "--glass-tier-modal-blur",
  "--glass-specular-rim"
];

describe("resolveSeed", () => {
  it("uses a valid hex override over preferences", () => {
    expect(resolveSeed(prefs({ themeSource: "seed", themeSeedColor: "#123456" }), "#ff0000")).toBe("#ff0000");
  });
  it("ignores an invalid override and falls back to preferences", () => {
    expect(resolveSeed(prefs({ themeSource: "seed", themeSeedColor: "#123456" }), "not-a-hex")).toBe("#123456");
  });
  it("uses the seed color in seed mode when no override", () => {
    expect(resolveSeed(prefs({ themeSource: "seed", themeSeedColor: "#abcdef" }))).toBe("#abcdef");
  });
  it("uses the custom primary in custom mode when no override", () => {
    expect(resolveSeed(prefs({ themeSource: "custom", customColors: { primary: "#0a0b0c", secondary: "#fff", tertiary: "#fff", surface: "#fff" } }))).toBe("#0a0b0c");
  });
});

describe("NatsuDesignSystem color tokens & contrast", () => {
  it("passes WCAG AA contrast across all 4 presets in light and dark modes", () => {
    for (const theme of ALL_THEMES) {
      for (const isDark of [false, true]) {
        const tokens = getPresetTokens(theme, isDark);
        const surfaces = [
          tokens.canvasBackground,
          tokens.paperSurface,
          tokens.elevatedOverlay,
          tokens.elevatedOverlayHigh,
          tokens.elevatedOverlayHighest
        ];

        for (const surface of surfaces) {
          expect(
            contrastRatio(tokens.primaryInk, surface),
            `${theme} (${isDark ? "dark" : "light"}) primaryInk on ${surface}`
          ).toBeGreaterThanOrEqual(4.5);

          expect(
            contrastRatio(tokens.mutedInk, surface),
            `${theme} (${isDark ? "dark" : "light"}) mutedInk on ${surface}`
          ).toBeGreaterThanOrEqual(4.5);

          expect(
            contrastRatio(tokens.streak, surface),
            `${theme} (${isDark ? "dark" : "light"}) streak on ${surface}`
          ).toBeGreaterThanOrEqual(4.5);

          expect(
            contrastRatio(tokens.error, surface),
            `${theme} (${isDark ? "dark" : "light"}) error on ${surface}`
          ).toBeGreaterThanOrEqual(4.5);
        }

        expect(
          contrastRatio(tokens.onError, tokens.error),
          `${theme} (${isDark ? "dark" : "light"}) onError on error`
        ).toBeGreaterThanOrEqual(4.5);

        const segmentedBg = isDark ? tokens.elevatedOverlayHigh : tokens.surfaceContainerLowest;
        expect(
          contrastRatio(tokens.primaryInk, segmentedBg),
          `${theme} (${isDark ? "dark" : "light"}) primaryInk on segmented indicator`
        ).toBeGreaterThanOrEqual(4.5);

        expect(
          contrastRatio(tokens.accent, tokens.paperSurface),
          `${theme} (${isDark ? "dark" : "light"}) accent on paperSurface`
        ).toBeGreaterThanOrEqual(4.5);

        expect(
          contrastRatio(tokens.onAccent, tokens.accent),
          `${theme} (${isDark ? "dark" : "light"}) onAccent on accent`
        ).toBeGreaterThanOrEqual(4.5);
      }
    }
  });

  it("meets WCAG AAA for primary ink under increased contrast", () => {
    for (const theme of ALL_THEMES) {
      for (const isDark of [false, true]) {
        const boosted = withIncreasedContrast(getPresetTokens(theme, isDark));
        expect(contrastRatio(boosted.primaryInk, boosted.canvasBackground)).toBeGreaterThanOrEqual(7.0);
        expect(contrastRatio(boosted.primaryInk, boosted.elevatedOverlayHigh)).toBeGreaterThanOrEqual(7.0);
        expect(contrastRatio(boosted.mutedInk, boosted.elevatedOverlayHigh)).toBeGreaterThanOrEqual(6.0);
      }
    }
  });

  it("clamps cover tints for saturation, opacity, and WCAG AA legibility in light and dark modes", () => {
    const extremeCovers = ["#FFFFFF", "#000000", "#FF00FF", "#FFFF00", "#00FF66", "#E59A46", "#1A237E"];
    for (const isDark of [false, true]) {
      const maxOpacity = isDark ? MAX_DARK_TINT_OPACITY : MAX_LIGHT_TINT_OPACITY;
      for (const hex of extremeCovers) {
        const clamped = clampCoverTintHex(hex, isDark);
        expect(clamped.clampedSaturation).toBeLessThanOrEqual(MAX_GLASS_SATURATION);
        expect(clamped.tintOpacity).toBeLessThanOrEqual(maxOpacity);

        const tinted = applyCoverTintToTokens(getPresetTokens("natsumatsuri", isDark), clamped);
        expect(contrastRatio(tinted.primaryInk, tinted.elevatedOverlayHigh)).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(tinted.mutedInk, tinted.elevatedOverlayHigh)).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(tinted.accent, tinted.elevatedOverlayHigh)).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(tinted.onAccent, tinted.accent)).toBeGreaterThanOrEqual(4.5);
      }
    }
  });

  it("emits all 19 Material color tokens and all 4 glass elevation tiers in applyReaderTheme", () => {
    const props = new Map<string, string>();
    const fakeRoot = {
      dataset: {} as Record<string, string>,
      style: {
        setProperty: (key: string, value: string) => {
          props.set(key, value);
        }
      }
    } as unknown as HTMLElement;

    for (const theme of ALL_THEMES) {
      for (const mode of ["light", "dark"] as const) {
        props.clear();
        applyReaderTheme(fakeRoot, prefs({ theme, themeMode: mode }), mode === "dark", "#E59A46");

        for (const token of REQUIRED_MD_TOKENS) {
          expect(props.get(token), `${theme}/${mode} missing ${token}`).toBeTruthy();
        }
        for (const token of REQUIRED_SEMANTIC_STATUS_TOKENS) {
          expect(props.get(token), `${theme}/${mode} missing ${token}`).toBeTruthy();
        }
        for (const token of REQUIRED_GLASS_TIER_TOKENS) {
          expect(props.get(token), `${theme}/${mode} missing ${token}`).toBeTruthy();
        }
        expect(props.get("--reader-danger")).toBe(props.get("--md-sys-color-error"));
        expect(fakeRoot.dataset.themeMode).toBe(mode);
      }
    }
  });

  it("emits mode-adaptive danger, streak, and segmented tokens in seed and custom theme modes", () => {
    const props = new Map<string, string>();
    const fakeRoot = {
      dataset: {} as Record<string, string>,
      style: {
        setProperty: (key: string, value: string) => {
          props.set(key, value);
        }
      }
    } as unknown as HTMLElement;

    for (const themeSource of ["seed", "custom"] as const) {
      props.clear();
      applyReaderTheme(fakeRoot, prefs({ themeSource, themeMode: "light" }), false);
      const lightDanger = props.get("--reader-danger");
      const lightStreak = props.get("--reader-streak");
      const lightSegmentedBg = props.get("--segmented-indicator-bg");

      props.clear();
      applyReaderTheme(fakeRoot, prefs({ themeSource, themeMode: "dark" }), true);
      const darkDanger = props.get("--reader-danger");
      const darkStreak = props.get("--reader-streak");
      const darkSegmentedBg = props.get("--segmented-indicator-bg");

      expect(lightDanger).toBeTruthy();
      expect(darkDanger).toBeTruthy();
      expect(lightDanger).not.toBe(darkDanger);
      expect(lightStreak).toBeTruthy();
      expect(darkStreak).toBeTruthy();
      expect(lightStreak).not.toBe(darkStreak);
      expect(lightSegmentedBg).toBeTruthy();
      expect(darkSegmentedBg).toBeTruthy();
      expect(lightSegmentedBg).not.toBe(darkSegmentedBg);
    }
  });

  it("preserves cover tint override via resolveThemeTokens", () => {
    const { tokens, coverTint } = resolveThemeTokens(
      prefs({ theme: "natsumatsuri", themeMode: "dark" }),
      true,
      "#E59A46"
    );
    expect(coverTint).toBeDefined();
    expect(tokens.isDark).toBe(true);
    expect(contrastRatio(tokens.accent, tokens.elevatedOverlayHigh)).toBeGreaterThanOrEqual(4.5);
  });
});
