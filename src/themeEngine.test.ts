import { describe, expect, it, vi } from "vitest";

// Mock the material-color-utilities package which has a broken internal import in test env
vi.mock("@material/material-color-utilities", () => ({
  argbFromHex: (hex: string) => parseInt(hex.replace("#", ""), 16),
  hexFromArgb: (argb: number) => "#" + argb.toString(16).padStart(6, "0"),
  themeFromSourceColor: () => ({
    schemes: { light: { primary: 0, secondary: 0, tertiary: 0, surface: 0, background: 0, onSurface: 0, onPrimary: 0, outlineVariant: 0, onSurfaceVariant: 0 }, dark: { primary: 0, secondary: 0, tertiary: 0, surface: 0, background: 0, onSurface: 0, onPrimary: 0, outlineVariant: 0, onSurfaceVariant: 0 } },
    palettes: { neutral: { tone: () => 0 } },
  }),
  sourceColorFromImage: async () => 0,
}));

import { applyReaderTheme, computeFocusTokens, contrastRatio, resolveSeed } from "./themeEngine";
import type { ReaderPreferences } from "./types";

function prefs(patch: Partial<ReaderPreferences>): ReaderPreferences {
  return patch as ReaderPreferences;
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

describe("computeFocusTokens", () => {
  it("achieves at least 3:1 contrast against halo and surfaces for light and dark themes", () => {
    const cases: Array<[string, string, string, boolean]> = [
      ["#35a7d8", "#f7fcff", "#eef8fc", false], // ramune light
      ["#2c9c87", "#f8fff9", "#edf8f3", false], // seaside light
      ["#ffb64d", "#101831", "#202b52", true],  // natsumatsuri dark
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
      { name: "natsumatsuri", color: "#ffc56b", halo: "#101831", surfaces: ["#101831", "#17203f", "#202b52"] },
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
