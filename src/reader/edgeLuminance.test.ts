import { describe, expect, it } from "vitest";
import {
  averageRgbaLuminance,
  classifyCoverEdgeTone,
  computeGlassBackingBoost,
  relativeLuminance
} from "./edgeLuminance";

describe("relativeLuminance", () => {
  it("computes 0 for black and 1 for white", () => {
    expect(relativeLuminance(0, 0, 0)).toBe(0);
    expect(relativeLuminance(255, 255, 255)).toBeCloseTo(1, 5);
  });

  it("weights green more strongly than red and blue", () => {
    const r = relativeLuminance(255, 0, 0);
    const g = relativeLuminance(0, 255, 0);
    const b = relativeLuminance(0, 0, 255);
    expect(g).toBeGreaterThan(r);
    expect(r).toBeGreaterThan(b);
  });
});

describe("averageRgbaLuminance", () => {
  it("averages opaque pixels and ignores transparent pixels", () => {
    const pixels = [
      255, 255, 255, 255, // white
      0, 0, 0, 255,       // black
      255, 0, 0, 0        // transparent (ignored)
    ];
    expect(averageRgbaLuminance(pixels)).toBeCloseTo(0.5, 4);
  });

  it("returns undefined when all pixels are transparent", () => {
    expect(averageRgbaLuminance([255, 255, 255, 0])).toBeUndefined();
  });
});

describe("computeGlassBackingBoost", () => {
  it("increases dark glass backing over bright white manga pages", () => {
    expect(computeGlassBackingBoost(0.2, "dark")).toBe(0);
    expect(computeGlassBackingBoost(0.55, "dark")).toBe(0);
    expect(computeGlassBackingBoost(0.75, "dark")).toBeGreaterThan(0.5);
    expect(computeGlassBackingBoost(0.95, "dark")).toBe(1);
  });

  it("increases light glass backing over dark pages", () => {
    expect(computeGlassBackingBoost(0.8, "light")).toBe(0);
    expect(computeGlassBackingBoost(0.35, "light")).toBe(0);
    expect(computeGlassBackingBoost(0.05, "light")).toBe(1);
  });

  it("returns 0 for undefined luminance", () => {
    expect(computeGlassBackingBoost(undefined, "dark")).toBe(0);
    expect(computeGlassBackingBoost(undefined, "light")).toBe(0);
  });
});

describe("classifyCoverEdgeTone", () => {
  it("classifies bright white covers as light and dark covers as dark", () => {
    expect(classifyCoverEdgeTone(0.9)).toBe("light");
    expect(classifyCoverEdgeTone(0.15)).toBe("dark");
    expect(classifyCoverEdgeTone(undefined)).toBe("dark");
  });
});
