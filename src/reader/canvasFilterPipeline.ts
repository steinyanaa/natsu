import type { ResolvedColorScheme } from "./readerGlassTheme";

export type ComicNightFilterMode = "off" | "sepia" | "dim" | "invert";

export interface CanvasFilterInput {
  /** User brightness slider in [0.4, 1.0]. */
  brightness: number;
  /** Whether evening warmth wellness mode is active. */
  eveningWarmth: boolean;
  /** Comic/PDF night filter mode. */
  comicNightFilter: ComicNightFilterMode;
  /** True for comic and PDF readers; false for text/EPUB. */
  isPagedMedia: boolean;
  /** Resolved reader color scheme ("light" | "dark"). */
  colorScheme: ResolvedColorScheme;
}

export interface CanvasFilterOutput {
  /** CSS filter applied to `.reader-canvas-content` (text/EPUB, or non-invert paged media). */
  contentFilter: string;
  /** CSS filter applied exclusively to comic/PDF media (`img` / `canvas`) via `--reader-media-filter`. */
  mediaFilter: string;
  /** Warmth overlay opacity inside `.reader-canvas-container` (0 when disabled). */
  warmthOpacity: number;
  /** Blend mode for the canvas warmth overlay. */
  warmthBlendMode: "multiply" | "soft-light";
  /** Effective brightness factor in [0.4, 1.0] after coordinating filters. */
  effectiveBrightness: number;
}

function clampBrightness(value: number): number {
  if (!Number.isFinite(value)) return 1;
  return Math.max(0.4, Math.min(1, Number(value.toFixed(3))));
}

/**
 * Coordinates brightness dimming, evening warmth, and comic/PDF night filters
 * inside a single canvas color pipeline:
 * - Brightness and filters apply exclusively inside `ReaderCanvasContainer` (never to chrome).
 * - Prevents double-dimming when `brightness < 1` is combined with `comic-night-dim` or `sepia`.
 * - Preserves color accuracy on colored manga covers when `comic-night-invert` is active
 *   by applying `invert(1) hue-rotate(180deg)` only to media elements (`img`/`canvas`),
 *   not the surrounding dark canvas backdrop.
 * - Ensures evening warmth still tints dark presets (`gray`/`night`) via `soft-light`
 *   instead of ineffective `multiply` over pure black.
 */
export function computeCanvasFilterPipeline(input: CanvasFilterInput): CanvasFilterOutput {
  const brightness = clampBrightness(input.brightness);
  const nightFilter: ComicNightFilterMode = input.isPagedMedia ? input.comicNightFilter : "off";

  let effectiveBrightness = brightness;
  const contentParts: string[] = [];
  const mediaParts: string[] = [];

  if (nightFilter === "dim") {
    // Coordinate dim (0.72 baseline at 100% brightness) with brightness slider
    // linearly down to 0.40 so comic pages never double-dim below 0.40.
    effectiveBrightness = Number((0.4 + ((brightness - 0.4) / 0.6) * (0.72 - 0.4)).toFixed(3));
    mediaParts.push(`brightness(${effectiveBrightness})`, "contrast(0.94)");
  } else if (nightFilter === "sepia") {
    // Coordinate sepia (0.88 baseline at 100% brightness) with brightness slider.
    effectiveBrightness = Number((0.4 + ((brightness - 0.4) / 0.6) * (0.88 - 0.4)).toFixed(3));
    mediaParts.push("sepia(0.4)", `brightness(${effectiveBrightness})`, "contrast(0.96)");
  } else if (nightFilter === "invert") {
    // Preserve colored manga artwork hues via hue-rotate(180deg), applied only to
    // page media so dark canvas gutters stay dark.
    effectiveBrightness = Number((0.4 + ((brightness - 0.4) / 0.6) * (0.95 - 0.4)).toFixed(3));
    mediaParts.push("invert(1)", "hue-rotate(180deg)", `brightness(${effectiveBrightness})`);
  } else if (brightness < 0.995) {
    contentParts.push(`brightness(${effectiveBrightness})`);
  }

  // Evening warmth: skip extra warmth when comic sepia is already active to avoid double-warming.
  let warmthOpacity = 0;
  let warmthBlendMode: "multiply" | "soft-light" = "multiply";

  if (input.eveningWarmth && nightFilter !== "sepia") {
    if (input.colorScheme === "dark") {
      // `multiply` over dark backgrounds is nearly invisible; `soft-light` + subtle
      // warmth tint warms dark presets without double-dimming comic pages.
      warmthOpacity = input.isPagedMedia ? 0.08 : 0.1;
      warmthBlendMode = "soft-light";
    } else {
      warmthOpacity = 0.065;
      warmthBlendMode = "multiply";
    }
  }

  return {
    contentFilter: contentParts.length ? contentParts.join(" ") : "none",
    mediaFilter: mediaParts.length ? mediaParts.join(" ") : "none",
    warmthOpacity,
    warmthBlendMode,
    effectiveBrightness
  };
}
