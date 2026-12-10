import { blendHex, hexToRgb } from "../designSystem";
import type { ReaderPreferences } from "../types";

export type ReaderColorPreset = ReaderPreferences["readerColorPreset"];
export type PresetChromeKey = ReaderColorPreset | "default-dark";

export interface PresetChromePalette {
  id: PresetChromeKey;
  polarity: "light" | "dark";
  /** Base RGB hex of the translucent scrim bar fill. */
  scrimBaseHex: string;
  /** Alpha of the translucent scrim bar fill (0..1). */
  scrimAlpha: number;
  /** CSS rgba() value for anchored top/bottom scrim bars. */
  scrimFill: string;
  /** 100% opaque surface used when Reduce Transparency or Increase Contrast is active. */
  scrimOpaque: string;
  /** Backdrop blur filter for translucent mode. */
  scrimBlur: string;
  /** Base RGB hex of floating popovers (thumbnail preview, page HUD, tooltips). */
  popoverBaseHex: string;
  /** Alpha of floating popovers (0..1). */
  popoverAlpha: number;
  /** CSS rgba() value for floating popovers. */
  popoverFill: string;
  /** 100% opaque popover surface for Reduce Transparency / Increase Contrast. */
  popoverOpaque: string;
  /** Explicit hairline divider border for anchored scrim bars. */
  hairlineBorder: string;
  /** Explicit popover border. */
  popoverBorder: string;
  /** 1.5px high-contrast border used under Reduce Transparency / Increase Contrast. */
  highContrastBorder: string;
  /** Primary text and active icon ink. */
  primaryInk: string;
  /** Muted secondary label and inactive icon ink. */
  mutedInk: string;
  /** High-contrast accent ink for active states and focus labels. */
  accent: string;
  /** Progress track fill accent. */
  accentFill: string;
  /** Scrubber track background. */
  trackBg: string;
  /** Scrubber thumb fill. */
  handleBg: string;
  /** Scrubber thumb border. */
  handleBorder: string;
}

