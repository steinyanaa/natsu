import { describe, expect, it } from "vitest";
import {
  comicScrubberA11y,
  defaultScrubberPageStep,
  readerScrubberA11y,
  scrubberKeyNextIndex
} from "./scrubberA11y";

describe("scrubberKeyNextIndex", () => {
  it("steps pages in LTR mode with arrows and clamps at boundaries", () => {
    expect(scrubberKeyNextIndex(2, 10, "ArrowRight", { rtl: false })).toBe(3);
    expect(scrubberKeyNextIndex(2, 10, "ArrowLeft", { rtl: false })).toBe(1);
    expect(scrubberKeyNextIndex(0, 10, "ArrowLeft", { rtl: false })).toBe(0);
    expect(scrubberKeyNextIndex(9, 10, "ArrowRight", { rtl: false })).toBe(9);
  });

  it("inverts horizontal arrows in RTL mode while keeping vertical arrows consistent", () => {
    expect(scrubberKeyNextIndex(5, 10, "ArrowLeft", { rtl: true })).toBe(6);
    expect(scrubberKeyNextIndex(5, 10, "ArrowRight", { rtl: true })).toBe(4);
    expect(scrubberKeyNextIndex(5, 10, "ArrowDown", { rtl: true })).toBe(6);
    expect(scrubberKeyNextIndex(5, 10, "ArrowUp", { rtl: true })).toBe(4);
  });

  it("handles PageDown, PageUp, Home, and End", () => {
    expect(defaultScrubberPageStep(100)).toBe(10);
    expect(scrubberKeyNextIndex(10, 100, "PageDown")).toBe(20);
    expect(scrubberKeyNextIndex(10, 100, "PageUp")).toBe(0);
    expect(scrubberKeyNextIndex(42, 100, "Home")).toBe(0);
    expect(scrubberKeyNextIndex(42, 100, "End")).toBe(99);
    expect(scrubberKeyNextIndex(5, 20, "PageDown", { pageStep: 5 })).toBe(10);
  });

  it("returns null for unhandled keys or empty ranges", () => {
    expect(scrubberKeyNextIndex(3, 10, "Enter")).toBeNull();
    expect(scrubberKeyNextIndex(3, 10, " ")).toBeNull();
    expect(scrubberKeyNextIndex(0, 0, "ArrowRight")).toBeNull();
  });
});

describe("comicScrubberA11y", () => {
  it("exposes 1-based slider ARIA values and RTL valuetext", () => {
    expect(comicScrubberA11y(0, 24, false)).toEqual({
      role: "slider",
      tabIndex: 0,
      "aria-label": "页面进度",
      "aria-valuemin": 1,
      "aria-valuemax": 24,
      "aria-valuenow": 1,
      "aria-valuetext": "第 1 / 24 页"
    });

    expect(comicScrubberA11y(4, 24, true)["aria-valuetext"]).toBe("第 5 / 24 页（从右到左）");
  });
});

describe("readerScrubberA11y", () => {
  it("exposes chapter progress slider attributes and descriptive valuetext", () => {
    expect(readerScrubberA11y(2, 12, 0.426, "第三章")).toEqual({
      role: "slider",
      tabIndex: 0,
      "aria-label": "章节进度",
      "aria-valuemin": 0,
      "aria-valuemax": 100,
      "aria-valuenow": 43,
      "aria-valuetext": "第三章（第 3 / 12 章，43%）"
    });
  });

  it("falls back gracefully when chapter label is omitted", () => {
    expect(readerScrubberA11y(0, 5, 0)["aria-valuetext"]).toBe("第 1 / 5 章，0%");
  });
});
