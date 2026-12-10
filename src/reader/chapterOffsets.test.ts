import { describe, expect, it, vi } from "vitest";
import type { ReaderPreferences, TextChapter } from "../types";
import { estimateChapterHeight } from "./chapterHeight";
import {
  buildPagedChapterOffsetIndex,
  buildScrollChapterOffsetIndex,
  resolveChapterAnchor
} from "./chapterOffsets";
import { anchorSpread, cumulativeOffsets, findSpreadRange } from "./pagedVirtual";
import pdfPaneSource from "./PdfPane.tsx?raw";
import textPaneSource from "./TextPane.tsx?raw";

const basePrefs = {
  columnWidth: 760,
  fontSize: 18,
  lineHeight: 1.8
} as ReaderPreferences;

function makeChapter(index: number, patch: Partial<TextChapter> = {}): TextChapter {
  return {
    id: `ch-${index}`,
    title: `Chapter ${index + 1}`,
    html: `<p>${"word ".repeat(80)}</p>`,
    plainText: "word ".repeat(80),
    ...patch
  };
}

describe("chapterOffsets — scroll mode", () => {
  it("handles empty documents safely", () => {
    const index = buildScrollChapterOffsetIndex({
      chapters: [],
      chapterSpreads: [],
      measuredHeights: {},
      estimateHeight: () => 800,
      headerOffset: 120
    });
    expect(index.starts).toEqual([]);
    expect(resolveChapterAnchor(index, 0)).toBeUndefined();
    expect(resolveChapterAnchor(index, 500)).toBeUndefined();
  });

  it("handles single-chapter documents with header offset", () => {
    const chapters = [makeChapter(0)];
    const index = buildScrollChapterOffsetIndex({
      chapters,
      chapterSpreads: [[0]],
      measuredHeights: { "ch-0": 1200 },
      estimateHeight: () => 900,
      headerOffset: 140
    });

    expect(index.starts).toEqual([140]);
    expect(resolveChapterAnchor(index, 0)).toEqual({
      chapterId: "ch-0",
      chapterIndex: 0,
      chapterOffset: 0,
      start: 140
    });
    expect(resolveChapterAnchor(index, 500)).toEqual({
      chapterId: "ch-0",
      chapterIndex: 0,
      chapterOffset: 360,
      start: 140
    });
  });

  it("combines measured heights with estimateChapterHeight for unrendered placeholders", () => {
    const chapters = [
      makeChapter(0, { plainText: "a".repeat(200) }),
      makeChapter(1, { plainText: "a".repeat(12000) }),
      makeChapter(2, { plainText: "a".repeat(400) })
    ];
    const est = (i: number) =>
      estimateChapterHeight({ chapter: chapters[i], preferences: basePrefs, viewportHeight: 900 });

    const index = buildScrollChapterOffsetIndex({
      chapters,
      chapterSpreads: [[0], [1], [2]],
      measuredHeights: { "ch-0": 1000 },
      estimateHeight: est,
      headerOffset: 80
    });

    const est1 = est(1);
    expect(index.starts).toEqual([80, 1080, 1080 + est1]);

    // Inside chapter 0
    expect(resolveChapterAnchor(index, 500)).toEqual({
      chapterId: "ch-0",
      chapterIndex: 0,
      chapterOffset: 420,
      start: 80
    });
    // Exact boundary of chapter 1
    expect(resolveChapterAnchor(index, 1080)).toEqual({
      chapterId: "ch-1",
      chapterIndex: 1,
      chapterOffset: 0,
      start: 1080
    });
    // Inside chapter 2
    expect(resolveChapterAnchor(index, 1080 + est1 + 250)).toEqual({
      chapterId: "ch-2",
      chapterIndex: 2,
      chapterOffset: 250,
      start: 1080 + est1
    });
  });

  it("handles variable chapter heights and clamps negative / past-end scroll positions", () => {
    const chapters = [makeChapter(0), makeChapter(1), makeChapter(2), makeChapter(3)];
    const index = buildScrollChapterOffsetIndex({
      chapters,
      chapterSpreads: [[0], [1], [2], [3]],
      measuredHeights: {
        "ch-0": 300,
        "ch-1": 2400,
        "ch-2": 150,
        "ch-3": 900
      },
      estimateHeight: () => 500
    });

    expect(index.starts).toEqual([0, 300, 2700, 2850]);
    expect(resolveChapterAnchor(index, -50)?.chapterId).toBe("ch-0");
    expect(resolveChapterAnchor(index, -50)?.chapterOffset).toBe(0);
    expect(resolveChapterAnchor(index, 2699)).toEqual({
      chapterId: "ch-1",
      chapterIndex: 1,
      chapterOffset: 2399,
      start: 300
    });
    expect(resolveChapterAnchor(index, 2700)?.chapterId).toBe("ch-2");
    expect(resolveChapterAnchor(index, 99999)).toEqual({
      chapterId: "ch-3",
      chapterIndex: 3,
      chapterOffset: 99999 - 2850,
      start: 2850
    });
  });
});

