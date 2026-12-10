import { describe, expect, it } from "vitest";
import {
  clampDictionaryPopoverPosition,
  clampScrubberTooltipLeft,
  clampSelectionMenuPosition,
  readerContainsSelectionNode,
  shouldShowDictionaryAction
} from "./selectionMenuState";

describe("readerContainsSelectionNode", () => {
  it("accepts selections inside the reader scroller", () => {
    const node = {} as Node;
    const scroller = { contains: (candidate: Node) => candidate === node } as HTMLElement;

    expect(readerContainsSelectionNode(scroller, node)).toBe(true);
  });

  it("rejects selections outside or without a reader scroller", () => {
    const node = {} as Node;
    const scroller = { contains: () => false } as unknown as HTMLElement;

    expect(readerContainsSelectionNode(scroller, node)).toBe(false);
    expect(readerContainsSelectionNode(null, node)).toBe(false);
    expect(readerContainsSelectionNode(scroller, null)).toBe(false);
  });
});

describe("shouldShowDictionaryAction", () => {
  it("requires the dictionary preference and non-empty selected text", () => {
    expect(shouldShowDictionaryAction(true, " 夏目 ")).toBe(true);
    expect(shouldShowDictionaryAction(false, "夏目")).toBe(false);
    expect(shouldShowDictionaryAction(true, "   ")).toBe(false);
  });
});

describe("clampSelectionMenuPosition", () => {
  it("keeps the menu inside the viewport", () => {
    expect(clampSelectionMenuPosition({ left: -80, top: -20, width: 20 }, { width: 320 })).toEqual({
      x: 8,
      y: 8
    });
    expect(clampSelectionMenuPosition({ left: 290, top: 80, width: 40 }, { width: 320 })).toEqual({
      x: 112,
      y: 24
    });
  });
});

describe("clampDictionaryPopoverPosition", () => {
  it("places the popover above the selection when there is sufficient top space", () => {
    expect(
      clampDictionaryPopoverPosition(
        { left: 400, top: 300, bottom: 324, width: 60 },
        { width: 1000, height: 800 },
        { width: 320, height: 180, margin: 8, gap: 10 }
      )
    ).toEqual({
      x: 270,
      y: 110,
      placement: "above"
    });
  });

  it("flips below the selection near the top edge and clamps horizontally", () => {
    expect(
      clampDictionaryPopoverPosition(
        { left: 20, top: 40, bottom: 64, width: 40 },
        { width: 1000, height: 800 },
        { width: 320, height: 180, margin: 8, gap: 10 }
      )
    ).toEqual({
      x: 8,
      y: 74,
      placement: "below"
    });
  });

  it("clamps horizontally inside the right viewport margin", () => {
    expect(
      clampDictionaryPopoverPosition(
        { left: 920, top: 260, bottom: 284, width: 60 },
        { width: 1000, height: 800 },
        { width: 320, height: 180, margin: 8, gap: 10 }
      )
    ).toEqual({
      x: 672,
      y: 70,
      placement: "above"
    });
  });

  it("clamps vertically inside a short viewport when flipped below", () => {
    expect(
      clampDictionaryPopoverPosition(
        { left: 200, top: 100, bottom: 130, width: 40 },
        { width: 640, height: 240 },
        { width: 320, height: 180, margin: 8, gap: 10 }
      )
    ).toEqual({
      x: 60,
      y: 52,
      placement: "below"
    });
  });
});

describe("clampScrubberTooltipLeft", () => {
  it("clamps tooltips and 124px comic previews within track edges at 0% and 100%", () => {
    expect(clampScrubberTooltipLeft(0, 500, 124)).toBe(62);
    expect(clampScrubberTooltipLeft(1, 500, 124)).toBe(438);
    expect(clampScrubberTooltipLeft(0.5, 500, 124)).toBe(250);
  });

  it("centers tooltips that are wider than the track and handles zero track width", () => {
    expect(clampScrubberTooltipLeft(0, 100, 160)).toBe(50);
    expect(clampScrubberTooltipLeft(1, 100, 160)).toBe(50);
    expect(clampScrubberTooltipLeft(0.5, 0, 124)).toBe(0);
  });

  it("clamps out-of-range ratios before computing pixel offset", () => {
    expect(clampScrubberTooltipLeft(-0.5, 400, 80)).toBe(40);
    expect(clampScrubberTooltipLeft(1.5, 400, 80)).toBe(360);
  });
});
