import { describe, expect, it } from "vitest";
import { applyReaderTheme, resolveSeed, resolveThemeTokens } from "./themeEngine";
import {
  applyCoverTintToTokens,
  clampCoverTintHex,
  contrastRatio,
  getPresetTokens,
  hexToRgb,
  MAX_DARK_TINT_OPACITY,
  MAX_GLASS_SATURATION,
  MAX_LIGHT_TINT_OPACITY,
  withIncreasedContrast
} from "./designSystem";
import type { ReaderPreferences, ThemeCustomColors, ThemeName } from "./types";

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

function createFakeRoot() {
  const properties = new Map<string, string>();
  const dataset: Record<string, string> = {};
  const element = {
    dataset,
    style: {
      setProperty(name: string, value: string) {
        properties.set(name, value);
      },
      getPropertyValue(name: string) {
        return properties.get(name) ?? "";
      }
    }
  } as unknown as HTMLElement;
  return { element, properties, dataset };
}

function assertThemeTokensAndContrast(
  properties: Map<string, string>,
  isDark: boolean,
  label: string
) {
  for (const token of REQUIRED_MD_TOKENS) {
    const val = properties.get(token);
    expect(val, `${label} missing ${token}`).toBeTruthy();
  }
  const streak = properties.get("--natsu-streak-color")!;
  expect(streak, `${label} missing --natsu-streak-color`).toMatch(/^#[0-9a-f]{6}$/i);

  const primary = properties.get("--md-sys-color-primary")!;
  const onPrimary = properties.get("--md-sys-color-on-primary")!;
  const primaryRgb = properties.get("--md-sys-color-primary-rgb")!;
  const surface = properties.get("--md-sys-color-surface")!;
  const onSurface = properties.get("--md-sys-color-on-surface")!;
  const onSurfaceVariant = properties.get("--md-sys-color-on-surface-variant")!;
  const surfaceContainer = properties.get("--md-sys-color-surface-container")!;
  const surfaceContainerHigh = properties.get("--md-sys-color-surface-container-high")!;
  const surfaceContainerHighest = properties.get("--md-sys-color-surface-container-highest")!;
  const outline = properties.get("--md-sys-color-outline")!;
  const error = properties.get("--md-sys-color-error")!;
  const inverseSurface = properties.get("--md-sys-color-inverse-surface")!;
  const inverseOnSurface = properties.get("--md-sys-color-inverse-on-surface")!;

  const { r, g, b } = hexToRgb(primary);
  expect(primaryRgb, `${label} primary-rgb mismatch`).toBe(`${r} ${g} ${b}`);

  // Normal text pairs >= 4.5:1 (WCAG 2.2 SC 1.4.3)
  expect(contrastRatio(onSurface, surface), `${label} onSurface/surface`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(onSurface, surfaceContainer), `${label} onSurface/surfaceContainer`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(onSurface, surfaceContainerHigh), `${label} onSurface/surfaceContainerHigh`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(onSurface, surfaceContainerHighest), `${label} onSurface/surfaceContainerHighest`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(onSurfaceVariant, surface), `${label} onSurfaceVariant/surface`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(onSurfaceVariant, surfaceContainer), `${label} onSurfaceVariant/surfaceContainer`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(onSurfaceVariant, surfaceContainerHigh), `${label} onSurfaceVariant/surfaceContainerHigh`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(onPrimary, primary), `${label} onPrimary/primary`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(primary, surface), `${label} primary/surface`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(primary, surfaceContainer), `${label} primary/surfaceContainer`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(error, surface), `${label} error/surface`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(error, surfaceContainer), `${label} error/surfaceContainer`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(error, surfaceContainerHigh), `${label} error/surfaceContainerHigh`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(streak, surface), `${label} streak/surface`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(streak, surfaceContainer), `${label} streak/surfaceContainer`).toBeGreaterThanOrEqual(4.5);
  expect(contrastRatio(inverseOnSurface, inverseSurface), `${label} inverseOnSurface/inverseSurface`).toBeGreaterThanOrEqual(4.5);

  if (isDark) {
    // Dark mode .dialog-card (onSurface on surfaceContainerHigh) >= 11:1
    expect(contrastRatio(onSurface, surfaceContainerHigh), `${label} dark dialog-card`).toBeGreaterThanOrEqual(11);
  }

  // Non-text UI & chart boundaries >= 3:1 (WCAG 2.2 SC 1.4.11)
  expect(contrastRatio(outline, surface), `${label} outline/surface`).toBeGreaterThanOrEqual(3);
  expect(contrastRatio(outline, surfaceContainer), `${label} outline/surfaceContainer`).toBeGreaterThanOrEqual(3);
  expect(contrastRatio(primary, surfaceContainerHigh), `${label} stats-bar fill/track`).toBeGreaterThanOrEqual(3);
  expect(contrastRatio(primary, surfaceContainerHighest), `${label} goal-ring fill/track`).toBeGreaterThanOrEqual(3);
}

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

describe("applyReaderTheme", () => {
  for (const theme of ALL_THEMES) {
    for (const mode of ["light", "dark"] as const) {
      it(`emits all 19 M3 tokens and passes AA contrast for preset ${theme} (${mode})`, () => {
        const { element, properties } = createFakeRoot();
        applyReaderTheme(element, prefs({ theme, themeMode: mode, themeSource: "preset" }), false);
        assertThemeTokensAndContrast(properties, mode === "dark", `preset:${theme}:${mode}`);
      });
    }
  }

  for (const seed of ["#35a7d8", "#2c9c87", "#ffb64d", "#8ab4f8", "#ff0000", "#00ff00", "#111111", "#ffffff"]) {
    for (const mode of ["light", "dark"] as const) {
      it(`emits all 19 M3 tokens and passes AA contrast for seed ${seed} (${mode})`, () => {
        const { element, properties } = createFakeRoot();
        applyReaderTheme(element, prefs({ themeMode: mode, themeSource: "seed", themeSeedColor: seed }), false);
        assertThemeTokensAndContrast(properties, mode === "dark", `seed:${seed}:${mode}`);
      });
    }
  }

  const customCases: { name: string; colors: ThemeCustomColors }[] = [
    {
      name: "default custom palette",
      colors: { primary: "#35a7d8", secondary: "#ffc4d6", tertiary: "#ffe27a", surface: "#f7fcff" }
    },
    {
      name: "all-white adversarial",
      colors: { primary: "#ffffff", secondary: "#ffffff", tertiary: "#ffffff", surface: "#ffffff" }
    },
    {
      name: "all-black adversarial",
      colors: { primary: "#000000", secondary: "#000000", tertiary: "#000000", surface: "#000000" }
    },
    {
      name: "mid-gray adversarial",
      colors: { primary: "#808080", secondary: "#808080", tertiary: "#808080", surface: "#808080" }
    },
    {
      name: "neon yellow on light surface",
      colors: { primary: "#ffff00", secondary: "#00ffff", tertiary: "#ff00ff", surface: "#f7fcff" }
    },
    {
      name: "dark navy on dark surface",
      colors: { primary: "#0a1020", secondary: "#1a2030", tertiary: "#2a3040", surface: "#080b12" }
    }
  ];

  for (const { name, colors } of customCases) {
    for (const mode of ["light", "dark"] as const) {
      it(`enforces AA contrast for custom mode (${name}, ${mode})`, () => {
        const { element, properties } = createFakeRoot();
        applyReaderTheme(element, prefs({ themeMode: mode, themeSource: "custom", customColors: colors }), false);
        assertThemeTokensAndContrast(properties, mode === "dark", `custom:${name}:${mode}`);
      });
    }
  }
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
    const { element: fakeRoot, properties: props } = createFakeRoot();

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
});
