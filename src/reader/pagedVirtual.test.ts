import { describe, expect, it } from "vitest";
import {
  anchorSpread,
  cumulativeOffsets,
  findSpreadRange,
  findUniformPageRange,
  PAGED_GRID_GAP,
  PAGED_GRID_TOP_PAD
} from "./pagedVirtual";

describe("cumulativeOffsets", () => {
  it("builds prefix sums with a leading zero", () => {
    expect(cumulativeOffsets([100, 200, 50])).toEqual([0, 100, 300, 350]);
  });
  it("handles an empty list", () => {
    expect(cumulativeOffsets([])).toEqual([0]);
  });
  it("preserves webtoon behavior when gap is 0", () => {
    expect(cumulativeOffsets([810, 810, 810], 0)).toEqual([0, 810, 1620, 2430]);
  });
  it("adds gap between items without a trailing gap after the last item", () => {
    expect(cumulativeOffsets([100, 200, 50], 28)).toEqual([0, 128, 356, 406]);
    expect(cumulativeOffsets([100], 28)).toEqual([0, 100]);
  });
  it("produces exact grid start offsets for single and double comic layouts", () => {
    const singleHeight = 1120;
    const singleOffsets = cumulativeOffsets(
      new Array<number>(250).fill(singleHeight),
      PAGED_GRID_GAP
    );
    expect(PAGED_GRID_TOP_PAD + singleOffsets[205]).toBe(
      PAGED_GRID_TOP_PAD + 205 * (singleHeight + PAGED_GRID_GAP)
    );

    const doubleHeight = 640;
    const doubleOffsets = cumulativeOffsets(
      new Array<number>(150).fill(doubleHeight),
      PAGED_GRID_GAP
    );
    expect(PAGED_GRID_TOP_PAD + doubleOffsets[120]).toBe(
      PAGED_GRID_TOP_PAD + 120 * (doubleHeight + PAGED_GRID_GAP)
    );
  });
});