function toRgba(hex: string, alpha: number): string {
  const { r, g, b } = hexToRgb(hex);
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

/**
 * Deterministic preset-locked scrim chrome palette table for all 5 reader presets
 * (`default` light & dark, `paper`, `quiet`, `gray`, `night`).
 *
 * Chrome bars consume these static tokens directly without any per-frame
 * luminance sampling, guaranteeing zero flicker during rapid manga scrolling.
 */
export const PRESET_CHROME_PALETTES: Record<PresetChromeKey, PresetChromePalette> = {
  default: {
    id: "default",
    polarity: "light",
    scrimBaseHex: "#F2F7FA",
    scrimAlpha: 0.92,
    scrimFill: toRgba("#F2F7FA", 0.92),
    scrimOpaque: "#F2F7FA",
    scrimBlur: "blur(24px) saturate(165%)",
    popoverBaseHex: "#FFFFFF",
    popoverAlpha: 0.96,
    popoverFill: toRgba("#FFFFFF", 0.96),
    popoverOpaque: "#FFFFFF",
    hairlineBorder: "rgba(19, 38, 48, 0.16)",
    popoverBorder: "rgba(19, 38, 48, 0.20)",
    highContrastBorder: "#1D3A4A",
    primaryInk: "#132630",
    mutedInk: "#3D525E",
    accent: "#0B5D80",
    accentFill: "#1B7EA8",
    trackBg: "rgba(19, 38, 48, 0.20)",
    handleBg: "#FFFFFF",
    handleBorder: "#0B5D80"
  },
  "default-dark": {
    id: "default-dark",
    polarity: "dark",
    scrimBaseHex: "#171B24",
    scrimAlpha: 0.90,
    scrimFill: toRgba("#171B24", 0.90),
    scrimOpaque: "#171B24",
    scrimBlur: "blur(24px) saturate(180%)",
    popoverBaseHex: "#171B24",
    popoverAlpha: 0.95,
    popoverFill: toRgba("#171B24", 0.95),
    popoverOpaque: "#171B24",
    hairlineBorder: "rgba(255, 255, 255, 0.14)",
    popoverBorder: "rgba(255, 255, 255, 0.18)",
    highContrastBorder: "#CBD5E1",
    primaryInk: "#E8EAED",
    mutedInk: "#BDC4D1",
    accent: "#9AC2FF",
    accentFill: "#4C8DF6",
    trackBg: "rgba(255, 255, 255, 0.22)",
    handleBg: "#E8EAED",
    handleBorder: "#4C8DF6"
  },
  paper: {
    id: "paper",
    polarity: "light",
    scrimBaseHex: "#F4E6CC",
    scrimAlpha: 0.92,
    scrimFill: toRgba("#F4E6CC", 0.92),
    scrimOpaque: "#F4E6CC",
    scrimBlur: "blur(24px) saturate(160%)",
    popoverBaseHex: "#FFF7E8",
    popoverAlpha: 0.96,
    popoverFill: toRgba("#FFF7E8", 0.96),
    popoverOpaque: "#FFF7E8",
    hairlineBorder: "rgba(115, 83, 28, 0.24)",
    popoverBorder: "rgba(115, 83, 28, 0.28)",
    highContrastBorder: "#5C4114",
    primaryInk: "#241B11",
    mutedInk: "#54422D",
    accent: "#634614",
    accentFill: "#73531C",
    trackBg: "rgba(43, 33, 22, 0.20)",
    handleBg: "#FFFBF2",
    handleBorder: "#73531C"
  },
  quiet: {
    id: "quiet",
    polarity: "light",
    scrimBaseHex: "#EFEAE0",
    scrimAlpha: 0.92,
    scrimFill: toRgba("#EFEAE0", 0.92),
    scrimOpaque: "#EFEAE0",
    scrimBlur: "blur(24px) saturate(155%)",
    popoverBaseHex: "#FFFDF7",
    popoverAlpha: 0.96,
    popoverFill: toRgba("#FFFDF7", 0.96),
    popoverOpaque: "#FFFDF7",
    hairlineBorder: "rgba(95, 89, 81, 0.22)",
    popoverBorder: "rgba(95, 89, 81, 0.26)",
    highContrastBorder: "#4A453F",
    primaryInk: "#1F1F1E",
    mutedInk: "#4E4A44",
    accent: "#4A453F",
    accentFill: "#5F5951",
    trackBg: "rgba(36, 36, 35, 0.18)",
    handleBg: "#FFFFFF",
    handleBorder: "#5F5951"
  },
  gray: {
    id: "gray",
    polarity: "dark",
    scrimBaseHex: "#2A2A2E",
    scrimAlpha: 0.90,
    scrimFill: toRgba("#2A2A2E", 0.90),
    scrimOpaque: "#2A2A2E",
    scrimBlur: "blur(24px) saturate(175%)",
    popoverBaseHex: "#2A2A2E",
    popoverAlpha: 0.95,
    popoverFill: toRgba("#2A2A2E", 0.95),
    popoverOpaque: "#2A2A2E",
    hairlineBorder: "rgba(255, 255, 255, 0.16)",
    popoverBorder: "rgba(255, 255, 255, 0.20)",
    highContrastBorder: "#D6D6DC",
    primaryInk: "#F2F2F5",
    mutedInk: "#C8C8D0",
    accent: "#A8C8FF",
    accentFill: "#5B9BFF",
    trackBg: "rgba(255, 255, 255, 0.22)",
    handleBg: "#F2F2F5",
    handleBorder: "#5B9BFF"
  },
  night: {
    id: "night",
    polarity: "dark",
    scrimBaseHex: "#18181B",
    scrimAlpha: 0.88,
    scrimFill: toRgba("#18181B", 0.88),
    scrimOpaque: "#18181B",
    scrimBlur: "blur(24px) saturate(180%)",
    popoverBaseHex: "#18181B",
    popoverAlpha: 0.94,
    popoverFill: toRgba("#18181B", 0.94),
    popoverOpaque: "#18181B",
    hairlineBorder: "rgba(255, 255, 255, 0.12)",
    popoverBorder: "rgba(255, 255, 255, 0.16)",
    highContrastBorder: "#D4D4DC",
    primaryInk: "#E5E1E4",
    mutedInk: "#C0C6D6",
    accent: "#AAC7FF",
    accentFill: "#3E90FF",
    trackBg: "rgba(255, 255, 255, 0.22)",
    handleBg: "#E5E1E4",
    handleBorder: "#3E90FF"
  }
};

/**
 * Fixed high-contrast dark scrim pill palette for bookshelf cover hover actions
 * so icons stay >= 4.5:1 legible over any cover artwork or app theme.
 */
export const BOOKSHELF_COVER_HOVER_SCRIM = {
  baseHex: "#121216",
  alpha: 0.86,
  fill: toRgba("#121216", 0.86),
  opaqueFill: "#121216",
  iconInk: "#F4F4F6",
  hoverIconInk: "#FFFFFF",
  border: "rgba(255, 255, 255, 0.20)",
  highContrastBorder: "#FFFFFF"
} as const;

/**
 * Resolves the preset-locked chrome palette for a given reader color preset and
 * active app theme polarity (used only when preset === "default").
 */
export function resolvePresetChromePalette(
  preset: ReaderColorPreset,
  appIsDark: boolean
): PresetChromePalette {
  if (preset === "default") {
    return appIsDark ? PRESET_CHROME_PALETTES["default-dark"] : PRESET_CHROME_PALETTES.default;
  }
  return PRESET_CHROME_PALETTES[preset];
}

/**
 * Alpha-composites a translucent hex surface over an opaque backdrop hex
 * for worst-case WCAG contrast verification (e.g., over #FFFFFF and #000000).
 */
export function compositeOverBackdrop(
  surfaceHex: string,
  alpha: number,
  backdropHex: string
): string {
  return blendHex(backdropHex, surfaceHex, alpha);
}
