import { describe, expect, it } from "vitest";
import {
  applyReaderTheme,
  computeFocusTokens,
  DEFAULT_CUSTOM_COLORS,
  deriveCustomColorsForMode,
  isDefaultCustomColors,
  resolveSeed,
  resolveThemeTokens
} from "./themeEngine";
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

describe("computeFocusTokens", () => {
  it("achieves at least 3:1 contrast against halo and surfaces for light and dark themes", () => {
    const cases: Array<[string, string, string, boolean]> = [
      ["#35a7d8", "#f7fcff", "#eef8fc", false], // ramune light
      ["#2c9c87", "#f8fff9", "#edf8f3", false], // seaside light
      ["#ffb86e", "#0f131d", "#1b1f2a", true],  // natsumatsuri dark
      ["#8ab4f8", "#111418", "#292a2d", true],  // google-night dark
      ["#ffe27a", "#ffffff", "#f4f4f4", false], // pale yellow custom primary on white
      ["#121212", "#000000", "#1c1c1c", true],  // very dark custom primary on black
      ["#35a7d8", "#101010", "#1e1e1e", false], // dark custom surface while in light mode
      ["#808080", "#777777", "#888888", false], // mid-gray surface edge case
    ];

    for (const [primary, background, surfaceContainer, isDark] of cases) {
      const { color, halo } = computeFocusTokens(primary, background, surfaceContainer, isDark);
      expect(contrastRatio(color, halo)).toBeGreaterThanOrEqual(3);
      expect(contrastRatio(color, background)).toBeGreaterThanOrEqual(3);
      expect(contrastRatio(color, surfaceContainer)).toBeGreaterThanOrEqual(3);
    }
  });

  it("verifies static theme and reader preset focus token pairs meet 3:1 contrast", () => {
    const staticPairs: Array<{ name: string; color: string; halo: string; surfaces: string[] }> = [
      { name: "ramune", color: "#0b5d80", halo: "#ffffff", surfaces: ["#f7fcff", "#ffffff", "#eef8fc"] },
      { name: "seaside", color: "#0d6253", halo: "#fffdf6", surfaces: ["#f8fff9", "#fffdf6", "#edf8f3"] },
      { name: "natsumatsuri", color: "#ffc56b", halo: "#0f131d", surfaces: ["#0f131d", "#171b26", "#1b1f2a"] },
      { name: "google-night", color: "#8ab4f8", halo: "#111418", surfaces: ["#111418", "#202124", "#292a2d"] },
      { name: "paper", color: "#6b4d18", halo: "#fff7e8", surfaces: ["#f8edd8", "#fff7e8"] },
      { name: "quiet", color: "#46423c", halo: "#fffdf7", surfaces: ["#f5f2eb", "#fffdf7"] },
      { name: "gray", color: "#d6d6dc", halo: "#2b2b2b", surfaces: ["#2b2b2b", "#323232"] },
      { name: "night", color: "#b8b8be", halo: "#000000", surfaces: ["#000000", "#0d0d0d"] },
    ];

    for (const pair of staticPairs) {
      expect(contrastRatio(pair.color, pair.halo), `${pair.name} ring vs halo`).toBeGreaterThanOrEqual(3);
      for (const surface of pair.surfaces) {
        expect(contrastRatio(pair.color, surface), `${pair.name} ring vs ${surface}`).toBeGreaterThanOrEqual(3);
      }
    }
  });

  it("sets --focus-ring-color and --focus-ring-halo in applyReaderTheme", () => {
    const props = new Map<string, string>();
    const fakeRoot = {
      dataset: {} as Record<string, string>,
      style: {
        setProperty: (key: string, value: string) => props.set(key, value),
      },
    } as unknown as HTMLElement;

    applyReaderTheme(
      fakeRoot,
      prefs({
        theme: "ramune",
        themeMode: "light",
        themeSource: "custom",
        customColors: {
          primary: "#ffe27a",
          secondary: "#ffc4d6",
          tertiary: "#ffe27a",
          surface: "#ffffff",
        },
      }),
      false
    );

    const ringColor = props.get("--focus-ring-color");
    const ringHalo = props.get("--focus-ring-halo");
    expect(ringColor).toMatch(/^#[0-9a-f]{6}$/i);
    expect(ringHalo).toMatch(/^#[0-9a-f]{6}$/i);
    expect(contrastRatio(ringColor!, ringHalo!)).toBeGreaterThanOrEqual(3);
    expect(contrastRatio(ringColor!, "#ffffff")).toBeGreaterThanOrEqual(3);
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
});

function createFakeRoot() {
  const props = new Map<string, string>();
  const root = {
    dataset: {} as Record<string, string>,
    style: {
      setProperty: (key: string, value: string) => {
        props.set(key, value);
      }
    }
  } as unknown as HTMLElement;
  return { root, props };
}

describe("Luminance-adaptive custom theme contrast", () => {
  it("Audit scenario 1: dark mode with light custom surface #f7fcff derives light polarity and >= 4.5:1 text contrast", () => {
    const { root, props } = createFakeRoot();
    applyReaderTheme(
      root,
      prefs({
        themeMode: "dark",
        themeSource: "custom",
        customColors: {
          primary: "#35a7d8",
          secondary: "#ffc4d6",
          tertiary: "#ffe27a",
          surface: "#f7fcff"
        }
      }),
      true
    );

    const surface = props.get("--md-sys-color-surface")!;
    const container = props.get("--md-sys-color-surface-container")!;
    const ink = props.get("--reader-ink")!;
    const muted = props.get("--reader-muted")!;

    expect(surface).toBe("#f7fcff");
    expect(props.get("--reader-bg")).toBe("#f7fcff");
    expect(root.dataset.themeMode).toBe("light");
    expect(props.get("color-scheme")).toBe("light");
    expect(props.get("--md-sys-color-on-surface")).toBe(ink);
    expect(props.get("--md-sys-color-on-surface-variant")).toBe(muted);
    expect(props.get("--cover-shade")).toBe("rgb(15 39 48 / 78%)");
    expect(props.get("--glass-highlight")).toContain("48%");
    expect(props.get("--glass-bg")).toContain(container);
    expect(props.get("--glass-line")).toContain(props.get("--md-sys-color-outline-variant")!);

    expect(contrastRatio(ink, surface)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(muted, surface)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(ink, container)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(muted, container)).toBeGreaterThanOrEqual(4.5);
  });

  it("Audit scenario 2: light mode with dark custom surface #121620 derives dark polarity and >= 4.5:1 text contrast", () => {
    const { root, props } = createFakeRoot();
    applyReaderTheme(
      root,
      prefs({
        themeMode: "light",
        themeSource: "custom",
        customColors: {
          primary: "#35a7d8",
          secondary: "#ffc4d6",
          tertiary: "#ffe27a",
          surface: "#121620"
        }
      }),
      false
    );

    const surface = props.get("--md-sys-color-surface")!;
    const container = props.get("--md-sys-color-surface-container")!;
    const ink = props.get("--reader-ink")!;
    const muted = props.get("--reader-muted")!;

    expect(surface).toBe("#121620");
    expect(root.dataset.themeMode).toBe("dark");
    expect(props.get("color-scheme")).toBe("dark");
    expect(props.get("--cover-shade")).toBe("rgb(4 7 11 / 82%)");
    expect(props.get("--glass-highlight")).toContain("11%");

    expect(contrastRatio(ink, surface)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(muted, surface)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(ink, container)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(muted, container)).toBeGreaterThanOrEqual(4.5);
  });

  it("Audit scenarios 3 & 4: primary button labels meet >= 4.5:1 for #35a7d8, #ffe27a, and mid-luminance primaries", () => {
    const primaries = ["#35a7d8", "#ffe27a", "#ffffff", "#000000", "#767676", "#d97706", "#10b981", "#1d4ed8"];

    for (const primary of primaries) {
      const { root, props } = createFakeRoot();
      applyReaderTheme(
        root,
        prefs({
          themeMode: "light",
          themeSource: "custom",
          customColors: {
            primary,
            secondary: "#ffc4d6",
            tertiary: "#ffe27a",
            surface: "#f7fcff"
          }
        }),
        false
      );

      expect(props.get("--md-sys-color-primary")).toBe(primary);
      const onPrimary = props.get("--md-sys-color-on-primary")!;
      expect(
        contrastRatio(onPrimary, primary),
        `onPrimary ${onPrimary} on primary ${primary}`
      ).toBeGreaterThanOrEqual(4.5);
    }
  });

  it("guarantees >= 4.5:1 body and muted contrast across mid-luminance and extreme custom surfaces", () => {
    const surfaces = ["#000000", "#121620", "#4a5568", "#747474", "#767676", "#888888", "#dce9ee", "#f7fcff", "#ffffff"];

    for (const surface of surfaces) {
      const { root, props } = createFakeRoot();
      applyReaderTheme(
        root,
        prefs({
          themeMode: "dark",
          themeSource: "custom",
          customColors: {
            primary: "#35a7d8",
            secondary: "#ffc4d6",
            tertiary: "#ffe27a",
            surface
          }
        }),
        true
      );

      const ink = props.get("--reader-ink")!;
      const muted = props.get("--reader-muted")!;
      const container = props.get("--md-sys-color-surface-container")!;
      const containerHigh = props.get("--md-sys-color-surface-container-high")!;
      const containerHighest = props.get("--md-sys-color-surface-container-highest")!;

      for (const bg of [surface, container, containerHigh, containerHighest]) {
        expect(contrastRatio(ink, bg), `ink ${ink} on ${bg} (surface ${surface})`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(muted, bg), `muted ${muted} on ${bg} (surface ${surface})`).toBeGreaterThanOrEqual(4.5);
      }
    }
  });

  it("preserves exact user custom hex values for primary, secondary, tertiary, and surface", () => {
    const custom = {
      primary: "#35a7d8",
      secondary: "#a1b2c3",
      tertiary: "#f4d03f",
      surface: "#121620"
    };
    const { root, props } = createFakeRoot();
    applyReaderTheme(root, prefs({ themeMode: "light", themeSource: "custom", customColors: custom }), false);

    expect(props.get("--md-sys-color-primary")).toBe(custom.primary);
    expect(props.get("--md-sys-color-secondary")).toBe(custom.secondary);
    expect(props.get("--md-sys-color-tertiary")).toBe(custom.tertiary);
    expect(props.get("--md-sys-color-surface")).toBe(custom.surface);
    expect(props.get("--reader-bg")).toBe(custom.surface);
    expect(props.get("--reader-paper")).toBe(custom.surface);
  });

  it("keeps book cover seedOverride precedence even when themeSource is custom", () => {
    const { root, props } = createFakeRoot();
    applyReaderTheme(
      root,
      prefs({
        theme: "ramune",
        themeMode: "dark",
        themeSource: "custom",
        customColors: {
          primary: "#ffe27a",
          secondary: "#ffc4d6",
          tertiary: "#ffe27a",
          surface: "#f7fcff"
        }
      }),
      true,
      "#E59A46"
    );

    expect(root.dataset.themeMode).toBe("dark");
    expect(props.get("--md-sys-color-surface")).not.toBe("#f7fcff");
  });

  it("seeds dark-compatible custom colors when switching to custom mode in dark mode", () => {
    expect(isDefaultCustomColors(DEFAULT_CUSTOM_COLORS)).toBe(true);
    expect(
      isDefaultCustomColors({
        ...DEFAULT_CUSTOM_COLORS,
        surface: "#121620"
      })
    ).toBe(false);

    const darkSeeded = deriveCustomColorsForMode(
      prefs({ theme: "ramune", themeMode: "dark", themeSource: "preset" }),
      true
    );
    const { root, props } = createFakeRoot();
    applyReaderTheme(
      root,
      prefs({ theme: "ramune", themeMode: "dark", themeSource: "custom", customColors: darkSeeded }),
      true
    );

    expect(root.dataset.themeMode).toBe("dark");
    expect(contrastRatio(props.get("--reader-ink")!, darkSeeded.surface)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(props.get("--reader-muted")!, darkSeeded.surface)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(props.get("--md-sys-color-on-primary")!, darkSeeded.primary)).toBeGreaterThanOrEqual(4.5);

    const lightSeeded = deriveCustomColorsForMode(
      prefs({ theme: "ramune", themeMode: "light", themeSource: "preset" }),
      false
    );
    const lightRoot = createFakeRoot();
    applyReaderTheme(
      lightRoot.root,
      prefs({ theme: "ramune", themeMode: "light", themeSource: "custom", customColors: lightSeeded }),
      false
    );
    expect(lightRoot.root.dataset.themeMode).toBe("light");
    expect(contrastRatio(lightRoot.props.get("--reader-ink")!, lightSeeded.surface)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(lightRoot.props.get("--md-sys-color-on-primary")!, lightSeeded.primary)).toBeGreaterThanOrEqual(4.5);
  });
});