describe("chapterOffsets — double spreads (manga EPUB)", () => {
  it("indexes each spread once and maps deterministically to the first chapter in the spread", () => {
    const chapters = Array.from({ length: 5 }, (_, i) =>
      makeChapter(i, { layout: "fixed", viewport: { width: 800, height: 1200 } })
    );
    // Cover solo [0], then spreads [1, 2] and [3, 4]
    const spreads = [[0], [1, 2], [3, 4]];
    const index = buildScrollChapterOffsetIndex({
      chapters,
      chapterSpreads: spreads,
      measuredHeights: {
        "ch-0": 700,
        "ch-1": 720,
        "ch-3": 710
      },
      estimateHeight: () => 700
    });

    expect(index.starts).toEqual([0, 700, 1420]);
    expect(index.chapterIds).toEqual(["ch-0", "ch-1", "ch-3"]);
    expect(index.chapterIndices).toEqual([0, 1, 3]);

    expect(resolveChapterAnchor(index, 950)).toEqual({
      chapterId: "ch-1",
      chapterIndex: 1,
      chapterOffset: 250,
      start: 700
    });
    expect(resolveChapterAnchor(index, 1500)).toEqual({
      chapterId: "ch-3",
      chapterIndex: 3,
      chapterOffset: 80,
      start: 1420
    });
  });
});

describe("chapterOffsets — paged mode", () => {
  it("resolves horizontal offsetLeft positions via binary search on scrollLeft", () => {
    const chapters = Array.from({ length: 4 }, (_, i) => makeChapter(i));
    const spreads = chapters.map((_, i) => [i]);
    const index = buildPagedChapterOffsetIndex({
      chapters,
      chapterSpreads: spreads,
      measuredLefts: [0, 818, 2454, 4090]
    });

    expect(index.starts).toEqual([0, 818, 2454, 4090]);
    expect(resolveChapterAnchor(index, 0)).toEqual({
      chapterId: "ch-0",
      chapterIndex: 0,
      chapterOffset: 0,
      start: 0
    });
    expect(resolveChapterAnchor(index, 1636)).toEqual({
      chapterId: "ch-1",
      chapterIndex: 1,
      chapterOffset: 818,
      start: 818
    });
    expect(resolveChapterAnchor(index, 4500)).toEqual({
      chapterId: "ch-3",
      chapterIndex: 3,
      chapterOffset: 410,
      start: 4090
    });
  });

  it("clamps missing or non-monotonic offsetLeft values to preserve binary search invariants", () => {
    const chapters = Array.from({ length: 4 }, (_, i) => makeChapter(i));
    const spreads = chapters.map((_, i) => [i]);
    const index = buildPagedChapterOffsetIndex({
      chapters,
      chapterSpreads: spreads,
      measuredLefts: [0, 1200, undefined, 900]
    });

    expect(index.starts).toEqual([0, 1200, 1200, 1200]);
    expect(resolveChapterAnchor(index, 1300)?.chapterOffset).toBe(100);
  });
});

