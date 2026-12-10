import { cumulativeOffsets } from "./pagedVirtual";

/**
 * Cached monotonic chapter start offsets along the active scroll axis.
 *
 * Each entry corresponds to one spread/slot rendered by `TextPane`:
 * - Single-chapter layouts (TXT, MOBI, reflow EPUB, single-page manga): 1 spread = 1 chapter.
 * - Double-spread manga EPUB: 1 spread = `[firstChapterIndex, secondChapterIndex]`,
 *   mapped deterministically to the first chapter in the spread.
 */
export interface ChapterOffsetIndex {
  /** Monotonic non-decreasing start position of each spread along the active scroll axis. */
  starts: number[];
  /** Chapter ID for the first chapter in each spread. */
  chapterIds: string[];
  /** Chapter index in `chapters` for the first chapter in each spread. */
  chapterIndices: number[];
}

export interface ResolvedChapterAnchor {
  chapterId: string;
  chapterIndex: number;
  chapterOffset: number;
  start: number;
}

export interface ChapterLike {
  id: string;
}

/**
 * Builds a cumulative vertical offset index for `TextPane` in `scroll` mode.
 *
 * Uses measured heights when available and falls back to `estimateHeight(chapterIndex)`
 * for unrendered placeholders. `headerOffset` accounts for document title/author
 * content rendered above chapter 0 (e.g. non-EPUB books).
 */
export function buildScrollChapterOffsetIndex({
  chapters,
  chapterSpreads,
  measuredHeights,
  estimateHeight,
  headerOffset = 0
}: {
  chapters: readonly ChapterLike[];
  chapterSpreads: readonly (readonly number[])[];
  measuredHeights: Readonly<Record<string, number>>;
  estimateHeight: (chapterIndex: number) => number;
  headerOffset?: number;
}): ChapterOffsetIndex {
  if (chapters.length === 0 || chapterSpreads.length === 0) {
    return { starts: [], chapterIds: [], chapterIndices: [] };
  }

  const spreadHeights: number[] = [];
  const chapterIds: string[] = [];
  const chapterIndices: number[] = [];

  for (const spread of chapterSpreads) {
    if (spread.length === 0) continue;
    const firstIndex = spread[0];
    const firstChapter = chapters[firstIndex];
    if (!firstChapter) continue;

    chapterIds.push(firstChapter.id);
    chapterIndices.push(firstIndex);

    // For double spreads, prefer an explicit spread measurement (keyed by first chapter ID),
    // otherwise take the tallest chapter in the spread.
    let spreadHeight = 0;
    for (const chIndex of spread) {
      const ch = chapters[chIndex];
      if (!ch) continue;
      const h = measuredHeights[ch.id] ?? estimateHeight(chIndex);
      if (h > spreadHeight) {
        spreadHeight = h;
      }
    }
    spreadHeights.push(Math.max(0, spreadHeight));
  }

  const base = Math.max(0, headerOffset);
  const cumulative = cumulativeOffsets(spreadHeights);
  const starts = new Array<number>(spreadHeights.length);
  for (let i = 0; i < spreadHeights.length; i += 1) {
    starts[i] = base + cumulative[i];
  }

  return { starts, chapterIds, chapterIndices };
}

/**
 * Builds a horizontal offset index for `TextPane` in `paged` multi-column mode
 * from cached `offsetLeft` measurements.
 *
 * Ensures the resulting `starts` array is monotonically non-decreasing so
 * binary search invariants always hold even if a measurement is missing.
 */
export function buildPagedChapterOffsetIndex({
  chapters,
  chapterSpreads,
  measuredLefts
}: {
  chapters: readonly ChapterLike[];
  chapterSpreads: readonly (readonly number[])[];
  measuredLefts: ReadonlyArray<number | undefined>;
}): ChapterOffsetIndex {
  if (chapters.length === 0 || chapterSpreads.length === 0) {
    return { starts: [], chapterIds: [], chapterIndices: [] };
  }

  const starts: number[] = [];
  const chapterIds: string[] = [];
  const chapterIndices: number[] = [];
  let lastStart = 0;

  for (let s = 0; s < chapterSpreads.length; s += 1) {
    const spread = chapterSpreads[s];
    if (!spread || spread.length === 0) continue;
    const firstIndex = spread[0];
    const firstChapter = chapters[firstIndex];
    if (!firstChapter) continue;

    const rawLeft = measuredLefts[s];
    const start =
      rawLeft !== undefined && Number.isFinite(rawLeft)
        ? Math.max(lastStart, Math.max(0, rawLeft))
        : lastStart;
    lastStart = start;

    starts.push(start);
    chapterIds.push(firstChapter.id);
    chapterIndices.push(firstIndex);
  }

  return { starts, chapterIds, chapterIndices };
}

/**
 * Resolves the active chapter anchor for `scrollPos` in O(log N) time via binary search
 * over cached monotonic start offsets (zero DOM reads).
 *
 * Returns the last spread whose start is `<= scrollPos` (clamped to `[0, n - 1]`),
 * along with the non-negative offset from that spread's start.
 */
export function resolveChapterAnchor(
  index: ChapterOffsetIndex,
  scrollPos: number
): ResolvedChapterAnchor | undefined {
  const n = index.starts.length;
  if (n === 0) return undefined;

  let lo = 0;
  let hi = n - 1;
  let best = 0;

  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (index.starts[mid] <= scrollPos) {
      best = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }

  const start = index.starts[best];
  return {
    chapterId: index.chapterIds[best],
    chapterIndex: index.chapterIndices[best],
    chapterOffset: Math.max(0, scrollPos - start),
    start
  };
}
