import { describe, expect, it } from "vitest";
import type * as RendererTypes from "../../src/types";
import type * as MainTypes from "../ipc/types";

describe("shared persisted schema parity", () => {
  it("declares all nine previously drifted fields across renderer and main types", () => {
    const progress: MainTypes.ReaderProgress = {
      kind: "epub",
      current: 1,
      total: 10,
      percent: 10,
      chapterId: "ch-1",
      chapterOffset: 0.5,
      pageIndex: 3,
      pageOffset: 0.25,
      updatedAt: "2026-01-01T00:00:00Z"
    };
    const rendererProgress: RendererTypes.ReaderProgress = progress;
    expect(rendererProgress.chapterId).toBe("ch-1");
    expect(rendererProgress.chapterOffset).toBe(0.5);
    expect(rendererProgress.pageIndex).toBe(3);
    expect(rendererProgress.pageOffset).toBe(0.25);

    const partialPrefs: Partial<MainTypes.ReaderPreferences> = {
      preloadIntensity: "high",
      pageTurnDistance: "compact",
      readerChromeDelayMs: 3000,
      comicNightFilter: "sepia"
    };
    const rendererPrefs: Partial<RendererTypes.ReaderPreferences> = partialPrefs;
    expect(rendererPrefs.preloadIntensity).toBe("high");
    expect(rendererPrefs.pageTurnDistance).toBe("compact");
    expect(rendererPrefs.readerChromeDelayMs).toBe(3000);
    expect(rendererPrefs.comicNightFilter).toBe("sepia");

    const clientBook: MainTypes.ClientBookRecord = {
      id: "0123456789abcdef0123",
      hash: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
      title: "Sample",
      format: "epub",
      fileName: "sample.epub",
      fileUrl: "manga-reader://book/0123456789abcdef0123",
      size: 1024,
      importedAt: "2026-01-01T00:00:00Z",
      progress,
      bookmarks: [],
      highlights: [],
      coverSeed: 1,
      tags: ["sci-fi", "unread"]
    };
    const rendererBook: RendererTypes.BookRecord = clientBook;
    expect(rendererBook.tags).toEqual(["sci-fi", "unread"]);
  });
});
