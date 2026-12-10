/// <reference types="node" />
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { contrastRatio, getPresetTokens } from "../designSystem";
import type { ReaderPreferences, ThemeName } from "../types";

type ReaderColorPreset = ReaderPreferences["readerColorPreset"];

const readerCss = readFileSync(new URL("./reader.css", import.meta.url), "utf8");
const baseCss = readFileSync(new URL("./base.css", import.meta.url), "utf8");

const APP_THEMES: ReadonlyArray<{ theme: ThemeName; isDark: boolean }> = [
  { theme: "ramune", isDark: false },
  { theme: "seaside", isDark: false },
  { theme: "natsumatsuri", isDark: true },
  { theme: "google-night", isDark: true }
];

const READER_PRESETS: ReadonlyArray<Exclude<ReaderColorPreset, "default">> = [
  "paper",
  "quiet",
  "gray",
  "night"
];

const EXPECTED_POLARITY: Record<Exclude<ReaderColorPreset, "default">, "light" | "dark"> = {
  paper: "light",
  quiet: "light",
  gray: "dark",
  night: "dark"
};

const REQUIRED_PRESET_TOKENS = [
  "--reader-bg",
  "--reader-ink",
  "--reader-muted",
  "--reader-paper",
  "--reader-accent",
  "--reader-warm",
  "--md-sys-color-primary",
  "--md-sys-color-on-primary",
  "--md-sys-color-surface",
  "--md-sys-color-surface-container-lowest",
  "--md-sys-color-surface-container",
  "--md-sys-color-surface-container-high",
  "--md-sys-color-surface-container-highest",
  "--md-sys-color-surface-variant",
  "--md-sys-color-outline",
  "--md-sys-color-outline-variant",
  "--md-sys-color-on-surface",
  "--md-sys-color-on-surface-variant",
  "--md-sys-color-error",
  "--md-sys-color-on-error",
  "--reader-danger",
  "--segmented-indicator-bg",
  "--segmented-indicator-shadow",
  "--glass-bg",
  "--glass-line",
  "--glass-specular-rim",
  "--glass-highlight",
  "--glass-tier-toolbar-bg",
  "--glass-tier-toolbar-opaque",
  "--glass-tier-toolbar-wash",
  "--glass-tier-sheet-bg",
  "--glass-tier-sheet-opaque",
  "--glass-tier-sheet-wash",
  "--glass-tier-modal-bg",
  "--glass-tier-modal-opaque",
  "--glass-tier-modal-wash"
] as const;

function extractRuleBody(css: string, selector: string): string {
  const escaped = selector.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const match = css.match(new RegExp(`${escaped}\\s*\\{([^}]*)\\}`));
  if (!match) {
    throw new Error(`Could not find CSS rule for selector: ${selector}`);
  }
  return match[1];
}

function parseDeclarations(ruleBody: string): Map<string, string> {
  const map = new Map<string, string>();
  for (const rawLine of ruleBody.split(";")) {
    const line = rawLine.trim();
    if (!line || line.startsWith("/*")) continue;
    const colon = line.indexOf(":");
    if (colon === -1) continue;
    const prop = line.slice(0, colon).trim();
    const val = line.slice(colon + 1).trim();
    map.set(prop, val);
  }
  return map;
}

describe("reader-shell preset token boundary", () => {
  it("sets color: var(--reader-ink) on .reader-shell", () => {
    const shellDecls = parseDeclarations(extractRuleBody(readerCss, ".reader-shell"));
    expect(shellDecls.get("color")).toBe("var(--reader-ink)");
  });

  it("defines color-scheme and full Material + Glass token boundary on every paper preset", () => {
    for (const preset of READER_PRESETS) {
      const decls = parseDeclarations(
        extractRuleBody(readerCss, `.reader-shell[data-color-preset="${preset}"]`)
      );
      expect(decls.get("color-scheme"), `${preset} color-scheme`).toBe(EXPECTED_POLARITY[preset]);
      for (const token of REQUIRED_PRESET_TOKENS) {
        expect(decls.get(token), `${preset} missing ${token}`).toBeTruthy();
      }
    }
  });

  it("meets WCAG AA (>= 4.5:1) contrast across all 20 app theme and reader preset pairs", () => {
    const presetDecls = new Map(
      READER_PRESETS.map((preset) => [
        preset,
        parseDeclarations(extractRuleBody(readerCss, `.reader-shell[data-color-preset="${preset}"]`))
      ])
    );

    const allPresets: ReaderColorPreset[] = ["default", ...READER_PRESETS];
    let pairCount = 0;

    for (const { theme, isDark } of APP_THEMES) {
      const appTokens = getPresetTokens(theme, isDark);

      for (const preset of allPresets) {
        pairCount++;
        const resolved =
          preset === "default"
            ? {
                ink: appTokens.primaryInk,
                muted: appTokens.mutedInk,
                accent: appTokens.accent,
                onPrimary: appTokens.onAccent,
                surfaces: [
                  appTokens.canvasBackground,
                  appTokens.paperSurface,
                  appTokens.elevatedOverlay,
                  appTokens.elevatedOverlayHigh,
                  appTokens.elevatedOverlayHighest
                ]
              }
            : (() => {
                const decls = presetDecls.get(preset)!;
                return {
                  ink: decls.get("--md-sys-color-on-surface")!,
                  muted: decls.get("--md-sys-color-on-surface-variant")!,
                  accent: decls.get("--md-sys-color-primary")!,
                  onPrimary: decls.get("--md-sys-color-on-primary")!,
                  surfaces: [
                    decls.get("--reader-bg")!,
                    decls.get("--md-sys-color-surface")!,
                    decls.get("--md-sys-color-surface-container")!,
                    decls.get("--md-sys-color-surface-container-high")!,
                    decls.get("--md-sys-color-surface-container-highest")!
                  ]
                };
              })();

        for (const surface of resolved.surfaces) {
          expect(
            contrastRatio(resolved.ink, surface),
            `${theme} + ${preset}: ink (${resolved.ink}) on ${surface}`
          ).toBeGreaterThanOrEqual(4.5);
          expect(
            contrastRatio(resolved.muted, surface),
            `${theme} + ${preset}: muted (${resolved.muted}) on ${surface}`
          ).toBeGreaterThanOrEqual(4.5);
          if (preset !== "default") {
            expect(
              contrastRatio(resolved.accent, surface),
              `${theme} + ${preset}: accent (${resolved.accent}) on ${surface}`
            ).toBeGreaterThanOrEqual(4.5);
          }
        }

        expect(
          contrastRatio(resolved.accent, resolved.surfaces[1]),
          `${theme} + ${preset}: accent (${resolved.accent}) on surface (${resolved.surfaces[1]})`
        ).toBeGreaterThanOrEqual(4.5);

        expect(
          contrastRatio(resolved.onPrimary, resolved.accent),
          `${theme} + ${preset}: onPrimary on primary`
        ).toBeGreaterThanOrEqual(4.5);
      }
    }

    expect(pairCount).toBe(20);
  });

  it("avoids hardcoded white color-mixes in shared controls (.segmented-indicator and .dialog-text-input)", () => {
    const segmentedBody = extractRuleBody(baseCss, ".segmented-indicator");
    expect(segmentedBody).not.toMatch(/color-mix\([^)]*\bwhite\b/i);

    const dialogInputBody = extractRuleBody(readerCss, ".dialog-text-input");
    expect(dialogInputBody).not.toMatch(/color-mix\([^)]*\bwhite\b/i);
  });
});
