/// <reference types="node" />
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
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
  return { element, root: element, properties, props: properties, dataset };
}

const srcDir = path.dirname(fileURLToPath(import.meta.url));

function collectFiles(dir: string, predicate: (filePath: string) => boolean): string[] {
  const results: string[] = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      results.push(...collectFiles(fullPath, predicate));
    } else if (predicate(fullPath)) {
      results.push(fullPath);
    }
  }
  return results;
}

function collectReferencedMdTokens(): string[] {
  const cssFiles = collectFiles(path.join(srcDir, "styles"), (f) => f.endsWith(".css"));
  const tsxFiles = collectFiles(srcDir, (f) => f.endsWith(".tsx"));
  const tokens = new Set<string>();
  const varRefRegex = /var\(\s*(--md-sys-color-[a-z0-9-]+)/g;

  for (const file of [...cssFiles, ...tsxFiles]) {
    const content = fs.readFileSync(file, "utf8");
    for (const match of content.matchAll(varRefRegex)) {
      tokens.add(match[1]);
    }
  }

  return [...tokens].sort();
}

function extractStaticThemeTokens(baseCss: string, themeId: string): Map<string, string> {
  const escapedId = themeId.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const blockRegex = new RegExp(`:root\\[data-theme="${escapedId}"\\]\\s*\\{([^}]*)\\}`);
  const match = baseCss.match(blockRegex);
  if (!match) {
    throw new Error(`Static theme block for "${themeId}" not found in src/styles/base.css`);
  }
  const tokens = new Map<string, string>();
  for (const decl of match[1].matchAll(/(--md-sys-color-[a-z0-9-]+)\s*:\s*([^;]+);/g)) {
    const value = decl[2].trim();
    if (value) {
      tokens.set(decl[1], value);
    }
  }
  return tokens;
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
      it(`enforces AA contrast on derived tokens for custom mode (${name}, ${mode})`, () => {
        const { element, properties } = createFakeRoot();
        applyReaderTheme(element, prefs({ themeMode: mode, themeSource: "custom", customColors: colors }), false);
        const label = `custom:${name}:${mode}`;

        for (const token of REQUIRED_MD_TOKENS) {
          expect(properties.get(token), `${label} missing ${token}`).toBeTruthy();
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

        expect(contrastRatio(onSurface, surface), `${label} onSurface/surface`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(onSurface, surfaceContainer), `${label} onSurface/surfaceContainer`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(onSurface, surfaceContainerHigh), `${label} onSurface/surfaceContainerHigh`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(onSurface, surfaceContainerHighest), `${label} onSurface/surfaceContainerHighest`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(onSurfaceVariant, surface), `${label} onSurfaceVariant/surface`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(onSurfaceVariant, surfaceContainer), `${label} onSurfaceVariant/surfaceContainer`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(onSurfaceVariant, surfaceContainerHigh), `${label} onSurfaceVariant/surfaceContainerHigh`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(onPrimary, primary), `${label} onPrimary/primary`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(error, surface), `${label} error/surface`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(error, surfaceContainer), `${label} error/surfaceContainer`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(error, surfaceContainerHigh), `${label} error/surfaceContainerHigh`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(streak, surface), `${label} streak/surface`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(streak, surfaceContainer), `${label} streak/surfaceContainer`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(inverseOnSurface, inverseSurface), `${label} inverseOnSurface/inverseSurface`).toBeGreaterThanOrEqual(4.5);
        expect(contrastRatio(outline, surface), `${label} outline/surface`).toBeGreaterThanOrEqual(3);
        expect(contrastRatio(outline, surfaceContainer), `${label} outline/surfaceContainer`).toBeGreaterThanOrEqual(3);
      });
    }
  }
});