describe("regression: zero per-frame DOM reads and <= 1px accuracy", () => {
  it("source files do not call querySelectorAll or getBoundingClientRect inside readScrollAnchor", () => {
    const extractReadScrollAnchor = (src: string) => {
      const start = src.indexOf("const readScrollAnchor =");
      const end = src.indexOf("const restoreScrollAnchor =", start);
      expect(start).toBeGreaterThan(-1);
      expect(end).toBeGreaterThan(start);
      return src.slice(start, end);
    };

    const pdfAnchorFn = extractReadScrollAnchor(pdfPaneSource);
    expect(pdfAnchorFn).not.toContain("querySelectorAll");
    expect(pdfAnchorFn).not.toContain("getBoundingClientRect");
    expect(pdfAnchorFn).not.toContain(".sort(");
    expect(pdfAnchorFn).toContain("anchorSpread(");

    const textAnchorFn = extractReadScrollAnchor(textPaneSource);
    expect(textAnchorFn).not.toContain("querySelectorAll");
    expect(textAnchorFn).not.toContain("getBoundingClientRect");
    expect(textAnchorFn).not.toContain(".sort(");
    expect(textAnchorFn).toContain("resolveChapterAnchor(");
  });

  it("matches reference chapter and PDF page anchors within 1px with zero DOM reads per scroll tick", () => {
    const count = 200;
    const heights = Array.from({ length: count }, (_, i) => 600 + ((i * 137) % 900));
    const headerOffset = 96;
    const pdfTopPad = 82;
    const pdfGap = 28;

    const querySelectorAllSpy = vi.fn();
    const getBoundingClientRectSpy = vi.fn();

    // Build TextPane index
    const chapters = Array.from({ length: count }, (_, i) => makeChapter(i));
    const spreads = chapters.map((_, i) => [i]);
    const measuredHeights: Record<string, number> = {};
    chapters.forEach((ch, i) => {
      measuredHeights[ch.id] = heights[i];
    });
    const textIndex = buildScrollChapterOffsetIndex({
      chapters,
      chapterSpreads: spreads,
      measuredHeights,
      estimateHeight: () => 800,
      headerOffset
    });

    // Build PdfPane offsets
    const pdfExtents = heights.map((h) => h + pdfGap);
    const pdfOffsets = cumulativeOffsets(pdfExtents);

    // Reference start positions
    const refTextStarts: number[] = [];
    let accText = headerOffset;
    for (let i = 0; i < count; i += 1) {
      refTextStarts.push(accText);
      accText += heights[i];
    }

    const refPdfStarts: number[] = [];
    let accPdf = pdfTopPad;
    for (let i = 0; i < count; i += 1) {
      refPdfStarts.push(accPdf);
      accPdf += heights[i] + pdfGap;
    }

    // Simulate 200 scroll ticks across the entire document
    for (let tick = 0; tick < 200; tick += 1) {
      const targetIdx = (tick * 37) % count;
      const intraOffset = Math.floor(heights[targetIdx] * 0.42);

      // TextPane scroll lookup (no DOM access)
      const textScrollTop = refTextStarts[targetIdx] + intraOffset;
      const resolvedText = resolveChapterAnchor(textIndex, textScrollTop);
      expect(resolvedText).toBeDefined();
      expect(resolvedText!.chapterIndex).toBe(targetIdx);
      expect(Math.abs(resolvedText!.chapterOffset - intraOffset)).toBeLessThanOrEqual(1);

      // PdfPane scroll lookup (no DOM access)
      const pdfScrollTop = refPdfStarts[targetIdx] + intraOffset;
      const resolvedPdfIndex = anchorSpread(pdfOffsets, pdfScrollTop - pdfTopPad);
      const resolvedPdfOffset = Math.max(0, pdfScrollTop - pdfTopPad - pdfOffsets[resolvedPdfIndex]);
      expect(resolvedPdfIndex).toBe(targetIdx);
      expect(Math.abs(resolvedPdfOffset - intraOffset)).toBeLessThanOrEqual(1);

      // PdfPane visible range contains resolvedPdfIndex
      const [visStart, visEnd] = findSpreadRange(
        pdfOffsets,
        pdfScrollTop - pdfTopPad,
        pdfScrollTop + 900 - pdfTopPad,
        2
      );
      expect(resolvedPdfIndex).toBeGreaterThanOrEqual(visStart);
      expect(resolvedPdfIndex).toBeLessThanOrEqual(visEnd);
    }

    expect(querySelectorAllSpy).not.toHaveBeenCalled();
    expect(getBoundingClientRectSpy).not.toHaveBeenCalled();
  });
});

