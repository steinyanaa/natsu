import type { ComicNightFilter, ReaderPreferences } from "../types";

export type ReaderPaneKind = "comic" | "pdf" | "text";

export interface PageColorTransformInput {
  /** Normalized brightness in [0.4, 1.0]. Defaults to 1.0. */
  brightness: number;
  /** Whether evening warmth comfort mode is currently active. */
  eveningWarmth: boolean;
  /** Night reading filter for comic and PDF page media. Ignored for text panes. */
  comicNightFilter: ComicNightFilter;
  /** Target pane type. */
  paneKind: ReaderPaneKind;
}

export interface PageColorTransformResult {
  /** Single composed CSS filter value ("none" when neutral). */
  cssFilter: string;
  /** Clamped brightness in [0.4, 1.0]. */
  brightness: number;
  /** Integer brightness percentage (40..100) for status display. */
  brightnessPercent: number;
  /** True when any visual transform is active on the page canvas. */
  hasActiveTransform: boolean;
  /** True when evening warmth is composed into the page filter. */
  eveningWarmthActive: boolean;
}

export const MIN_PAGE_BRIGHTNESS = 0.4;
export const MAX_PAGE_BRIGHTNESS = 1.0;

export function clampPageBrightness(brightness: number): number {
  if (!Number.isFinite(brightness)) return MAX_PAGE_BRIGHTNESS;
  return Math.max(MIN_PAGE_BRIGHTNESS, Math.min(MAX_PAGE_BRIGHTNESS, brightness));
}

/**
 * Shared schedule evaluator for evening warmth mode so App and ReaderScreen
 * stay in sync without duplicating time-window math.
 */
export function isEveningWarmthActive(
  wellness?: ReaderPreferences["wellness"],
  now: Date = new Date()
): boolean {
  if (!wellness?.eveningModeEnabled) {
    return false;
  }
  const hhmm = `${String(now.getHours()).padStart(2, "0")}:${String(now.getMinutes()).padStart(2, "0")}`;
  const start = wellness.eveningModeStart ?? "20:00";
  const end = wellness.eveningModeEnd ?? "06:00";
  return start > end ? hhmm >= start || hhmm < end : hhmm >= start && hhmm < end;
}

/**
 * Composes brightness, evening warmth, and comic/PDF night filters into a
 * single per-pane CSS filter string applied strictly inside the page canvas.
 * Chrome layers (top scrim bar, bottom scrim rail, popovers, panels) never
 * consume this transform.
 */
export function composePageColorTransform(
  input: PageColorTransformInput
): PageColorTransformResult {
  const brightness = clampPageBrightness(input.brightness);
  const brightnessPercent = Math.round(brightness * 100);
  const filters: string[] = [];

  // 1. Comic & PDF night filter (never applied to reflow text panes)
  if (input.paneKind === "comic" || input.paneKind === "pdf") {
    switch (input.comicNightFilter) {
      case "sepia":
        filters.push("sepia(0.4)", "brightness(0.88)", "contrast(0.96)");
        break;
      case "dim":
        filters.push("brightness(0.72)", "contrast(0.94)");
        break;
      case "invert":
        filters.push("invert(1)", "hue-rotate(180deg)", "brightness(0.95)");
        break;
      case "off":
      default:
        break;
    }
  }

  // 2. Evening warmth comfort shift (isolated to the page canvas)
  if (input.eveningWarmth) {
    filters.push("sepia(0.14)", "saturate(1.06)", "hue-rotate(-6deg)");
  }

  // 3. Brightness dimming (composed in-pane instead of a window-wide overlay)
  if (brightness < 0.995) {
    filters.push(`brightness(${Number(brightness.toFixed(3))})`);
  }

  const hasActiveTransform = filters.length > 0;
  return {
    cssFilter: hasActiveTransform ? filters.join(" ") : "none",
    brightness,
    brightnessPercent,
    hasActiveTransform,
    eveningWarmthActive: input.eveningWarmth
  };
}
