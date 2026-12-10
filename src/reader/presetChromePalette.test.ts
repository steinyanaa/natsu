/// <reference types="node" />
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { contrastRatio } from "../designSystem";
import {
  BOOKSHELF_COVER_HOVER_SCRIM,
  PRESET_CHROME_PALETTES,
  compositeOverBackdrop,
  resolvePresetChromePalette,
  type PresetChromeKey
} from "./presetChromePalette";

const readerCss = readFileSync(new URL("../styles/reader.css", import.meta.url), "utf8");
const libraryCss = readFileSync(new URL("../styles/library.css", import.meta.url), "utf8");

const ALL_PALETTE_KEYS: ReadonlyArray<PresetChromeKey> = [
  "default",
  "default-dark",
  "paper",
  "quiet",
  "gray",
  "night"
];

describe("PresetChromePalette WCAG AA contrast", () => {
  it("resolves all 5 presets (including light & dark default)", () => {
    expect(resolvePresetChromePalette("default", false).id).toBe("default");
    expect(resolvePresetChromePalette("default", true).id).toBe("default-dark");
    expect(resolvePresetChromePalette("paper", true).id).toBe("paper");
    expect(resolvePresetChromePalette("quiet", true).id).toBe("quiet");
    expect(resolvePresetChromePalette("gray", false).id).toBe("gray");
    expect(resolvePresetChromePalette("night", false).id).toBe("night");
  });

  it("enforces >= 4.5:1 contrast for primaryInk, mutedInk, and accent across opaque, over-white, and over-black backdrops", () => {
    for (const key of ALL_PALETTE_KEYS) {
      const p = PRESET_CHROME_PALETTES[key];
      const scrimOverWhite = compositeOverBackdrop(p.scrimBaseHex, p.scrimAlpha, "#FFFFFF");
      const scrimOverBlack = compositeOverBackdrop(p.scrimBaseHex, p.scrimAlpha, "#000000");
      const popoverOverWhite = compositeOverBackdrop(p.popoverBaseHex, p.popoverAlpha, "#FFFFFF");
      const popoverOverBlack = compositeOverBackdrop(p.popoverBaseHex, p.popoverAlpha, "#000000");

      const surfaces = [
        ["scrimOpaque", p.scrimOpaque],
        ["scrimOverWhite", scrimOverWhite],
        ["scrimOverBlack", scrimOverBlack],
        ["popoverOpaque", p.popoverOpaque],
        ["popoverOverWhite", popoverOverWhite],
        ["popoverOverBlack", popoverOverBlack]
      ] as const;

      for (const [surfaceName, bg] of surfaces) {
        expect(
          contrastRatio(p.primaryInk, bg),
          `${key}: primaryInk (${p.primaryInk}) on ${surfaceName} (${bg})`
        ).toBeGreaterThanOrEqual(4.5);

        expect(
          contrastRatio(p.mutedInk, bg),
          `${key}: mutedInk (${p.mutedInk}) on ${surfaceName} (${bg})`
        ).toBeGreaterThanOrEqual(4.5);

        expect(
          contrastRatio(p.accent, bg),
          `${key}: accent (${p.accent}) on ${surfaceName} (${bg})`
        ).toBeGreaterThanOrEqual(4.5);
      }
    }
  });

  it("enforces >= 4.5:1 icon contrast for bookshelf cover hover dark scrim pills over white and black covers", () => {
    const overWhite = compositeOverBackdrop(
      BOOKSHELF_COVER_HOVER_SCRIM.baseHex,
      BOOKSHELF_COVER_HOVER_SCRIM.alpha,
      "#FFFFFF"
    );
    const overBlack = compositeOverBackdrop(
      BOOKSHELF_COVER_HOVER_SCRIM.baseHex,
      BOOKSHELF_COVER_HOVER_SCRIM.alpha,
      "#000000"
    );

    expect(contrastRatio(BOOKSHELF_COVER_HOVER_SCRIM.iconInk, overWhite)).toBeGreaterThanOrEqual(4.5);
    expect(contrastRatio(BOOKSHELF_COVER_HOVER_SCRIM.iconInk, overBlack)).toBeGreaterThanOrEqual(4.5);
    expect(
      contrastRatio(BOOKSHELF_COVER_HOVER_SCRIM.iconInk, BOOKSHELF_COVER_HOVER_SCRIM.opaqueFill)
    ).toBeGreaterThanOrEqual(4.5);
  });

  it("removes window-wide brightness overlay and defines scrim tokens + accessibility fallbacks in CSS", () => {
    expect(readerCss).not.toContain(".reader-brightness-overlay");
    expect(readerCss).toContain("--scrim-fill:");
    expect(readerCss).toContain("--scrim-opaque:");
    expect(readerCss).toContain("--scrim-hairline:");
    expect(readerCss).toContain("prefers-reduced-transparency: reduce");
    expect(readerCss).toContain("prefers-contrast: more");
    expect(libraryCss).toContain("prefers-reduced-transparency: reduce");
    expect(libraryCss).toContain("prefers-contrast: more");
  });
});
