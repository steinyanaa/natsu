import { describe, expect, it } from "vitest";
import {
  clampPageBrightness,
  composePageColorTransform,
  isEveningWarmthActive
} from "./pageColorTransform";

describe("composePageColorTransform", () => {
  it("returns neutral filter when brightness is 100%, evening is off, and night filter is off", () => {
    const result = composePageColorTransform({
      brightness: 1,
      eveningWarmth: false,
      comicNightFilter: "off",
      paneKind: "comic"
    });
    expect(result.cssFilter).toBe("none");
    expect(result.hasActiveTransform).toBe(false);
    expect(result.brightnessPercent).toBe(100);
  });

  it("clamps brightness to [0.4, 1.0]", () => {
    expect(clampPageBrightness(0.1)).toBe(0.4);
    expect(clampPageBrightness(1.4)).toBe(1.0);
    expect(clampPageBrightness(Number.NaN)).toBe(1.0);

    const dimmed = composePageColorTransform({
      brightness: 0.7,
      eveningWarmth: false,
      comicNightFilter: "off",
      paneKind: "comic"
    });
    expect(dimmed.cssFilter).toBe("brightness(0.7)");
    expect(dimmed.brightnessPercent).toBe(70);
    expect(dimmed.hasActiveTransform).toBe(true);
  });

  it("composes comic night filter, evening warmth, and brightness for comic and pdf panes", () => {
    const comicSepia = composePageColorTransform({
      brightness: 0.7,
      eveningWarmth: true,
      comicNightFilter: "sepia",
      paneKind: "comic"
    });
    expect(comicSepia.cssFilter).toContain("sepia(0.4)");
    expect(comicSepia.cssFilter).toContain("sepia(0.14)");
    expect(comicSepia.cssFilter).toContain("brightness(0.7)");

    const pdfInvert = composePageColorTransform({
      brightness: 0.8,
      eveningWarmth: false,
      comicNightFilter: "invert",
      paneKind: "pdf"
    });
    expect(pdfInvert.cssFilter).toBe("invert(1) hue-rotate(180deg) brightness(0.95) brightness(0.8)");

    const pdfDim = composePageColorTransform({
      brightness: 1,
      eveningWarmth: false,
      comicNightFilter: "dim",
      paneKind: "pdf"
    });
    expect(pdfDim.cssFilter).toBe("brightness(0.72) contrast(0.94)");
  });

  it("isolates text panes from comicNightFilter while preserving brightness and evening warmth", () => {
    const textTransform = composePageColorTransform({
      brightness: 0.75,
      eveningWarmth: true,
      comicNightFilter: "invert",
      paneKind: "text"
    });
    expect(textTransform.cssFilter).not.toContain("invert");
    expect(textTransform.cssFilter).toContain("sepia(0.14)");
    expect(textTransform.cssFilter).toContain("brightness(0.75)");
  });
});

describe("isEveningWarmthActive", () => {
  it("returns false when evening mode is disabled", () => {
    expect(
      isEveningWarmthActive(
        {
          pomodoroEnabled: false,
          pomodoroMinutes: 25,
          eveningModeEnabled: false,
          eveningModeStart: "20:00",
          eveningModeEnd: "06:00",
          showDailySummary: true
        },
        new Date(2026, 0, 1, 22, 0)
      )
    ).toBe(false);
  });

  it("handles overnight evening windows crossing midnight", () => {
    const wellness = {
      pomodoroEnabled: false,
      pomodoroMinutes: 25,
      eveningModeEnabled: true,
      eveningModeStart: "20:00",
      eveningModeEnd: "06:00",
      showDailySummary: true
    };
    expect(isEveningWarmthActive(wellness, new Date(2026, 0, 1, 21, 30))).toBe(true);
    expect(isEveningWarmthActive(wellness, new Date(2026, 0, 1, 2, 15))).toBe(true);
    expect(isEveningWarmthActive(wellness, new Date(2026, 0, 1, 14, 0))).toBe(false);
  });

  it("handles same-day evening windows", () => {
    const wellness = {
      pomodoroEnabled: false,
      pomodoroMinutes: 25,
      eveningModeEnabled: true,
      eveningModeStart: "18:00",
      eveningModeEnd: "23:00",
      showDailySummary: true
    };
    expect(isEveningWarmthActive(wellness, new Date(2026, 0, 1, 19, 0))).toBe(true);
    expect(isEveningWarmthActive(wellness, new Date(2026, 0, 1, 23, 30))).toBe(false);
  });
});
