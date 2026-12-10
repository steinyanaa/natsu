import { describe, expect, it } from "vitest";
import { planComicWindow, selectComicExtractionBatch } from "./comicLoadWindow";

const singleSpreads = (n: number) => Array.from({ length: n }, (_, i) => [i]);

describe("planComicWindow", () => {
  it("extracts the visible pages first, nothing yet extracted", () => {
    const plan = planComicWindow({
      spreads: singleSpreads(20),
      currentSpread: 0,
      visibleStart: 0,
      visibleEnd: 2,
      preloadWindow: 0,
      retainPages: 10,
      extracted: []
    });
    expect(plan.extract).toEqual([0, 1, 2]);
    expect(plan.release).toEqual([]);
  });

  it("does not re-extract pages already in hand", () => {
    const plan = planComicWindow({
      spreads: singleSpreads(20),
      currentSpread: 0,
      visibleStart: 0,
      visibleEnd: 2,
      preloadWindow: 0,
      retainPages: 10,
      extracted: [0, 1]
    });
    expect(plan.extract).toEqual([2]);
  });

  it("prefetches ahead and behind the current spread", () => {
    const plan = planComicWindow({
      spreads: singleSpreads(20),
      currentSpread: 5,
      visibleStart: 5,
      visibleEnd: 5,
      preloadWindow: 2,
      retainPages: 10,
      extracted: []
    });
    // visible 5, then ±1, ±2 around it
    expect(plan.extract).toEqual(expect.arrayContaining([3, 4, 5, 6, 7]));
    expect(plan.extract).not.toContain(2);
    expect(plan.extract).not.toContain(8);
  });

  it("releases pages beyond the retain distance that are not wanted", () => {
    const plan = planComicWindow({
      spreads: singleSpreads(40),
      currentSpread: 20,
      visibleStart: 20,
      visibleEnd: 20,
      preloadWindow: 1,
      retainPages: 3,
      extracted: [0, 1, 19, 20, 21, 39]
    });
    // current page 20; retain within 3 → keep 19,20,21; release far ones
    expect(plan.release).toEqual(expect.arrayContaining([0, 1, 39]));
    expect(plan.release).not.toContain(19);
    expect(plan.release).not.toContain(20);
    expect(plan.release).not.toContain(21);
  });

  it("never releases a page that is currently wanted even if far in page-distance", () => {
    // double layout: a wanted spread can contain a page numerically far from current
    const plan = planComicWindow({
      spreads: [[0], [1, 2], [3, 4]],
      currentSpread: 0,
      visibleStart: 0,
      visibleEnd: 2,
      preloadWindow: 0,
      retainPages: 0,
      extracted: [0, 1, 2, 3, 4]
    });
    expect(plan.release).toEqual([]);
  });

  it("clamps windows to the available spreads", () => {
    const plan = planComicWindow({
      spreads: singleSpreads(3),
      currentSpread: 2,
      visibleStart: 1,
      visibleEnd: 5,
      preloadWindow: 4,
      retainPages: 10,
      extracted: []
    });
    expect(plan.extract).toEqual(expect.arrayContaining([0, 1, 2]));
    expect(plan.extract.every((i) => i >= 0 && i < 3)).toBe(true);
  });

  it("can prioritize the anchor spread before the wider visible window", () => {
    const plan = planComicWindow({
      spreads: singleSpreads(6),
      currentSpread: 4,
      prioritizedSpread: 4,
      visibleStart: 1,
      visibleEnd: 4,
      preloadWindow: 1,
      retainPages: 10,
      extracted: []
    });

    expect(plan.extract.slice(0, 4)).toEqual([4, 1, 2, 3]);
  });
});

describe("selectComicExtractionBatch", () => {
  it("drains a window larger than maxExtractPerTick across sequential batches until every page loads", () => {
    const spreads = singleSpreads(20);
    const extracted = new Set<number>();
    const requested = new Set<number>();
    const inFlight = new Set<number>();
    const scheduledOrder: number[][] = [];
    const maxExtractPerTick = 3;

    let guard = 0;
    while (guard < 20) {
      guard += 1;
      const plan = planComicWindow({
        spreads,
        currentSpread: 5,
        prioritizedSpread: 5,
        visibleStart: 1,
        visibleEnd: 9,
        preloadWindow: 0,
        retainPages: 20,
        extracted
      });

      const { batch, hasMore } = selectComicExtractionBatch({
        extract: plan.extract,
        requested,
        inFlightCount: inFlight.size,
        maxExtractPerTick
      });

      if (batch.length > 0) {
        scheduledOrder.push(batch);
        for (const page of batch) {
          requested.add(page);
          inFlight.add(page);
        }
      }

      // Simulate the active batch finishing before the next tick.
      for (const page of inFlight) {
        extracted.add(page);
      }
      inFlight.clear();

      if (!hasMore) break;
    }

    // 9 visible pages (priority 5, then 1..9) drained in 3 batches of 3.
    expect(scheduledOrder).toEqual([
      [5, 1, 2],
      [3, 4, 6],
      [7, 8, 9]
    ]);
    expect(extracted.size).toBe(9);
  });

  it("respects inFlightCount and only fills remaining capacity", () => {
    const result = selectComicExtractionBatch({
      extract: [0, 1, 2, 3, 4],
      requested: new Set([0, 1]),
      inFlightCount: 2,
      maxExtractPerTick: 3
    });

    expect(result).toEqual({
      batch: [2],
      hasMore: true
    });
  });

  it("reports hasMore: true with an empty batch when available slots are 0", () => {
    const result = selectComicExtractionBatch({
      extract: [2, 3, 4],
      requested: new Set([0, 1]),
      inFlightCount: 2,
      maxExtractPerTick: 2
    });

    expect(result).toEqual({
      batch: [],
      hasMore: true
    });
  });

  it("skips failed pages in the same window and drains remaining eligible pages", () => {
    const result = selectComicExtractionBatch({
      extract: [0, 1, 2, 3],
      requested: new Set([0]),
      inFlightCount: 0,
      maxExtractPerTick: 2,
      skipped: new Set([1])
    });

    expect(result).toEqual({
      batch: [2, 3],
      hasMore: false
    });
  });

  it("stops cleanly when no eligible pages remain", () => {
    const result = selectComicExtractionBatch({
      extract: [0, 1, 2],
      requested: new Set([0, 1]),
      inFlightCount: 2,
      maxExtractPerTick: 2,
      skipped: new Set([2])
    });

    expect(result).toEqual({
      batch: [],
      hasMore: false
    });
  });

  it("clamps maxExtractPerTick to at least 1", () => {
    const result = selectComicExtractionBatch({
      extract: [0, 1],
      requested: new Set(),
      inFlightCount: 0,
      maxExtractPerTick: 0
    });

    expect(result).toEqual({
      batch: [0],
      hasMore: true
    });
  });
});