describe("findSpreadRange", () => {
  const offsets = cumulativeOffsets([100, 100, 100, 100, 100]); // [0,100,200,300,400,500]

  it("returns the spreads intersecting the viewport", () => {
    // viewport 150..250 covers spread 1 (100-200) and spread 2 (200-300)
    expect(findSpreadRange(offsets, 150, 250, 0)).toEqual([1, 2]);
  });

  it("includes overscan spreads on each side", () => {
    expect(findSpreadRange(offsets, 250, 250, 1)).toEqual([1, 3]);
  });

  it("clamps to the available spreads", () => {
    expect(findSpreadRange(offsets, -50, 50, 2)).toEqual([0, 2]);
    expect(findSpreadRange(offsets, 480, 9999, 2)).toEqual([2, 4]);
  });

  it("handles variable heights", () => {
    const variable = cumulativeOffsets([50, 400, 50, 300]); // [0,50,450,500,800]
    // viewport 60..120 sits entirely inside the tall spread 1
    expect(findSpreadRange(variable, 60, 120, 0)).toEqual([1, 1]);
  });

  it("returns empty range for no spreads", () => {
    expect(findSpreadRange([0], 0, 100, 0)).toEqual([0, -1]);
  });

  it("keeps spread 204 (single) and spread 119 (double) mounted with gap-aware offsets", () => {
    const viewportHeight = 900;
    const overscan = 4;

    const singleHeight = 1120;
    const singleOffsets = cumulativeOffsets(
      new Array<number>(300).fill(singleHeight),
      PAGED_GRID_GAP
    );
    const singleViewportTop = PAGED_GRID_TOP_PAD + 204 * (singleHeight + PAGED_GRID_GAP);
    const [singleStart, singleEnd] = findSpreadRange(
      singleOffsets,
      singleViewportTop - PAGED_GRID_TOP_PAD,
      singleViewportTop + viewportHeight - PAGED_GRID_TOP_PAD,
      overscan
    );
    expect(singleStart).toBeLessThanOrEqual(204);
    expect(singleEnd).toBeGreaterThanOrEqual(204);
    expect(
      anchorSpread(singleOffsets, singleViewportTop + viewportHeight * 0.35 - PAGED_GRID_TOP_PAD)
    ).toBe(204);

    const doubleHeight = 640;
    const doubleOffsets = cumulativeOffsets(
      new Array<number>(200).fill(doubleHeight),
      PAGED_GRID_GAP
    );
    const doubleViewportTop = PAGED_GRID_TOP_PAD + 119 * (doubleHeight + PAGED_GRID_GAP);
    const [doubleStart, doubleEnd] = findSpreadRange(
      doubleOffsets,
      doubleViewportTop - PAGED_GRID_TOP_PAD,
      doubleViewportTop + viewportHeight - PAGED_GRID_TOP_PAD,
      overscan
    );
    expect(doubleStart).toBeLessThanOrEqual(119);
    expect(doubleEnd).toBeGreaterThanOrEqual(119);
    expect(
      anchorSpread(doubleOffsets, doubleViewportTop + viewportHeight * 0.35 - PAGED_GRID_TOP_PAD)
    ).toBe(119);
  });

  it("lands jumpToPage on the exact target spread with zero gap drift", () => {
    const singleHeight = 1120;
    const viewportHeight = 900;
    const overscan = 4;
    const targetSpread = 199; // page 200 (0-based)
    const offsetsWithGap = cumulativeOffsets(
      new Array<number>(250).fill(singleHeight),
      PAGED_GRID_GAP
    );

    const scrollTop = PAGED_GRID_TOP_PAD + offsetsWithGap[targetSpread];
    const expectedDomTop = PAGED_GRID_TOP_PAD + targetSpread * (singleHeight + PAGED_GRID_GAP);
    expect(scrollTop).toBe(expectedDomTop);

    expect(anchorSpread(offsetsWithGap, scrollTop - PAGED_GRID_TOP_PAD)).toBe(targetSpread);
    expect(
      anchorSpread(offsetsWithGap, scrollTop + viewportHeight * 0.35 - PAGED_GRID_TOP_PAD)
    ).toBe(targetSpread);

    const [start, end] = findSpreadRange(
      offsetsWithGap,
      scrollTop - PAGED_GRID_TOP_PAD,
      scrollTop + viewportHeight - PAGED_GRID_TOP_PAD,
      overscan
    );
    expect(start).toBeLessThanOrEqual(targetSpread);
    expect(end).toBeGreaterThanOrEqual(targetSpread);
  });
});

describe("anchorSpread", () => {
  const offsets = cumulativeOffsets([100, 100, 100, 100]);

  it("finds the spread containing the scroll position", () => {
    expect(anchorSpread(offsets, 0)).toBe(0);
    expect(anchorSpread(offsets, 150)).toBe(1);
    expect(anchorSpread(offsets, 299)).toBe(2);
  });

  it("clamps past the end to the last spread", () => {
    expect(anchorSpread(offsets, 9999)).toBe(3);
  });

  it("clamps negatives to the first spread", () => {
    expect(anchorSpread(offsets, -10)).toBe(0);
  });
});