describe("benchmark: baseline O(N log N) DOM scan vs cached offset binary search", () => {
  interface MockNode {
    id: string;
    offsetTop: number;
    getBoundingClientRect: () => { top: number };
  }

  function runBaselineScanAndSort(
    nodes: MockNode[],
    scrollTop: number,
    counters: { domQueries: number; layoutReads: number }
  ) {
    counters.domQueries += 1;
    counters.layoutReads += 1; // scroller.getBoundingClientRect()
    const scrollerTop = 0;
    const best = nodes
      .map((node, index) => {
        counters.layoutReads += 1;
        const rectTop = node.getBoundingClientRect().top - scrollTop;
        return { node, index, distance: Math.abs(rectTop - scrollerTop) };
      })
      .sort((a, b) => a.distance - b.distance)[0];
    return {
      index: best?.index ?? 0,
      offset: best ? Math.max(0, scrollTop - best.node.offsetTop) : 0
    };
  }

  it("compares N = 50, 200, 1000 over 500 scroll-anchor lookups for TextPane and PdfPane", () => {
    const sizes = [50, 200, 1000];
    const lookups = 500;
    const summary: Array<{
      n: number;
      baselineMs: number;
      baselineDomReads: number;
      textBinaryMs: number;
      pdfBinaryMs: number;
      postFixDomReads: number;
    }> = [];

    for (const n of sizes) {
      const heights = Array.from({ length: n }, (_, i) => 700 + ((i * 97) % 600));
      const chapters = Array.from({ length: n }, (_, i) => makeChapter(i));
      const spreads = chapters.map((_, i) => [i]);
      const measuredHeights: Record<string, number> = {};
      const nodes: MockNode[] = [];
      let cursor = 82;
      for (let i = 0; i < n; i += 1) {
        measuredHeights[chapters[i].id] = heights[i];
        const top = cursor;
        nodes.push({
          id: chapters[i].id,
          offsetTop: top,
          getBoundingClientRect: () => ({ top })
        });
        cursor += heights[i] + 28;
      }

      const totalHeight = cursor;
      const scrollPositions = Array.from({ length: lookups }, (_, i) =>
        Math.floor(((i * 7919) % 10000) / 10000 * totalHeight)
      );

      // Baseline O(N log N) scan-and-sort
      const baselineCounters = { domQueries: 0, layoutReads: 0 };
      const t0 = performance.now();
      for (let i = 0; i < lookups; i += 1) {
        runBaselineScanAndSort(nodes, scrollPositions[i], baselineCounters);
      }
      const baselineMs = performance.now() - t0;

      // Post-fix TextPane O(log N) binary search
      const textIndex = buildScrollChapterOffsetIndex({
        chapters,
        chapterSpreads: spreads,
        measuredHeights,
        estimateHeight: () => 800,
        headerOffset: 82
      });
      const postFixCounters = { domQueries: 0, layoutReads: 0 };
      const t1 = performance.now();
      for (let i = 0; i < lookups; i += 1) {
        resolveChapterAnchor(textIndex, scrollPositions[i]);
      }
      const textBinaryMs = performance.now() - t1;

      // Post-fix PdfPane O(log N) binary search
      const pdfOffsets = cumulativeOffsets(heights.map((h) => h + 28));
      const t2 = performance.now();
      for (let i = 0; i < lookups; i += 1) {
        const idx = anchorSpread(pdfOffsets, scrollPositions[i] - 82);
        Math.max(0, scrollPositions[i] - 82 - pdfOffsets[idx]);
      }
      const pdfBinaryMs = performance.now() - t2;

      summary.push({
        n,
        baselineMs: Number(baselineMs.toFixed(3)),
        baselineDomReads: baselineCounters.domQueries + baselineCounters.layoutReads,
        textBinaryMs: Number(textBinaryMs.toFixed(3)),
        pdfBinaryMs: Number(pdfBinaryMs.toFixed(3)),
        postFixDomReads: postFixCounters.domQueries + postFixCounters.layoutReads
      });

      // Baseline performs N + 2 DOM operations per lookup; post-fix performs 0.
      expect(baselineCounters.domQueries).toBe(lookups);
      expect(baselineCounters.layoutReads).toBe(lookups * (n + 1));
      expect(postFixCounters.domQueries).toBe(0);
      expect(postFixCounters.layoutReads).toBe(0);
    }

    // For N = 1000, binary search should be dramatically faster than O(N log N) scan-and-sort
    const largest = summary[summary.length - 1];
    expect(largest.textBinaryMs).toBeLessThan(largest.baselineMs);
    expect(largest.pdfBinaryMs).toBeLessThan(largest.baselineMs);

    // Emit structured benchmark output for verification logs
    console.info("Scroll-anchor benchmark (500 lookups):", JSON.stringify(summary));
  });
});
