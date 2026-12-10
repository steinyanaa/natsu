import * as React from "react";
import { act, StrictMode } from "react";
import { createRoot, type Root } from "react-dom/client";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { installMiniDom, MiniEvent, type MiniDomEnv } from "../test/miniDom";
import type { BookRecord, ReaderPreferences } from "../types";

const bookTileRenderSpy = vi.fn();
vi.mock("lucide-react", async () => {
  const actual = await vi.importActual<typeof import("lucide-react")>("lucide-react");
  return {
    ...actual,
    Trash2: (props: Record<string, unknown>) => {
      bookTileRenderSpy();
      return React.createElement(actual.Trash2 as unknown as React.ComponentType<Record<string, unknown>>, props);
    }
  };
});

// Mock @material/material-color-utilities which has a broken internal import in Node test env
vi.mock("@material/material-color-utilities", () => ({
  argbFromHex: (hex: string) => parseInt(hex.replace("#", ""), 16),
  hexFromArgb: (argb: number) => "#" + argb.toString(16).padStart(6, "0"),
  themeFromSourceColor: (argb: number) => ({
    schemes: {
      light: {
        primary: argb,
        secondary: 0x222222,
        tertiary: 0x333333,
        surface: 0xffffff,
        background: 0xffffff,
        onSurface: 0x111111,
        onPrimary: 0xffffff,
        outlineVariant: 0xcccccc,
        onSurfaceVariant: 0x555555
      },
      dark: {
        primary: argb,
        secondary: 0x888888,
        tertiary: 0x999999,
        surface: 0x121212,
        background: 0x121212,
        onSurface: 0xeeeeee,
        onPrimary: 0x000000,
        outlineVariant: 0x444444,
        onSurfaceVariant: 0xaaaaaa
      }
    },
    palettes: { neutral: { tone: (t: number) => (t < 50 ? 0x1e1e1e : 0xf0f0f0) } }
  }),
  sourceColorFromImage: async () => 0xabcdef
}));

const applyReaderThemeSpy = vi.fn();
vi.mock("../themeEngine", async () => {
  const actual = await vi.importActual<typeof import("../themeEngine")>("../themeEngine");
  return {
    ...actual,
    applyReaderTheme: (...args: Parameters<typeof actual.applyReaderTheme>) => {
      applyReaderThemeSpy(...args);
      return actual.applyReaderTheme(...args);
    }
  };
});

const extractSeedFromImageSpy = vi.fn(async (_url: string): Promise<string | undefined> => "#ff6600");
vi.mock("../reader/coverThemeColor", () => ({
  extractSeedFromImage: (url: string) => extractSeedFromImageSpy(url)
}));

const generateCoverSpy = vi.fn(async (): Promise<Blob | undefined> => new Blob([new Uint8Array([1, 2, 3])]));
vi.mock("../readers/coverGenerators", async () => {
  const actual = await vi.importActual<typeof import("../readers/coverGenerators")>("../readers/coverGenerators");
  return {
    ...actual,
    generateCover: (...args: Parameters<typeof actual.generateCover>) => {
      void args;
      return generateCoverSpy();
    }
  };
});

vi.mock("../reader/preloadPanes", () => ({
  preloadReaderPaneForFormat: vi.fn()
}));

vi.mock("../reader/ReaderScreen", () => ({
  ReaderScreen: ({ onBack }: { onBack: () => void }) =>
    React.createElement(
      "div",
      { className: "mock-reader-screen" },
      React.createElement("button", { className: "mock-back-btn", onClick: onBack }, "Back")
    )
}));

import { App } from "../App";
import { useCovers } from "../app/useCovers";
import { BookShelf } from "./BookShelf";
import { createTranslator } from "../i18n";

