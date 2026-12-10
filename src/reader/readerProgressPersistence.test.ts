import { describe, expect, it, vi } from "vitest";
import {
  flushProgressBeforeBack,
  shouldPersistProgress,
  shouldUpdateProgressState
} from "./readerProgressPersistence";
import type { ReaderProgress } from "../types";

const progress = (percent: number, current = 1, total = 10): ReaderProgress => ({
  kind: "text",
  current,
  total,
  percent,
  updatedAt: "2026-06-08T00:00:00.000Z"
});

describe("reader progress persistence", () => {
  it("skips tiny percent-only changes to avoid noisy renders", () => {
    expect(shouldUpdateProgressState(progress(0.5), progress(0.501))).toBe(false);
  });

  it("updates when page/chapter position changes even within the percent threshold", () => {
    expect(shouldUpdateProgressState(progress(0.5, 1), progress(0.501, 2))).toBe(true);
  });

  it("updates when the stable anchor changes even if percent is unchanged", () => {
    const currentPage: ReaderProgress = {
      ...progress(0.5, 100, 1000),
      kind: "page",
      pageIndex: 4,
      pageOffset: 12
    };
    expect(shouldUpdateProgressState(currentPage, { ...currentPage, pageIndex: 5 })).toBe(true);

    const currentChapter: ReaderProgress = {
      ...progress(0.5, 100, 1000),
      kind: "epub",
      chapterId: "a",
      chapterOffset: 20
    };
    expect(shouldUpdateProgressState(currentChapter, { ...currentChapter, chapterId: "b" })).toBe(true);
  });

  it("persists only meaningful percent movement", () => {
    expect(shouldPersistProgress(0.5, progress(0.501))).toBe(false);
    expect(shouldPersistProgress(0.5, progress(0.503))).toBe(true);
  });

  it("flushes unsaved progress and awaits saveProgress before calling onBack", async () => {
    const events: string[] = [];
    let resolveSave!: () => void;
    const saveProgress = vi.fn(
      () =>
        new Promise<void>((resolve) => {
          events.push("save:start");
          resolveSave = () => {
            events.push("save:end");
            resolve();
          };
        })
    );
    const clearPendingTimer = vi.fn(() => {
      events.push("timer:clear");
    });
    let savedPercent = 0.2;
    const onBack = vi.fn(() => {
      events.push("onBack");
    });

    const latest = progress(0.6, 6, 10);
    const pending = flushProgressBeforeBack(
      {
        bookId: "book-1",
        latestProgress: latest,
        lastSavedPercent: savedPercent,
        clearPendingTimer,
        markSavedPercent: (percent) => {
          savedPercent = percent;
        },
        saveProgress
      },
      onBack
    );

    expect(clearPendingTimer).toHaveBeenCalledTimes(1);
    expect(saveProgress).toHaveBeenCalledWith("book-1", latest);
    expect(savedPercent).toBe(0.6);
    expect(onBack).not.toHaveBeenCalled();

    resolveSave();
    await pending;

    expect(events).toEqual(["timer:clear", "save:start", "save:end", "onBack"]);
  });

  it("skips saveProgress when progress has not changed meaningfully and still calls onBack", async () => {
    const clearPendingTimer = vi.fn();
    const markSavedPercent = vi.fn();
    const saveProgress = vi.fn().mockResolvedValue(undefined);
    const onBack = vi.fn();

    await flushProgressBeforeBack(
      {
        bookId: "book-1",
        latestProgress: progress(0.501),
        lastSavedPercent: 0.5,
        clearPendingTimer,
        markSavedPercent,
        saveProgress
      },
      onBack
    );

    expect(clearPendingTimer).toHaveBeenCalledTimes(1);
    expect(markSavedPercent).not.toHaveBeenCalled();
    expect(saveProgress).not.toHaveBeenCalled();
    expect(onBack).toHaveBeenCalledTimes(1);
  });

  it("still calls onBack if saveProgress rejects", async () => {
    const clearPendingTimer = vi.fn();
    const saveProgress = vi.fn().mockRejectedValue(new Error("ipc failed"));
    const onBack = vi.fn();

    await flushProgressBeforeBack(
      {
        bookId: "book-1",
        latestProgress: progress(0.75),
        lastSavedPercent: 0.2,
        clearPendingTimer,
        markSavedPercent: vi.fn(),
        saveProgress
      },
      onBack
    );

    expect(clearPendingTimer).toHaveBeenCalledTimes(1);
    expect(saveProgress).toHaveBeenCalledTimes(1);
    expect(onBack).toHaveBeenCalledTimes(1);
  });
});
