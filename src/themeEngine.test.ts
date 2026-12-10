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
  "--md-sys-color-error"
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
        }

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
        for (const token of REQUIRED_GLASS_TIER_TOKENS) {
          expect(props.get(token), `${theme}/${mode} missing ${token}`).toBeTruthy();
        }
        expect(fakeRoot.dataset.themeMode).toBe(mode);
      }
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

  it("emits --focus-ring-color with at least 3:1 contrast across all preset themes in light and dark modes", () => {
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
        applyReaderTheme(fakeRoot, prefs({ theme, themeMode: mode, themeSource: "preset" }), mode === "dark");

        const ring = props.get("--focus-ring-color");
        const surface = props.get("--md-sys-color-surface");
        const surfaceContainer = props.get("--md-sys-color-surface-container");

        expect(ring, `${theme}/${mode} missing --focus-ring-color`).toMatch(/^#[0-9a-f]{6}$/i);
        expect(surface).toBeTruthy();
        expect(surfaceContainer).toBeTruthy();
        expect(
          contrastRatio(ring!, surface!),
          `${theme}/${mode} focus ring contrast vs surface`
        ).toBeGreaterThanOrEqual(3);
        expect(
          contrastRatio(ring!, surfaceContainer!),
          `${theme}/${mode} focus ring contrast vs surfaceContainer`
        ).toBeGreaterThanOrEqual(3);
      }
    }
  });

  it("emits --focus-ring-color with at least 3:1 contrast for seed themes across extreme seeds", () => {
    const props = new Map<string, string>();
    const fakeRoot = {
      dataset: {} as Record<string, string>,
      style: {
        setProperty: (key: string, value: string) => {
          props.set(key, value);
        }
      }
    } as unknown as HTMLElement;

    const seeds = ["#FFFFFF", "#000000", "#FFFF00", "#FF00FF", "#35a7d8", "#E59A46", "#8ab4f8"];
    for (const mode of ["light", "dark"] as const) {
      for (const themeSeedColor of seeds) {
        props.clear();
        applyReaderTheme(
          fakeRoot,
          prefs({ theme: "ramune", themeMode: mode, themeSource: "seed", themeSeedColor }),
          mode === "dark"
        );

        const ring = props.get("--focus-ring-color")!;
        const surface = props.get("--md-sys-color-surface")!;
        const surfaceContainer = props.get("--md-sys-color-surface-container")!;

        expect(ring).toMatch(/^#[0-9a-f]{6}$/i);
        expect(
          contrastRatio(ring, surface),
          `seed ${themeSeedColor} (${mode}) focus ring vs surface`
        ).toBeGreaterThanOrEqual(3);
        expect(
          contrastRatio(ring, surfaceContainer),
          `seed ${themeSeedColor} (${mode}) focus ring vs surfaceContainer`
        ).toBeGreaterThanOrEqual(3);
      }
    }
  });

  it("falls back to onSurface for low-contrast custom themes and preserves high-contrast custom accents", () => {
    const props = new Map<string, string>();
    const fakeRoot = {
      dataset: {} as Record<string, string>,
      style: {
        setProperty: (key: string, value: string) => {
          props.set(key, value);
        }
      }
    } as unknown as HTMLElement;

    // Low-contrast custom accent in light mode
    props.clear();
    applyReaderTheme(
      fakeRoot,
      prefs({
        theme: "ramune",
        themeMode: "light",
        themeSource: "custom",
        customColors: {
          primary: "#eaf6fc",
          secondary: "#ffc4d6",
          tertiary: "#ffe27a",
          surface: "#ffffff"
        }
      }),
      false
    );
    expect(props.get("--focus-ring-color")).toBe(props.get("--md-sys-color-on-surface"));
    expect(contrastRatio(props.get("--focus-ring-color")!, props.get("--md-sys-color-surface")!)).toBeGreaterThanOrEqual(3);
    expect(
      contrastRatio(props.get("--focus-ring-color")!, props.get("--md-sys-color-surface-container")!)
    ).toBeGreaterThanOrEqual(3);

    // Low-contrast custom accent in dark mode
    props.clear();
    applyReaderTheme(
      fakeRoot,
      prefs({
        theme: "natsumatsuri",
        themeMode: "dark",
        themeSource: "custom",
        customColors: {
          primary: "#1e222e",
          secondary: "#c2c6d9",
          tertiary: "#cac6be",
          surface: "#171b26"
        }
      }),
      true
    );
    expect(props.get("--focus-ring-color")).toBe(props.get("--md-sys-color-on-surface"));
    expect(contrastRatio(props.get("--focus-ring-color")!, props.get("--md-sys-color-surface")!)).toBeGreaterThanOrEqual(3);
    expect(
      contrastRatio(props.get("--focus-ring-color")!, props.get("--md-sys-color-surface-container")!)
    ).toBeGreaterThanOrEqual(3);

    // High-contrast custom accent is preserved
    props.clear();
    applyReaderTheme(
      fakeRoot,
      prefs({
        theme: "ramune",
        themeMode: "light",
        themeSource: "custom",
        customColors: {
          primary: "#0b6e99",
          secondary: "#ffc4d6",
          tertiary: "#ffe27a",
          surface: "#ffffff"
        }
      }),
      false
    );
    expect(props.get("--focus-ring-color")).toBe("#0b6e99");
    expect(contrastRatio(props.get("--focus-ring-color")!, props.get("--md-sys-color-surface")!)).toBeGreaterThanOrEqual(3);
    expect(
      contrastRatio(props.get("--focus-ring-color")!, props.get("--md-sys-color-surface-container")!)
    ).toBeGreaterThanOrEqual(3);
  });
});
