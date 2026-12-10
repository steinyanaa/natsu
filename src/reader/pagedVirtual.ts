/**
 * Offset model for paged virtual scrollers (comic / PDF).
 *
 * Instead of assuming every spread is the same height (which makes the
 * scrollbar jump as real pages load and forces O(n) `getBoundingClientRect`
 * reads to find the visible range), we track each spread's height and derive
 * cumulative offsets. Visible range and scroll anchor then come from a binary
 * search over those offsets — O(log n) and exact.
 */

/** Shared CSS Grid row gap (px) for `.pdf-pages` and `.comic-pages`. */
export const PAGED_GRID_GAP = 28;

/** Shared CSS Grid top padding (px) for `.pdf-pages` and `.comic-pages`. */
export const PAGED_GRID_TOP_PAD = 82;

/**
 * Prefix sums of spread heights with optional inter-item CSS Grid `gap`;
 * length is `heights.length + 1`, leading 0. Every item before the last adds
 * `gap` so `offsets[i]` matches item `i`'s start offset relative to `topPad`.
 */
export function cumulativeOffsets(heights: number[], gap = 0): number[] {
  const offsets = new Array<number>(heights.length + 1);
  const itemGap = Math.max(0, gap);
  offsets[0] = 0;
  for (let i = 0; i < heights.length; i += 1) {
    const trailingGap = i < heights.length - 1 ? itemGap : 0;
    offsets[i + 1] = offsets[i] + Math.max(0, heights[i] ?? 0) + trailingGap;
  }
  return offsets;
}

/** Largest index `s` with `offsets[s] <= value`, clamped to `[0, n-1]`. */
function lowerSpread(offsets: number[], value: number): number {
  const n = offsets.length - 1;
  if (n <= 0) return 0;
  let lo = 0;
  let hi = n - 1;
  let best = 0;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (offsets[mid] <= value) {
      best = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return best;
}

/**
 * Inclusive `[start, end]` spread range intersecting `[top, bottom]`, grown by
 * `overscan` spreads on each side and clamped. Returns `[0, -1]` (empty) when
 * there are no spreads.
 */
export function findSpreadRange(
  offsets: number[],
  top: number,
  bottom: number,
  overscan: number
): [number, number] {
  const n = offsets.length - 1;
  if (n <= 0) return [0, -1];

  // First spread whose end (offsets[s+1]) is past `top`.
  let start = 0;
  while (start < n - 1 && offsets[start + 1] <= top) start += 1;

  // Last spread whose start (offsets[s]) is before `bottom`.
  let end = lowerSpread(offsets, bottom);
  if (offsets[end] >= bottom && end > 0) end -= 1;

  start = Math.max(0, start - overscan);
  end = Math.min(n - 1, end + overscan);
  if (end < start) end = start;
  return [start, end];
}

/** Index of the spread containing `scrollTop`, clamped to `[0, n-1]`. */
export function anchorSpread(offsets: number[], scrollTop: number): number {
  return lowerSpread(offsets, scrollTop);
}

export interface UniformPageRangeParams {
  pageCount: number;
  pageHeight: number;
  gap: number;
  topPad: number;
  viewportTop: number;
  viewportHeight: number;
  overscan: number;
}

/**
 * Inclusive `[visibleStart, visibleEnd]` page range for a uniform-height CSS
 * Grid scroller (e.g. `PdfPane`). Subtracts `topPad` from viewport bounds and
 * divides by `pageHeight + gap` before applying `overscan` and clamping to
 * `[0, pageCount - 1]`. Returns `[0, -1]` when `pageCount <= 0` or
 * `pageHeight + gap <= 0`.
 */
export function findUniformPageRange({
  pageCount,
  pageHeight,
  gap,
  topPad,
  viewportTop,
  viewportHeight,
  overscan
}: UniformPageRangeParams): [number, number] {
  const stride = pageHeight + gap;
  if (pageCount <= 0 || stride <= 0) return [0, -1];

  const pad = Math.max(0, overscan);
  const contentTop = viewportTop - topPad;
  const contentBottom = viewportTop + viewportHeight - topPad;

  const rawStart = Math.min(pageCount - 1, Math.max(0, Math.floor(contentTop / stride)));
  const rawEnd = Math.min(pageCount - 1, Math.max(0, Math.ceil(contentBottom / stride)));

  const visibleStart = Math.max(0, rawStart - pad);
  const visibleEnd = Math.min(pageCount - 1, rawEnd + pad);
  return [visibleStart, visibleEnd < visibleStart ? visibleStart : visibleEnd];
}
