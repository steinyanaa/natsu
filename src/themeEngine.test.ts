/// <reference types="node" />
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it, vi } from "vitest";

const neutralToneCalls: number[] = [];

// Mock the material-color-utilities package which has a broken internal import in test env
vi.mock("@material/material-color-utilities", () => ({
  argbFromHex: (hex: string) => parseInt(hex.replace("#", ""), 16),
  hexFromArgb: (argb: number) => "#" + argb.toString(16).padStart(6, "0"),
  themeFromSourceColor: () => ({
    schemes: {
      light: {
        primary: 0x006689,
        secondary: 0x4e616d,
        secondaryContainer: 0xd1e5f3,
        tertiary: 0x605a7d,
        surface: 0xfbfcfe,
        surfaceVariant: 0xdce3e9,
        background: 0xfbfcfe,
        onSurface: 0x191c1e,
        onPrimary: 0xffffff,
        outline: 0x71787d,
        outlineVariant: 0xc0c7cd,
        onSurfaceVariant: 0x41484d,
        inverseSurface: 0x2e3133,
        inverseOnSurface: 0xf0f1f3,
        error: 0xba1a1a,
      },
      dark: {
        primary: 0xa8c8ff,
        secondary: 0xbdc7dc,
        secondaryContainer: 0x3e4758,
        tertiary: 0xdbbce1,
        surface: 0x1a1c1e,
        surfaceVariant: 0x43474e,
        background: 0x1a1c1e,
        onSurface: 0xe3e2e6,
        onPrimary: 0x003061,
        outline: 0x8e9199,
        outlineVariant: 0x43474e,
        onSurfaceVariant: 0xc4c6cf,
        inverseSurface: 0xe3e2e6,
        inverseOnSurface: 0x2f3033,
        error: 0xffb4ab,
      },
    },
    palettes: {
      neutral: {
        tone: (t: number) => {
          neutralToneCalls.push(t);
          const v = Math.max(0, Math.min(255, Math.round((t / 100) * 255)));
          return (v << 16) | (v << 8) | v;
        },
      },
    },
  }),
  sourceColorFromImage: async () => 0,
}));

import { applyReaderTheme, resolveSeed } from "./themeEngine";
import type { ReaderPreferences } from "./types";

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
      surface: "#f7fcff",
    },
    ...patch,
  } as ReaderPreferences;
}

function createFakeRoot() {
  const props = new Map<string, string>();
  const root = {
    dataset: {} as Record<string, string>,
    style: {
      setProperty(name: string, value: string) {
        props.set(name, value);
      },
    },
  };
  return { root: root as unknown as HTMLElement, props };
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

function extractStaticThemeTokens(baseCss: string, themeId: string): Set<string> {
  const escapedId = themeId.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const blockRegex = new RegExp(`:root\\[data-theme="${escapedId}"\\]\\s*\\{([^}]*)\\}`);
  const match = baseCss.match(blockRegex);
  if (!match) {
    throw new Error(`Static theme block for "${themeId}" not found in src/styles/base.css`);
  }
  const tokens = new Set<string>();
  for (const decl of match[1].matchAll(/(--md-sys-color-[a-z0-9-]+)\s*:\s*([^;]+);/g)) {
    if (decl[2].trim()) {
      tokens.add(decl[1]);
    }
  }
  return tokens;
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
  it("computes dark surface container levels using M3 tones 4, 12, 17, 22", () => {
    neutralToneCalls.length = 0;
    const { root, props } = createFakeRoot();
    applyReaderTheme(root, prefs({ theme: "google-night", themeMode: "dark" }), true);

    expect(neutralToneCalls).toEqual([4, 12, 17, 22]);
    expect(props.get("--md-sys-color-primary-rgb")).toBe("168 200 255");
    expect(props.get("--md-sys-color-on-surface")).toBe("#e3e2e6");
    expect(props.get("--md-sys-color-on-surface-variant")).toBe("#c4c6cf");
    expect(props.get("--md-sys-color-secondary-container")).toBe("#3e4758");
    expect(props.get("--md-sys-color-outline")).toBe("#8e9199");
    expect(props.get("--md-sys-color-inverse-surface")).toBe("#e3e2e6");
    expect(props.get("--md-sys-color-inverse-on-surface")).toBe("#2f3033");
    expect(props.get("--md-sys-color-surface-variant")).toBe("#43474e");
    expect(props.get("--md-sys-color-error")).toBe("#ffb4ab");
  });

  it("computes light surface container levels using M3 tones 100, 94, 92, 90", () => {
    neutralToneCalls.length = 0;
    const { root, props } = createFakeRoot();
    applyReaderTheme(root, prefs({ theme: "ramune", themeMode: "light" }), false);

    expect(neutralToneCalls).toEqual([100, 94, 92, 90]);
    expect(props.get("--md-sys-color-primary-rgb")).toBe("0 102 137");
    expect(props.get("--md-sys-color-on-surface")).toBe("#191c1e");
    expect(props.get("--md-sys-color-on-surface-variant")).toBe("#41484d");
  });

  it("emits all surface container, text, and primary-rgb tokens in custom color mode", () => {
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
          surface: "#121314",
        },
      }),
      true
    );

    expect(props.get("--md-sys-color-primary")).toBe("#102030");
    expect(props.get("--md-sys-color-primary-rgb")).toBe("16 32 48");
    expect(props.get("--md-sys-color-surface")).toBe("#121314");
    expect(props.get("--md-sys-color-on-surface")).toBe("#e3e2e6");
    expect(props.get("--md-sys-color-on-surface-variant")).toBe("#c4c6cf");
    expect(props.get("--md-sys-color-surface-container-lowest")).toBeTruthy();
    expect(props.get("--md-sys-color-surface-container")).toBeTruthy();
    expect(props.get("--md-sys-color-surface-container-high")).toBeTruthy();
    expect(props.get("--md-sys-color-surface-container-highest")).toBeTruthy();
  });

  it("defines every --md-sys-color-* token referenced in src/styles/*.css and src/**/*.tsx", () => {
    const referencedTokens = collectReferencedMdTokens();
    expect(referencedTokens.length).toBeGreaterThan(0);

    const runtimeCases: Array<{ label: string; preferences: ReaderPreferences; systemDark: boolean }> = [
      { label: "preset light", preferences: prefs({ theme: "ramune", themeMode: "light", themeSource: "preset" }), systemDark: false },
      { label: "preset dark", preferences: prefs({ theme: "google-night", themeMode: "dark", themeSource: "preset" }), systemDark: true },
      { label: "custom dark", preferences: prefs({ theme: "ramune", themeMode: "dark", themeSource: "custom" }), systemDark: true },
    ];

    for (const { label, preferences, systemDark } of runtimeCases) {
      const { root, props } = createFakeRoot();
      applyReaderTheme(root, preferences, systemDark);
      const missing = referencedTokens.filter((token) => !props.get(token)?.trim());
      expect(missing, `applyReaderTheme (${label}) missing tokens`).toEqual([]);
    }

    const baseCss = fs.readFileSync(path.join(srcDir, "styles/base.css"), "utf8");
    expect(baseCss).toBeTruthy();
    const staticThemes = ["ramune", "seaside", "natsumatsuri", "google-night"];
    for (const themeId of staticThemes) {
      const definedTokens = extractStaticThemeTokens(baseCss, themeId);
      const missing = referencedTokens.filter((token) => !definedTokens.has(token));
      expect(missing, `base.css static block "${themeId}" missing tokens`).toEqual([]);
    }
  });
});