describe("findUniformPageRange", () => {
  it("keeps deep PDF pages mounted at default scale 1.05 and minimum scale 0.55", () => {
    const viewportHeight = 900;
    const defaultPageHeight = Math.round(1080 * 1.05 + 36);
    const defaultStride = defaultPageHeight + PAGED_GRID_GAP;

    // Page 207 (index 206), scale 1.05, overscan 4
    const [start207, end207] = findUniformPageRange({
      pageCount: 1000,
      pageHeight: defaultPageHeight,
      gap: PAGED_GRID_GAP,
      topPad: PAGED_GRID_TOP_PAD,
      viewportTop: PAGED_GRID_TOP_PAD + 206 * defaultStride,
      viewportHeight,
      overscan: 4
    });
    expect(start207).toBeLessThanOrEqual(206);
    expect(end207).toBeGreaterThanOrEqual(206);

    // Page 1000 (index 999), scale 1.05, overscan 4
    const [start1000, end1000] = findUniformPageRange({
      pageCount: 1000,
      pageHeight: defaultPageHeight,
      gap: PAGED_GRID_GAP,
      topPad: PAGED_GRID_TOP_PAD,
      viewportTop: PAGED_GRID_TOP_PAD + 999 * defaultStride,
      viewportHeight,
      overscan: 4
    });
    expect(start1000).toBeLessThanOrEqual(999);
    expect(end1000).toBe(999);

    // Page 166 (index 165), scale 1.05, overscan 3 (low preload intensity)
    const [start166, end166] = findUniformPageRange({
      pageCount: 300,
      pageHeight: defaultPageHeight,
      gap: PAGED_GRID_GAP,
      topPad: PAGED_GRID_TOP_PAD,
      viewportTop: PAGED_GRID_TOP_PAD + 165 * defaultStride,
      viewportHeight,
      overscan: 3
    });
    expect(start166).toBeLessThanOrEqual(165);
    expect(end166).toBeGreaterThanOrEqual(165);

    // Page 111 (index 110) and page 1000 (index 999) at minimum scale 0.55, overscan 4
    const minPageHeight = Math.round(1080 * 0.55 + 36);
    const minStride = minPageHeight + PAGED_GRID_GAP;

    const [start111, end111] = findUniformPageRange({
      pageCount: 1000,
      pageHeight: minPageHeight,
      gap: PAGED_GRID_GAP,
      topPad: PAGED_GRID_TOP_PAD,
      viewportTop: PAGED_GRID_TOP_PAD + 110 * minStride,
      viewportHeight,
      overscan: 4
    });
    expect(start111).toBeLessThanOrEqual(110);
    expect(end111).toBeGreaterThanOrEqual(110);

    const [startMin1000, endMin1000] = findUniformPageRange({
      pageCount: 1000,
      pageHeight: minPageHeight,
      gap: PAGED_GRID_GAP,
      topPad: PAGED_GRID_TOP_PAD,
      viewportTop: PAGED_GRID_TOP_PAD + 999 * minStride,
      viewportHeight,
      overscan: 4
    });
    expect(startMin1000).toBeLessThanOrEqual(999);
    expect(endMin1000).toBe(999);
  });

  it("handles empty documents, non-positive stride, negative viewport offsets, and end clamping", () => {
    expect(
      findUniformPageRange({
        pageCount: 0,
        pageHeight: 1170,
        gap: PAGED_GRID_GAP,
        topPad: PAGED_GRID_TOP_PAD,
        viewportTop: 0,
        viewportHeight: 900,
        overscan: 4
      })
    ).toEqual([0, -1]);

    expect(
      findUniformPageRange({
        pageCount: 10,
        pageHeight: 0,
        gap: 0,
        topPad: PAGED_GRID_TOP_PAD,
        viewportTop: 0,
        viewportHeight: 900,
        overscan: 4
      })
    ).toEqual([0, -1]);

    // Viewport above topPad clamps start to 0 and keeps page 0 mounted
    expect(
      findUniformPageRange({
        pageCount: 10,
        pageHeight: 1000,
        gap: PAGED_GRID_GAP,
        topPad: PAGED_GRID_TOP_PAD,
        viewportTop: -200,
        viewportHeight: 100,
        overscan: 2
      })
    ).toEqual([0, 2]);

    // End-of-document clamping keeps the final page and trailing overscan mounted
    expect(
      findUniformPageRange({
        pageCount: 10,
        pageHeight: 1000,
        gap: PAGED_GRID_GAP,
        topPad: PAGED_GRID_TOP_PAD,
        viewportTop: 999999,
        viewportHeight: 900,
        overscan: 2
      })
    ).toEqual([7, 9]);
  });
});