function makeBooks(count: number): BookRecord[] {
  return Array.from({ length: count }, (_, i) => ({
    id: `book-${i + 1}`,
    title: `Book Title ${i + 1}`,
    author: `Author ${i + 1}`,
    fileName: `book-${i + 1}.epub`,
    format: "epub",
    size: 1024 * (i + 10),
    hash: `hash-${i + 1}`,
    fileUrl: `manga-reader://book/book-${i + 1}`,
    importedAt: new Date(2026, 0, 1, 0, i).toISOString(),
    coverSeed: (i * 37) % 360,
    bookmarks: [],
    highlights: []
  }));
}

interface MockObserverRecord {
  observeCalls: Element[];
  unobserveCalls: Element[];
  disconnectCalls: number;
  instances: MockIntersectionObserver[];
  triggerAllIntersecting: () => void;
}

class MockIntersectionObserver {
  callback: IntersectionObserverCallback;
  options?: IntersectionObserverInit;
  observed = new Set<Element>();
  static record: MockObserverRecord;

  constructor(callback: IntersectionObserverCallback, options?: IntersectionObserverInit) {
    this.callback = callback;
    this.options = options;
    MockIntersectionObserver.record.instances.push(this);
  }

  observe(el: Element) {
    this.observed.add(el);
    MockIntersectionObserver.record.observeCalls.push(el);
  }

  unobserve(el: Element) {
    this.observed.delete(el);
    MockIntersectionObserver.record.unobserveCalls.push(el);
  }

  disconnect() {
    this.observed.clear();
    MockIntersectionObserver.record.disconnectCalls += 1;
  }

  takeRecords(): IntersectionObserverEntry[] {
    return [];
  }

  triggerIntersecting(elements?: Element[]) {
    const targets = elements ?? [...this.observed];
    const entries = targets.map(
      (target) => ({ target, isIntersecting: true }) as unknown as IntersectionObserverEntry
    );
    if (entries.length) {
      this.callback(entries, this as unknown as IntersectionObserver);
    }
  }
}

function createObserverTracker(): MockObserverRecord {
  const record: MockObserverRecord = {
    observeCalls: [],
    unobserveCalls: [],
    disconnectCalls: 0,
    instances: [],
    triggerAllIntersecting() {
      for (const inst of record.instances) {
        inst.triggerIntersecting();
      }
    }
  };
  MockIntersectionObserver.record = record;
  return record;
}

class ManualRafScheduler {
  private nextId = 1;
  private callbacks = new Map<number, FrameRequestCallback>();
  cancelledIds: number[] = [];

  requestAnimationFrame = (cb: FrameRequestCallback): number => {
    const id = this.nextId++;
    this.callbacks.set(id, cb);
    return id;
  };

  cancelAnimationFrame = (id: number): void => {
    this.cancelledIds.push(id);
    this.callbacks.delete(id);
  };

  get pendingCount(): number {
    return this.callbacks.size;
  }

  flushFrame() {
    const entries = [...this.callbacks.entries()];
    this.callbacks.clear();
    for (const [, cb] of entries) {
      cb(performance.now());
    }
  }
}

async function flushMicrotasks(turns = 6) {
  for (let i = 0; i < turns; i++) {
    await Promise.resolve();
  }
}

