import type { ResolvedColorScheme } from "./readerGlassTheme";

export type EdgeRegion = "top" | "bottom" | "top-right";

/**
 * Computes normalized perceptual luminance (0 = pure black, 1 = pure white)
 * from 8-bit sRGB channels using Rec. 709 coefficients.
 */
export function relativeLuminance(r: number, g: number, b: number): number {
  const clampedR = Math.max(0, Math.min(255, r)) / 255;
  const clampedG = Math.max(0, Math.min(255, g)) / 255;
  const clampedB = Math.max(0, Math.min(255, b)) / 255;
  return 0.2126 * clampedR + 0.7152 * clampedG + 0.0722 * clampedB;
}

/**
 * Computes average normalized luminance from RGBA pixel bytes.
 * Transparent pixels (alpha < 16) are ignored.
 */
export function averageRgbaLuminance(data: Uint8ClampedArray | number[]): number | undefined {
  let sum = 0;
  let count = 0;
  for (let i = 0; i + 3 < data.length; i += 4) {
    if (data[i + 3] < 16) continue;
    sum += relativeLuminance(data[i], data[i + 1], data[i + 2]);
    count += 1;
  }
  return count > 0 ? sum / count : undefined;
}

/**
 * Maps sampled backdrop luminance (0..1) and active glass color scheme to a
 * backing opacity boost in [0, 1].
 * - Dark glass over bright white manga artwork (luminance > 0.55) boosts up to 1.0
 *   so dark glass backing increases opacity and maintains WCAG AA text/icon contrast.
 * - Light glass over dark artwork (luminance < 0.35) boosts up to 1.0 so light glass
 *   stays crisp and legible.
 */
export function computeGlassBackingBoost(
  luminance: number | undefined,
  colorScheme: ResolvedColorScheme
): number {
  if (luminance === undefined || !Number.isFinite(luminance)) {
    return 0;
  }
  const l = Math.max(0, Math.min(1, luminance));

  if (colorScheme === "dark") {
    if (l <= 0.55) return 0;
    return Number(Math.min(1, (l - 0.55) / 0.35).toFixed(3));
  }

  if (l >= 0.35) return 0;
  return Number(Math.min(1, (0.35 - l) / 0.3).toFixed(3));
}

/**
 * Classifies a cover edge luminance as `"light"` or `"dark"` so hover icon buttons
 * on bookshelf covers adapt to bright white vs dark covers.
 */
export function classifyCoverEdgeTone(luminance: number | undefined): "light" | "dark" {
  if (luminance === undefined || !Number.isFinite(luminance)) {
    return "dark";
  }
  return luminance >= 0.62 ? "light" : "dark";
}

let sharedSampleCanvas: HTMLCanvasElement | null = null;

function getSampleCanvas(width: number, height: number): HTMLCanvasElement | null {
  if (typeof document === "undefined") return null;
  if (!sharedSampleCanvas) {
    sharedSampleCanvas = document.createElement("canvas");
  }
  if (sharedSampleCanvas.width !== width) sharedSampleCanvas.width = width;
  if (sharedSampleCanvas.height !== height) sharedSampleCanvas.height = height;
  return sharedSampleCanvas;
}

/**
 * Samples a downscaled edge strip (32x8 px) from an image or canvas element.
 * Returns normalized luminance in [0, 1], or `undefined` if unreadable/tainted.
 */
export function sampleElementEdgeLuminance(
  source: HTMLImageElement | HTMLCanvasElement,
  region: EdgeRegion
): number | undefined {
  const isImage = typeof HTMLImageElement !== "undefined" && source instanceof HTMLImageElement;
  const srcW = isImage ? source.naturalWidth : source.width;
  const srcH = isImage ? source.naturalHeight : source.height;
  if (!srcW || !srcH) return undefined;

  const sampleW = 32;
  const sampleH = 8;
  const canvas = getSampleCanvas(sampleW, sampleH);
  if (!canvas) return undefined;
  const ctx = canvas.getContext("2d", { willReadFrequently: true });
  if (!ctx) return undefined;

  let sx = 0;
  let sy = 0;
  let sw = srcW;
  let sh = Math.max(1, Math.round(srcH * 0.14));

  if (region === "bottom") {
    sy = Math.max(0, srcH - sh);
  } else if (region === "top-right") {
    sw = Math.max(1, Math.round(srcW * 0.45));
    sx = Math.max(0, srcW - sw);
    sh = Math.max(1, Math.round(srcH * 0.22));
  }

  try {
    ctx.clearRect(0, 0, sampleW, sampleH);
    ctx.drawImage(source, sx, sy, sw, sh, 0, 0, sampleW, sampleH);
    const { data } = ctx.getImageData(0, 0, sampleW, sampleH);
    return averageRgbaLuminance(data);
  } catch {
    // Cross-origin tainted canvas or unavailable 2D context
    return undefined;
  }
}
