import type { ReaderProgress } from "../types";

export const PROGRESS_PERCENT_EPSILON = 0.0015;

export function shouldUpdateProgressState(
  current: ReaderProgress,
  next: ReaderProgress,
  epsilon = PROGRESS_PERCENT_EPSILON
): boolean {
  return (
    Math.abs(current.percent - next.percent) >= epsilon ||
    current.current !== next.current ||
    current.total !== next.total ||
    current.kind !== next.kind ||
    current.chapterId !== next.chapterId ||
    current.chapterOffset !== next.chapterOffset ||
    current.pageIndex !== next.pageIndex ||
    current.pageOffset !== next.pageOffset
  );
}

export function shouldPersistProgress(
  lastSavedPercent: number,
  pending: ReaderProgress,
  epsilon = PROGRESS_PERCENT_EPSILON
): boolean {
  return Math.abs(lastSavedPercent - pending.percent) >= epsilon;
}

export interface FlushPendingProgressOptions {
  bookId: string;
  latestProgress: ReaderProgress;
  lastSavedPercent: number;
  clearPendingTimer: () => void;
  markSavedPercent: (percent: number) => void;
  saveProgress: (bookId: string, progress: ReaderProgress) => Promise<unknown>;
  epsilon?: number;
}

export async function flushPendingProgress({
  bookId,
  latestProgress,
  lastSavedPercent,
  clearPendingTimer,
  markSavedPercent,
  saveProgress,
  epsilon = PROGRESS_PERCENT_EPSILON
}: FlushPendingProgressOptions): Promise<boolean> {
  clearPendingTimer();
  if (!shouldPersistProgress(lastSavedPercent, latestProgress, epsilon)) {
    return false;
  }
  markSavedPercent(latestProgress.percent);
  await saveProgress(bookId, latestProgress);
  return true;
}

export async function flushProgressBeforeBack(
  options: FlushPendingProgressOptions,
  onBack: () => void
): Promise<void> {
  try {
    await flushPendingProgress(options);
  } catch {
    // Do not block navigating back if saving progress fails.
  } finally {
    onBack();
  }
}