describe("Cover batching, cover-theme narrowing, and BookShelf tile memoization", () => {
  let dom: MiniDomEnv;
  let container: HTMLElement;
  let root: Root;
  let prevIO: unknown;
  let prevRaf: unknown;
  let prevCaf: unknown;

  beforeEach(() => {
    applyReaderThemeSpy.mockClear();
    extractSeedFromImageSpy.mockClear();
    bookTileRenderSpy.mockClear();
    dom = installMiniDom();
    container = dom.document.createElement("div") as unknown as HTMLElement;
    dom.document.body.appendChild(container as unknown as never);
    root = createRoot(container);
    prevIO = (globalThis as Record<string, unknown>).IntersectionObserver;
    prevRaf = (globalThis as Record<string, unknown>).requestAnimationFrame;
    prevCaf = (globalThis as Record<string, unknown>).cancelAnimationFrame;
  });

  afterEach(async () => {
    await act(async () => {
      root.unmount();
    });
    if (prevIO === undefined) delete (globalThis as Record<string, unknown>).IntersectionObserver;
    else (globalThis as Record<string, unknown>).IntersectionObserver = prevIO;
    if (prevRaf === undefined) delete (globalThis as Record<string, unknown>).requestAnimationFrame;
    else (globalThis as Record<string, unknown>).requestAnimationFrame = prevRaf;
    if (prevCaf === undefined) delete (globalThis as Record<string, unknown>).cancelAnimationFrame;
    else (globalThis as Record<string, unknown>).cancelAnimationFrame = prevCaf;
    dom.cleanup();
  });

  describe("useCovers", () => {
    it("batches multiple cover commits into a single animation frame", async () => {
      const raf = new ManualRafScheduler();
      (globalThis as Record<string, unknown>).requestAnimationFrame = raf.requestAnimationFrame;
      (globalThis as Record<string, unknown>).cancelAnimationFrame = raf.cancelAnimationFrame;

      const books = makeBooks(6);
      const resolvers: Array<() => void> = [];
      (dom.window as Record<string, unknown>).readerApi = {
        hasCover: vi.fn(
          () =>
            new Promise<boolean>((resolve) => {
              resolvers.push(() => resolve(true));
            })
        )
      };

      let commitCount = 0;
      let latestApi!: ReturnType<typeof useCovers>;
      let prevCoverUrls: Map<string, string> | undefined;

      function Harness({ list }: { list: BookRecord[] }) {
        const api = useCovers(list);
        latestApi = api;
        if (prevCoverUrls && prevCoverUrls !== api.coverUrls) {
          commitCount += 1;
        }
        prevCoverUrls = api.coverUrls;
        return null;
      }

      await act(async () => {
        root.render(React.createElement(Harness, { list: books }));
      });
      commitCount = 0;

      // Request all 6 covers (MAX_CONCURRENT = 3)
      await act(async () => {
        for (const b of books) latestApi.requestCover(b);
      });

      // Resolve the first 3 concurrent covers in the same frame
      await act(async () => {
        for (let i = 0; i < 3; i++) resolvers.shift()?.();
        await flushMicrotasks();
      });

      // Resolve the remaining 3 covers in the same frame before RAF fires
      await act(async () => {
        for (let i = 0; i < 3; i++) resolvers.shift()?.();
        await flushMicrotasks();
      });

      // Before RAF flushes, no batched state commit should have occurred yet
      expect(commitCount).toBe(0);
      expect(raf.pendingCount).toBe(1);

      // Flush the single animation frame -> all 6 covers appear in 1 state update
      await act(async () => {
        raf.flushFrame();
      });

      expect(commitCount).toBe(1);
      expect(latestApi.coverUrls.size).toBe(6);
    });

    it("falls back to a microtask when requestAnimationFrame is unavailable", async () => {
      delete (globalThis as Record<string, unknown>).requestAnimationFrame;
      delete (globalThis as Record<string, unknown>).cancelAnimationFrame;

      const books = makeBooks(3);
      (dom.window as Record<string, unknown>).readerApi = {
        hasCover: vi.fn(async () => true)
      };

      let latestApi!: ReturnType<typeof useCovers>;
      function Harness({ list }: { list: BookRecord[] }) {
        latestApi = useCovers(list);
        return null;
      }

      await act(async () => {
        root.render(React.createElement(Harness, { list: books }));
      });

      await act(async () => {
        for (const b of books) latestApi.requestCover(b);
        await flushMicrotasks(10);
      });

      expect(latestApi.coverUrls.size).toBe(3);
    });

    it("cancels pending RAF handle and revokes blob URLs on unmount", async () => {
      const raf = new ManualRafScheduler();
      (globalThis as Record<string, unknown>).requestAnimationFrame = raf.requestAnimationFrame;
      (globalThis as Record<string, unknown>).cancelAnimationFrame = raf.cancelAnimationFrame;

      const books = makeBooks(2);
      (dom.window as Record<string, unknown>).readerApi = {
        hasCover: vi.fn(async () => true)
      };

      let latestApi!: ReturnType<typeof useCovers>;
      function Harness({ list }: { list: BookRecord[] }) {
        latestApi = useCovers(list);
        return null;
      }

      await act(async () => {
        root.render(React.createElement(Harness, { list: books }));
      });

      await act(async () => {
        latestApi.requestCover(books[0]);
        await flushMicrotasks();
      });

      expect(raf.pendingCount).toBe(1);

      await act(async () => {
        root.unmount();
      });

      expect(raf.cancelledIds.length).toBe(1);
      expect(raf.pendingCount).toBe(0);
    });

    it("does not update coverUrls when books updates without removing any book, and prunes when a book is removed", async () => {
      const raf = new ManualRafScheduler();
      (globalThis as Record<string, unknown>).requestAnimationFrame = raf.requestAnimationFrame;
      (globalThis as Record<string, unknown>).cancelAnimationFrame = raf.cancelAnimationFrame;

      const books = makeBooks(3);
      (dom.window as Record<string, unknown>).readerApi = {
        hasCover: vi.fn(async () => true)
      };

      let latestApi!: ReturnType<typeof useCovers>;
      let coverUrlChanges = 0;
      let prevMap: Map<string, string> | undefined;

      function Harness({ list }: { list: BookRecord[] }) {
        const api = useCovers(list);
        latestApi = api;
        if (prevMap && prevMap !== api.coverUrls) {
          coverUrlChanges += 1;
        }
        prevMap = api.coverUrls;
        return null;
      }

      await act(async () => {
        root.render(React.createElement(Harness, { list: books }));
      });

      await act(async () => {
        for (const b of books) latestApi.requestCover(b);
        await flushMicrotasks();
        raf.flushFrame();
      });
      expect(latestApi.coverUrls.size).toBe(3);

      // Re-render with a new array reference containing the exact same book IDs (0 removed)
      coverUrlChanges = 0;
      const updatedBooks = books.map((b) => ({ ...b, title: `${b.title} edited` }));
      await act(async () => {
        root.render(React.createElement(Harness, { list: updatedBooks }));
      });
      expect(coverUrlChanges).toBe(0);

      // Now remove 1 book -> should prune and update coverUrls once
      const fewerBooks = updatedBooks.slice(0, 2);
      await act(async () => {
        root.render(React.createElement(Harness, { list: fewerBooks }));
      });
      expect(coverUrlChanges).toBe(1);
      expect(latestApi.coverUrls.size).toBe(2);
      expect(latestApi.coverUrls.has("book-3")).toBe(false);
    });

    it("works under React 19 StrictMode double-mount", async () => {
      const raf = new ManualRafScheduler();
      (globalThis as Record<string, unknown>).requestAnimationFrame = raf.requestAnimationFrame;
      (globalThis as Record<string, unknown>).cancelAnimationFrame = raf.cancelAnimationFrame;

      const books = makeBooks(2);
      (dom.window as Record<string, unknown>).readerApi = {
        hasCover: vi.fn(async () => true)
      };

      let latestApi!: ReturnType<typeof useCovers>;
      function Harness({ list }: { list: BookRecord[] }) {
        latestApi = useCovers(list);
        return null;
      }

      await act(async () => {
        root.render(React.createElement(StrictMode, null, React.createElement(Harness, { list: books })));
      });

      await act(async () => {
        latestApi.requestCover(books[0]);
        await flushMicrotasks();
        raf.flushFrame();
      });

      expect(latestApi.coverUrls.has("book-1")).toBe(true);
    });

    it("revokes blob URLs when a book is removed or the hook unmounts", async () => {
      const raf = new ManualRafScheduler();
      (globalThis as Record<string, unknown>).requestAnimationFrame = raf.requestAnimationFrame;
      (globalThis as Record<string, unknown>).cancelAnimationFrame = raf.cancelAnimationFrame;

      let seq = 0;
      const revoked: string[] = [];
      const createObjectURLSpy = vi.spyOn(URL, "createObjectURL").mockImplementation(() => `blob:mock-${++seq}`);
      const revokeObjectURLSpy = vi.spyOn(URL, "revokeObjectURL").mockImplementation((url) => {
        revoked.push(url);
      });
      const prevFetch = globalThis.fetch;
      globalThis.fetch = vi.fn(async () => ({
        blob: async () => new Blob(["fake"])
      })) as unknown as typeof fetch;

      try {
        const books = makeBooks(2);
        (dom.window as Record<string, unknown>).readerApi = {
          hasCover: vi.fn(async () => false),
          saveCover: vi.fn(async () => {
            throw new Error("disk full");
          }),
          fetchCoverForBook: vi.fn(async () => false)
        };

        let latestApi!: ReturnType<typeof useCovers>;
        function Harness({ list }: { list: BookRecord[] }) {
          latestApi = useCovers(list);
          return null;
        }

        await act(async () => {
          root.render(React.createElement(Harness, { list: books }));
        });

        await act(async () => {
          for (const b of books) latestApi.requestCover(b);
          await flushMicrotasks(12);
          raf.flushFrame();
        });

        expect(latestApi.coverUrls.get("book-1")).toBe("blob:mock-1");
        expect(latestApi.coverUrls.get("book-2")).toBe("blob:mock-2");

        // Remove book-2 -> revokes blob:mock-2
        await act(async () => {
          root.render(React.createElement(Harness, { list: [books[0]] }));
        });
        expect(revoked).toEqual(["blob:mock-2"]);

        // Unmount -> revokes remaining blob:mock-1
        await act(async () => {
          root.unmount();
        });
        expect(revoked).toEqual(["blob:mock-2", "blob:mock-1"]);
      } finally {
        globalThis.fetch = prevFetch;
        createObjectURLSpy.mockRestore();
        revokeObjectURLSpy.mockRestore();
      }
    });
  });

  describe("50-book benchmark: App + BookShelf + useCovers", () => {
    it("invokes applyReaderTheme 0 times on cover loads, observes each tile once, and unobserves 0 times while mounted", async () => {
      const raf = new ManualRafScheduler();
      (globalThis as Record<string, unknown>).requestAnimationFrame = raf.requestAnimationFrame;
      (globalThis as Record<string, unknown>).cancelAnimationFrame = raf.cancelAnimationFrame;

      const observerRecord = createObserverTracker();
      (globalThis as Record<string, unknown>).IntersectionObserver = MockIntersectionObserver;

      const books = makeBooks(50);
      const pendingResolvers: Array<() => void> = [];

      (dom.window as Record<string, unknown>).readerApi = {
        getPreferences: vi.fn(async () => ({ coverTheme: true }) as Partial<ReaderPreferences>),
        listBooks: vi.fn(async () => books),
        listCollections: vi.fn(async () => []),
        hasCover: vi.fn(
          () =>
            new Promise<boolean>((resolve) => {
              pendingResolvers.push(() => resolve(true));
            })
        ),
        openBook: vi.fn(async (id: string) => books.find((b) => b.id === id))
      };

      await act(async () => {
        root.render(React.createElement(App));
        await flushMicrotasks(10);
      });

      // Reset applyReaderTheme count after initial mount + boot
      applyReaderThemeSpy.mockClear();

      // Trigger intersection for all 50 tiles
      bookTileRenderSpy.mockClear();
      await act(async () => {
        observerRecord.triggerAllIntersecting();
        await flushMicrotasks();
      });

      // Resolve covers in waves (simulating multiple frames across 50 covers)
      let framesFlushed = 0;
      while (pendingResolvers.length > 0) {
        await act(async () => {
          const batch = pendingResolvers.splice(0, 3);
          for (const resolve of batch) resolve();
          await flushMicrotasks(6);
        });
        if (raf.pendingCount > 0) {
          framesFlushed += 1;
          await act(async () => {
            raf.flushFrame();
          });
        }
      }

      // Verify all 50 covers rendered
      const renderedImages = (container as unknown as { querySelectorAll: (s: string) => unknown[] }).querySelectorAll(
        ".cover-art"
      );
      expect(renderedImages.length).toBe(50);

      // Core performance assertions
      expect(applyReaderThemeSpy).toHaveBeenCalledTimes(0);
      expect(observerRecord.observeCalls.length).toBe(50);
      expect(observerRecord.unobserveCalls.length).toBe(0);
      expect(framesFlushed).toBeLessThanOrEqual(18); // ceil(50 / 3) = 17 frames, not 50 commits
      // Each of the 50 tiles re-renders exactly once when its own coverUrl arrives (O(N), not O(N^2))
      expect(bookTileRenderSpy).toHaveBeenCalledTimes(50);
    });

    it("applies cover-derived theme when opening a book with coverTheme enabled and restores base theme on close", async () => {
      const raf = new ManualRafScheduler();
      (globalThis as Record<string, unknown>).requestAnimationFrame = raf.requestAnimationFrame;
      (globalThis as Record<string, unknown>).cancelAnimationFrame = raf.cancelAnimationFrame;

      const observerRecord = createObserverTracker();
      (globalThis as Record<string, unknown>).IntersectionObserver = MockIntersectionObserver;

      const books = makeBooks(3);
      (dom.window as Record<string, unknown>).readerApi = {
        getPreferences: vi.fn(async () => ({ coverTheme: true }) as Partial<ReaderPreferences>),
        listBooks: vi.fn(async () => books),
        listCollections: vi.fn(async () => []),
        hasCover: vi.fn(async () => true),
        openBook: vi.fn(async (id: string) => books.find((b) => b.id === id))
      };

      await act(async () => {
        root.render(React.createElement(App));
        await flushMicrotasks(10);
      });

      // Load covers
      await act(async () => {
        observerRecord.triggerAllIntersecting();
        await flushMicrotasks(10);
        raf.flushFrame();
      });

      applyReaderThemeSpy.mockClear();
      extractSeedFromImageSpy.mockClear();

      // Click first tile's cover button to open the book
      const coverBtn = (container as unknown as { querySelector: (s: string) => { dispatchEvent: (e: MiniEvent) => void } | null }).querySelector(
        ".cover-button"
      );
      expect(coverBtn).not.toBeNull();

      await act(async () => {
        coverBtn!.dispatchEvent(new MiniEvent("click", { bubbles: true }));
        await flushMicrotasks(10);
      });

      expect(extractSeedFromImageSpy).toHaveBeenCalledTimes(1);
      expect(applyReaderThemeSpy).toHaveBeenCalledTimes(1);
      // 4th arg to applyReaderTheme should be the extracted seed
      expect(applyReaderThemeSpy.mock.calls[0][3]).toBe("#ff6600");
      expect(dom.document.documentElement.style.getPropertyValue("--md-sys-color-primary")).toBe("#ff6600");

      // System dark-mode toggle should re-apply cover theme with dark mode
      applyReaderThemeSpy.mockClear();
      await act(async () => {
        dom.setDarkMode(true);
        await flushMicrotasks(6);
      });
      expect(applyReaderThemeSpy).toHaveBeenCalled();
      expect(dom.document.documentElement.dataset.themeMode).toBe("dark");

      // Return to bookshelf -> restores base preference theme (no seedOverride)
      applyReaderThemeSpy.mockClear();
      const backBtn = (container as unknown as { querySelector: (s: string) => { dispatchEvent: (e: MiniEvent) => void } | null }).querySelector(
        ".mock-back-btn"
      );
      expect(backBtn).not.toBeNull();
      await act(async () => {
        backBtn!.dispatchEvent(new MiniEvent("click", { bubbles: true }));
        await flushMicrotasks(10);
      });

      expect(applyReaderThemeSpy).toHaveBeenCalled();
      const lastCall = applyReaderThemeSpy.mock.calls[applyReaderThemeSpy.mock.calls.length - 1];
      expect(lastCall[3]).toBeUndefined();
    });
  });

  describe("BookShelf memoization & single-tile updates", () => {
    it("does not re-render unrelated tiles or churn observers when one tile refetches or updates its cover", async () => {
      const observerRecord = createObserverTracker();
      (globalThis as Record<string, unknown>).IntersectionObserver = MockIntersectionObserver;

      const books = makeBooks(10);
      const t = createTranslator("en-US");
      const stableHandlers = {
        onOpen: vi.fn(),
        onRemove: vi.fn(),
        onEdit: vi.fn(),
        onSelect: vi.fn(),
        onToggleCollection: vi.fn(),
        onRefetchCover: vi.fn(async () => {}),
        onCoverNeeded: vi.fn()
      };
      const emptySelected = new Set<string>();
      const emptyCollections: never[] = [];

      const renderProps = (coverUrls: Map<string, string>, fetchingCoverIds: Set<string>) =>
        React.createElement(BookShelf, {
          books,
          view: "grid",
          coverUrls,
          t,
          selectedIds: emptySelected,
          collections: emptyCollections,
          fetchingCoverIds,
          ...stableHandlers
        });

      await act(async () => {
        root.render(renderProps(new Map(), new Set()));
      });

      expect(observerRecord.observeCalls.length).toBe(10);
      expect(observerRecord.unobserveCalls.length).toBe(0);
      expect(bookTileRenderSpy).toHaveBeenCalledTimes(10);

      // Start refetching cover for book-1 -> ONLY book-1's tile should re-render
      bookTileRenderSpy.mockClear();
      await act(async () => {
        root.render(renderProps(new Map(), new Set(["book-1"])));
      });
      expect(bookTileRenderSpy).toHaveBeenCalledTimes(1);

      // Finish refetching cover for book-1 -> ONLY book-1's tile should re-render
      bookTileRenderSpy.mockClear();
      const nextCovers = new Map([["book-1", "manga-reader://cover/book-1?v=new"]]);
      await act(async () => {
        root.render(renderProps(nextCovers, new Set()));
      });
      expect(bookTileRenderSpy).toHaveBeenCalledTimes(1);

      expect(observerRecord.observeCalls.length).toBe(10);
      expect(observerRecord.unobserveCalls.length).toBe(0);

      // Verify target tile updated its cover image
      const imgs = (container as unknown as { querySelectorAll: (s: string) => Array<{ getAttribute: (n: string) => string | null }> }).querySelectorAll(
        ".cover-art"
      );
      expect(imgs.length).toBe(1);
      expect(imgs[0].getAttribute("src")).toBe("manga-reader://cover/book-1?v=new");
    });

    it("unobserves a tile cleanly when it unmounts", async () => {
      const observerRecord = createObserverTracker();
      (globalThis as Record<string, unknown>).IntersectionObserver = MockIntersectionObserver;

      const books = makeBooks(3);
      const t = createTranslator("en-US");
      const stableHandlers = {
        onOpen: vi.fn(),
        onRemove: vi.fn(),
        onEdit: vi.fn(),
        onSelect: vi.fn(),
        onToggleCollection: vi.fn(),
        onRefetchCover: vi.fn(async () => {}),
        onCoverNeeded: vi.fn()
      };

      const renderWith = (list: BookRecord[]) =>
        React.createElement(BookShelf, {
          books: list,
          view: "grid",
          coverUrls: new Map<string, string>(),
          t,
          selectedIds: new Set<string>(),
          collections: [],
          fetchingCoverIds: new Set<string>(),
          ...stableHandlers
        });

      await act(async () => {
        root.render(renderWith(books));
      });

      expect(observerRecord.observeCalls.length).toBe(3);
      expect(observerRecord.unobserveCalls.length).toBe(0);

      // Remove 1 book
      await act(async () => {
        root.render(renderWith(books.slice(0, 2)));
      });

      expect(observerRecord.observeCalls.length).toBe(3);
      expect(observerRecord.unobserveCalls.length).toBe(1);
    });
  });
});
