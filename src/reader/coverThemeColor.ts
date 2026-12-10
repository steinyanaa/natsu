import { rgbToHex } from "../designSystem";

const seedCache = new Map<string, string>();

/**
 * Extracts an area-averaged RGB hex seed from a book cover image using an offscreen canvas.
 * Downstream saturation clamping and opacity capping are handled by `clampCoverTintHex`
 * in `src/designSystem.ts` so cover art never reduces toolbar or dialog legibility.
 */
export async function extractSeedFromImage(url: string): Promise<string | undefined> {
  if (!url) return undefined;
  const cached = seedCache.get(url);
  if (cached) return cached;
  try {
    const image = await loadImage(url);
    const hex = extractAreaAverageHex(image);
    if (!hex) return undefined;
    seedCache.set(url, hex);
    return hex;
  } catch {
    return undefined;
  }
}

function extractAreaAverageHex(image: HTMLImageElement): string | undefined {
  if (typeof document === "undefined") return undefined;
  const canvas = document.createElement("canvas");
  const sampleSize = 24;
  canvas.width = sampleSize;
  canvas.height = sampleSize;
  const ctx = canvas.getContext("2d", { willReadFrequently: true });
  if (!ctx) return undefined;

  ctx.drawImage(image, 0, 0, sampleSize, sampleSize);
  const { data } = ctx.getImageData(0, 0, sampleSize, sampleSize);

  let rSum = 0;
  let gSum = 0;
  let bSum = 0;
  let count = 0;

  for (let i = 0; i < data.length; i += 4) {
    const alpha = data[i + 3];
    if (alpha < 128) continue;
    rSum += data[i];
    gSum += data[i + 1];
    bSum += data[i + 2];
    count += 1;
  }

  if (count === 0) return undefined;
  return rgbToHex({
    r: rSum / count,
    g: gSum / count,
    b: bSum / count
  });
}

function loadImage(url: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const image = new Image();
    image.crossOrigin = "anonymous";
    image.onload = () => resolve(image);
    image.onerror = () => reject(new Error("cover image load failed"));
    image.src = url;
  });
}