describe("applyReaderTheme token contract", () => {
  it("emits space-separated --md-sys-color-primary-rgb and all surface/text tokens in custom color mode", () => {
    const { root, props } = createFakeRoot();
    applyReaderTheme(
      root,
      prefs({
        themeMode: "dark",
        themeSource: "custom",
        customColors: {
          primary: "#102030",
          secondary: "#405060",
          tertiary: "#708090",
          surface: "#121314"
        }
      }),
      true
    );

    const primary = props.get("--md-sys-color-primary");
    expect(primary).toMatch(/^#[0-9a-f]{6}$/i);
    const { r, g, b } = hexToRgb(primary!);
    expect(props.get("--md-sys-color-primary-rgb")).toBe(`${r} ${g} ${b}`);
    expect(props.get("--md-sys-color-surface")).toMatch(/^#[0-9a-f]{6}$/i);
    expect(props.get("--md-sys-color-on-surface")).toBeTruthy();
    expect(props.get("--md-sys-color-on-surface-variant")).toBeTruthy();
    expect(props.get("--md-sys-color-surface-container-lowest")).toBeTruthy();
    expect(props.get("--md-sys-color-surface-container")).toBeTruthy();
    expect(props.get("--md-sys-color-surface-container-high")).toBeTruthy();
    expect(props.get("--md-sys-color-surface-container-highest")).toBeTruthy();
    expect(contrastRatio(props.get("--md-sys-color-on-primary")!, primary!)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(props.get("--md-sys-color-on-surface")!, props.get("--md-sys-color-surface")!)).toBeGreaterThanOrEqual(4.5);
  });

  it("defines every --md-sys-color-* token referenced in src/styles/*.css and src/**/*.tsx", () => {
    const referencedTokens = collectReferencedMdTokens();
    expect(referencedTokens.length).toBeGreaterThan(0);

    const runtimeCases: Array<{ label: string; preferences: ReaderPreferences; systemDark: boolean }> = [
      { label: "preset light", preferences: prefs({ theme: "ramune", themeMode: "light", themeSource: "preset" }), systemDark: false },
      { label: "preset dark", preferences: prefs({ theme: "google-night", themeMode: "dark", themeSource: "preset" }), systemDark: true },
      { label: "custom dark", preferences: prefs({ theme: "ramune", themeMode: "dark", themeSource: "custom" }), systemDark: true }
    ];

    for (const { label, preferences, systemDark } of runtimeCases) {
      const { root, props } = createFakeRoot();
      applyReaderTheme(root, preferences, systemDark);
      const missing = referencedTokens.filter((token) => !props.get(token)?.trim());
      expect(missing, `applyReaderTheme (${label}) missing tokens`).toEqual([]);
      expect(props.get("--md-sys-color-primary-rgb")).toMatch(/^\d+ \d+ \d+$/);
    }

    const baseCss = fs.readFileSync(path.join(srcDir, "styles/base.css"), "utf8");
    expect(baseCss).toBeTruthy();
    for (const themeId of ALL_THEMES) {
      const definedTokens = extractStaticThemeTokens(baseCss, themeId);
      const missing = referencedTokens.filter((token) => !definedTokens.has(token));
      expect(missing, `base.css static block "${themeId}" missing tokens`).toEqual([]);
      expect(
        definedTokens.get("--md-sys-color-primary-rgb"),
        `base.css static block "${themeId}" --md-sys-color-primary-rgb must be space-separated`
      ).toMatch(/^\d+ \d+ \d+$/);
    }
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
    const { element: fakeRoot, properties: props } = createFakeRoot();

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
      applyReaderTheme(
        fakeRoot,
        prefs({
          themeSource,
          themeMode: "light",
          ...(themeSource === "custom"
            ? { customColors: { ...DEFAULT_CUSTOM_COLORS, surface: "#f7fcff" } }
            : {})
        }),
        false
      );
      const lightDanger = props.get("--reader-danger");
      const lightStreak = props.get("--reader-streak");
      const lightSegmentedBg = props.get("--segmented-indicator-bg");

      props.clear();
      applyReaderTheme(
        fakeRoot,
        prefs({
          themeSource,
          themeMode: "dark",
          ...(themeSource === "custom"
            ? { customColors: { ...DEFAULT_CUSTOM_COLORS, surface: "#121620" } }
            : {})
        }),
        true
      );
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

  it("adjusts low-contrast custom themes to meet >= 3:1 contrast and preserves high-contrast custom accents", () => {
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
    expect(props.get("--focus-ring-color")).not.toBe("#eaf6fc");
    expect(contrastRatio(props.get("--focus-ring-color")!, props.get("--md-sys-color-surface")!)).toBeGreaterThanOrEqual(3);
    expect(
      contrastRatio(props.get("--focus-ring-color")!, props.get("--md-sys-color-surface-container")!)
    ).toBeGreaterThanOrEqual(3);
    expect(contrastRatio(props.get("--focus-ring-color")!, props.get("--focus-ring-halo")!)).toBeGreaterThanOrEqual(3);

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
    expect(props.get("--focus-ring-color")).not.toBe("#1e222e");
    expect(contrastRatio(props.get("--focus-ring-color")!, props.get("--md-sys-color-surface")!)).toBeGreaterThanOrEqual(3);
    expect(
      contrastRatio(props.get("--focus-ring-color")!, props.get("--md-sys-color-surface-container")!)
    ).toBeGreaterThanOrEqual(3);
    expect(contrastRatio(props.get("--focus-ring-color")!, props.get("--focus-ring-halo")!)).toBeGreaterThanOrEqual(3);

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
    expect(contrastRatio(props.get("--focus-ring-color")!, props.get("--focus-ring-halo")!)).toBeGreaterThanOrEqual(3);
  });
});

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
