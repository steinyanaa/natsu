import { describe, expect, it } from "vitest";
import { resolveComicScrubberKeyPage } from "./comicScrubberKeyboard";

describe("resolveComicScrubberKeyPage", () => {
  it("steps forward and backward in LTR mode", () => {
    expect(resolveComicScrubberKeyPage("ArrowRight", 2, 10, false)).toBe(3);
    expect(resolveComicScrubberKeyPage("ArrowLeft", 2, 10, false)).toBe(1);
    expect(resolveComicScrubberKeyPage("ArrowDown", 2, 10, false)).toBe(3);
    expect(resolveComicScrubberKeyPage("ArrowUp", 2, 10, false)).toBe(1);
  });

  it("reverses left and right arrows in RTL mode", () => {
    expect(resolveComicScrubberKeyPage("ArrowLeft", 2, 10, true)).toBe(3);
    expect(resolveComicScrubberKeyPage("ArrowRight", 2, 10, true)).toBe(1);
  });

  it("jumps to first and last page on Home and End", () => {
    expect(resolveComicScrubberKeyPage("Home", 5, 10, false)).toBe(0);
    expect(resolveComicScrubberKeyPage("End", 5, 10, false)).toBe(9);
    expect(resolveComicScrubberKeyPage("Home", 5, 10, true)).toBe(0);
    expect(resolveComicScrubberKeyPage("End", 5, 10, true)).toBe(9);
  });

  it("clamps at boundaries and ignores unhandled keys or single-page comics", () => {
    expect(resolveComicScrubberKeyPage("ArrowLeft", 0, 10, false)).toBe(0);
    expect(resolveComicScrubberKeyPage("ArrowRight", 9, 10, false)).toBe(9);
    expect(resolveComicScrubberKeyPage("ArrowLeft", 9, 10, true)).toBe(9);
    expect(resolveComicScrubberKeyPage("ArrowRight", 0, 10, true)).toBe(0);
    expect(resolveComicScrubberKeyPage("Enter", 2, 10, false)).toBeUndefined();
    expect(resolveComicScrubberKeyPage("ArrowRight", 0, 1, false)).toBeUndefined();
  });
});
