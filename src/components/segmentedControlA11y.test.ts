import { describe, expect, it } from "vitest";
import {
  nextSegmentedIndex,
  segmentedControlLabel,
  segmentedNextIndex,
  segmentedOptionA11y
} from "./segmentedControlA11y";

describe("segmented control a11y helpers", () => {
  it("marks the selected option as the checked radio and active tab stop", () => {
    expect(segmentedOptionA11y("paged", "paged", 1, 1)).toEqual({
      ariaChecked: true,
      tabIndex: 0
    });
  });

  it("keeps non-selected options out of the tab sequence", () => {
    expect(segmentedOptionA11y("scroll", "paged", 0, 1)).toEqual({
      ariaChecked: false,
      tabIndex: -1
    });
  });

  it("falls back to a stable group label", () => {
    expect(segmentedControlLabel()).toBe("选项");
    expect(segmentedControlLabel("阅读模式")).toBe("阅读模式");
  });

  it("moves forward and wraps around on ArrowRight and ArrowDown", () => {
    expect(segmentedNextIndex(0, 4, "ArrowRight")).toBe(1);
    expect(segmentedNextIndex(3, 4, "ArrowRight")).toBe(0);
    expect(segmentedNextIndex(3, 4, "ArrowDown")).toBe(0);
  });

  it("moves backward and wraps around on ArrowLeft and ArrowUp", () => {
    expect(segmentedNextIndex(2, 4, "ArrowLeft")).toBe(1);
    expect(segmentedNextIndex(0, 4, "ArrowLeft")).toBe(3);
    expect(segmentedNextIndex(0, 4, "ArrowUp")).toBe(3);
  });

  it("jumps to start and end on Home and End", () => {
    expect(segmentedNextIndex(2, 4, "Home")).toBe(0);
    expect(segmentedNextIndex(0, 4, "End")).toBe(3);
  });

  it("ignores unhandled keys and empty option lists", () => {
    expect(segmentedNextIndex(1, 4, "Enter")).toBeNull();
    expect(segmentedNextIndex(1, 4, " ")).toBeNull();
    expect(segmentedNextIndex(0, 0, "ArrowRight")).toBeNull();
  });

  it("navigates across radio options with arrow, Home, and End keys", () => {
    expect(nextSegmentedIndex(0, 2, "ArrowRight")).toBe(1);
    expect(nextSegmentedIndex(1, 2, "ArrowRight")).toBe(0);
    expect(nextSegmentedIndex(0, 2, "ArrowLeft")).toBe(1);
    expect(nextSegmentedIndex(1, 3, "ArrowUp")).toBe(0);
    expect(nextSegmentedIndex(0, 3, "ArrowDown")).toBe(1);
    expect(nextSegmentedIndex(2, 3, "Home")).toBe(0);
    expect(nextSegmentedIndex(0, 3, "End")).toBe(2);
    expect(nextSegmentedIndex(0, 2, "Enter")).toBeNull();
  });
});
