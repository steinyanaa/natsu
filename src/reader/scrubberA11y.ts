export interface ScrubberKeyOptions {
  rtl?: boolean;
  pageStep?: number;
}

export function defaultScrubberPageStep(count: number): number {
  if (count <= 1) return 1;
  return Math.max(1, Math.min(10, Math.ceil(count / 10)));
}

/**
 * Computes the next 0-based index for a scrubber slider in response to a
 * keyboard event, or returns null when the key is not handled.
 *
 * Horizontal arrows invert when `rtl` is true so visual direction matches the
 * track layout.
 */
export function scrubberKeyNextIndex(
  currentIndex: number,
  count: number,
  key: string,
  options: ScrubberKeyOptions = {}
): number | null {
  if (count <= 0) {
    return null;
  }

  const maxIndex = count - 1;
  const clamped = Math.max(0, Math.min(maxIndex, currentIndex));
  const rtl = options.rtl ?? false;
  const pageStep = Math.max(1, options.pageStep ?? defaultScrubberPageStep(count));

  let next: number;
  switch (key) {
    case "ArrowRight":
      next = clamped + (rtl ? -1 : 1);
      break;
    case "ArrowLeft":
      next = clamped + (rtl ? 1 : -1);
      break;
    case "ArrowDown":
      next = clamped + 1;
      break;
    case "ArrowUp":
      next = clamped - 1;
      break;
    case "PageDown":
      next = clamped + pageStep;
      break;
    case "PageUp":
      next = clamped - pageStep;
      break;
    case "Home":
      next = 0;
      break;
    case "End":
      next = maxIndex;
      break;
    default:
      return null;
  }

  return Math.max(0, Math.min(maxIndex, next));
}

export interface ScrubberAriaProps {
  role: "slider";
  tabIndex: 0;
  "aria-label": string;
  "aria-valuemin": number;
  "aria-valuemax": number;
  "aria-valuenow": number;
  "aria-valuetext": string;
}

export function comicScrubberA11y(
  currentPage: number,
  pageCount: number,
  rtl: boolean
): ScrubberAriaProps {
  const safeTotal = Math.max(1, pageCount);
  const displayPage = Math.max(1, Math.min(safeTotal, currentPage + 1));

  return {
    role: "slider",
    tabIndex: 0,
    "aria-label": "页面进度",
    "aria-valuemin": 1,
    "aria-valuemax": safeTotal,
    "aria-valuenow": displayPage,
    "aria-valuetext": `第 ${displayPage} / ${safeTotal} 页${rtl ? "（从右到左）" : ""}`
  };
}

export function readerScrubberA11y(
  currentChapterIndex: number,
  chapterCount: number,
  percent: number,
  chapterLabel?: string
): ScrubberAriaProps {
  const safeTotal = Math.max(1, chapterCount);
  const displayChapter = Math.max(1, Math.min(safeTotal, currentChapterIndex + 1));
  const clampedPercent = Math.max(0, Math.min(1, Number.isFinite(percent) ? percent : 0));
  const percentInt = Math.round(clampedPercent * 100);
  const trimmedLabel = chapterLabel?.trim();

  return {
    role: "slider",
    tabIndex: 0,
    "aria-label": "章节进度",
    "aria-valuemin": 0,
    "aria-valuemax": 100,
    "aria-valuenow": percentInt,
    "aria-valuetext": trimmedLabel
      ? `${trimmedLabel}（第 ${displayChapter} / ${safeTotal} 章，${percentInt}%）`
      : `第 ${displayChapter} / ${safeTotal} 章，${percentInt}%`
  };
}
