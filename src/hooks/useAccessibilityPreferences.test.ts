import { describe, expect, it } from "vitest";
import { resolveAccessibilityPreferences } from "./useAccessibilityPreferences";

describe("resolveAccessibilityPreferences", () => {
  it("returns false for both flags by default", () => {
    expect(
      resolveAccessibilityPreferences({
        prefersReducedTransparency: false,
        prefersMoreContrast: false,
        forcedColors: false
      })
    ).toEqual({ reduceTransparency: false, increaseContrast: false });
  });

  it("enables reduceTransparency when prefers-reduced-transparency matches", () => {
    expect(
      resolveAccessibilityPreferences({
        prefersReducedTransparency: true,
        prefersMoreContrast: false,
        forcedColors: false
      })
    ).toEqual({ reduceTransparency: true, increaseContrast: false });
  });

  it("enables both reduceTransparency and increaseContrast when prefers-contrast or forced-colors matches", () => {
    expect(
      resolveAccessibilityPreferences({
        prefersReducedTransparency: false,
        prefersMoreContrast: true,
        forcedColors: false
      })
    ).toEqual({ reduceTransparency: true, increaseContrast: true });

    expect(
      resolveAccessibilityPreferences({
        prefersReducedTransparency: false,
        prefersMoreContrast: false,
        forcedColors: true
      })
    ).toEqual({ reduceTransparency: true, increaseContrast: true });
  });
});
