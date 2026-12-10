import { describe, expect, it } from "vitest";
import { computeCanvasFilterPipeline } from "./canvasFilterPipeline";

describe("computeCanvasFilterPipeline", () => {
  it("returns no filters at 100% brightness with warmth and night filters off", () => {
    const result = computeCanvasFilterPipeline({
      brightness: 1,
      eveningWarmth: false,
      comicNightFilter: "off",
      isPagedMedia: false,
      colorScheme: "light"
    });
    expect(result.contentFilter).toBe("none");
    expect(result.mediaFilter).toBe("none");
    expect(result.warmthOpacity).toBe(0);
    expect(result.effectiveBrightness).toBe(1);
  });

  it("applies brightness dimming to contentFilter when no comic night filter is active", () => {
    const result = computeCanvasFilterPipeline({
      brightness: 0.4,
      eveningWarmth: false,
      comicNightFilter: "off",
      isPagedMedia: true,
      colorScheme: "dark"
    });
    expect(result.contentFilter).toBe("brightness(0.4)");
    expect(result.mediaFilter).toBe("none");
    expect(result.effectiveBrightness).toBe(0.4);
  });

  it("coordinates comic-night-dim with brightness without double-dimming below 0.4", () => {
    const atFull = computeCanvasFilterPipeline({
      brightness: 1,
      eveningWarmth: false,
      comicNightFilter: "dim",
      isPagedMedia: true,
      colorScheme: "dark"
    });
    expect(atFull.effectiveBrightness).toBe(0.72);
    expect(atFull.contentFilter).toBe("none");
    expect(atFull.mediaFilter).toBe("brightness(0.72) contrast(0.94)");

    const atMin = computeCanvasFilterPipeline({
      brightness: 0.4,
      eveningWarmth: false,
      comicNightFilter: "dim",
      isPagedMedia: true,
      colorScheme: "dark"
    });
    expect(atMin.effectiveBrightness).toBe(0.4);
    expect(atMin.contentFilter).toBe("none");
    expect(atMin.mediaFilter).toBe("brightness(0.4) contrast(0.94)");
  });

  it("preserves hue-rotate(180deg) on mediaFilter only when comic-night-invert is active", () => {
    const result = computeCanvasFilterPipeline({
      brightness: 0.7,
      eveningWarmth: false,
      comicNightFilter: "invert",
      isPagedMedia: true,
      colorScheme: "dark"
    });
    expect(result.contentFilter).toBe("none");
    expect(result.mediaFilter).toContain("invert(1) hue-rotate(180deg)");
    expect(result.effectiveBrightness).toBeGreaterThanOrEqual(0.4);
    expect(result.effectiveBrightness).toBeLessThanOrEqual(0.95);
  });

  it("tints dark presets with soft-light evening warmth and skips double-warming on sepia", () => {
    const darkWarm = computeCanvasFilterPipeline({
      brightness: 0.8,
      eveningWarmth: true,
      comicNightFilter: "off",
      isPagedMedia: false,
      colorScheme: "dark"
    });
    expect(darkWarm.warmthOpacity).toBeGreaterThan(0);
    expect(darkWarm.warmthBlendMode).toBe("soft-light");

    const lightWarm = computeCanvasFilterPipeline({
      brightness: 1,
      eveningWarmth: true,
      comicNightFilter: "off",
      isPagedMedia: false,
      colorScheme: "light"
    });
    expect(lightWarm.warmthOpacity).toBeGreaterThan(0);
    expect(lightWarm.warmthBlendMode).toBe("multiply");

    const sepiaWarm = computeCanvasFilterPipeline({
      brightness: 1,
      eveningWarmth: true,
      comicNightFilter: "sepia",
      isPagedMedia: true,
      colorScheme: "dark"
    });
    expect(sepiaWarm.warmthOpacity).toBe(0);
    expect(sepiaWarm.mediaFilter).toContain("sepia(0.4)");
  });
});
