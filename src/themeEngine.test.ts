import { describe, expect, it } from "vitest";
import { applyReaderTheme, resolveSeed } from "./themeEngine";
import type { ReaderPreferences, ThemeCustomColors, ThemeName } from "./types";

const REQUIRED_M3_TOKENS = [
  "--md-sys-color-primary",
  "--md-sys-color-on-primary",
  "--md-sys-color-primary-rgb",
  "--md-sys-color-secondary",
  "--md-sys-color-secondary-container",
  "--md-sys-color-tertiary",
  "--md-sys-color-surface",
  "--md-sys-color-on-surface",
  "--md-sys-color-surface-variant",
  "--md-sys-color-on-surface-variant",
  "--md-sys-color-surface-container-lowest",
  "--md-sys-color-surface-container",
  "--md-sys-color-surface-container-high",
  "--md-sys-color-surface-container-highest",
  "--md-sys-color-outline",
  "--md-sys-color-outline-variant",
  "--md-sys-color-error",
  "--md-sys-color-inverse-surface",
  "--md-sys-color-inverse-on-surface"
] as const;

function prefs(patch: Partial<ReaderPreferences>): ReaderPreferences {
  return {
    theme: "ramune",
    themeMode: "light",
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
  return { element, properties, dataset };
}

function hexToRgb(hex: string): [number, number, number] {
  const clean = hex.trim().replace(/^#/, "");
  if (!/^[0-9a-f]{6}$/i.test(clean)) {
    throw new Error(`Expected 6-digit hex color, received: ${hex}`);
  }
  return [
    parseInt(clean.slice(0, 2), 16),
    parseInt(clean.slice(2, 4), 16),
    parseInt(clean.slice(4, 6), 16)
  ];
}

function relativeLuminance(hex: string): number {
  const [r, g, b] = hexToRgb(hex).map((c) => {
    const s = c / 255;
    return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

function contrastRatio(hexA: string, hexB: string): number {
  const lumA = relativeLuminance(hexA);
  const lumB = relativeLuminance(hexB);
  const lighter = Math.max(lumA, lumB);
  const darker = Math.min(lumA, lumB);
  return (lighter + 0.05) / (darker + 0.05);
}

function assertThemeTokensAndContrast(
  properties: Map<string, string>,
  isDark: boolean,
  label: string
) {
  for (const token of REQUIRED_M3_TOKENS) {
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

  const [r, g, b] = hexToRgb(primary);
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
  const presets: ThemeName[] = ["ramune", "seaside", "natsumatsuri", "google-night"];

  for (const theme of presets) {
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
