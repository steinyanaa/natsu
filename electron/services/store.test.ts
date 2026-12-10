import { beforeEach, describe, expect, it, vi } from "vitest";

const backing = new Map<string, Record<string, unknown>>();
let getBooksCallCount = 0;

// systemLanguage() calls app.getLocale(); mock electron's app for the node-env test.
vi.mock("electron", () => ({
  app: {
    getLocale: () => "en-US"
  }
}));

vi.mock("electron-store", () => {
  class FakeStore {
    private name: string;
    private defaults: Record<string, unknown>;
    constructor(opts: { name: string; defaults: Record<string, unknown> }) {
      this.name = opts.name;
      this.defaults = opts.defaults;
      if (!backing.has(this.name)) {
        backing.set(this.name, structuredClone(opts.defaults));
      }
    }
    private data(): Record<string, unknown> {
      let d = backing.get(this.name);
      if (!d) {
        d = structuredClone(this.defaults);
        backing.set(this.name, d);
      }
      return d;
    }
    get(key: string, fallback?: unknown) {
      if (key === "books") {
        getBooksCallCount += 1;
      }
      const data = this.data();
      return key in data ? data[key] : fallback;
    }
    set(keyOrObj: string | Record<string, unknown>, value?: unknown) {
      const data = this.data();
      if (typeof keyOrObj === "object" && keyOrObj !== null) {
        Object.assign(data, keyOrObj);
      } else {
        data[keyOrObj] = value;
      }
    }
    delete(key: string) {
      delete this.data()[key];
    }
    clear() {
      backing.set(this.name, structuredClone(this.defaults));
    }
  }
  return { default: FakeStore };
});

import type { BookRecord, ReaderPreferences } from "../ipc/types";
import {
  defaultPreferences,
  migratePreferences,
  normalizeOnlineSources,
  defaultOnlineSource,
  bookToClient,
  initStore,
  getStore,
  getBookProtocolMeta,
  invalidateBookProtocolIndex
} from "./store";

describe("defaultPreferences", () => {
  it("returns a preference object with required keys", () => {
    const prefs = defaultPreferences();
    expect(prefs.theme).toBeDefined();
    expect(prefs.fontFamily).toBeDefined();
    expect(prefs.onlineSources.length).toBeGreaterThan(0);
  });

  it("derives language from the system locale", () => {
    expect(defaultPreferences().language).toBe("en-US");
  });

  it("keeps reading focus disabled by default", () => {
    expect(defaultPreferences().readingFocus).toBe(false);
  });

  it("enables single-key shortcuts by default", () => {
    expect(defaultPreferences().singleKeyShortcuts).toBe(true);
  });
});

describe("migratePreferences", () => {
  it("returns the input mostly untouched when no legacy fields present", () => {
    const input: Partial<ReaderPreferences> = { fontSize: 18, preferencesVersion: 3 };
    const out = migratePreferences(input);
    expect(out.fontSize).toBe(18);
  });

  it("preserves user preference values across migration", () => {
    const input: Partial<ReaderPreferences> = { fontSize: 22, preferencesVersion: 3 };
    const out = migratePreferences(input);
    expect(out.fontSize).toBe(22);
  });

  it("migrates older preferences with reading focus disabled", () => {
    const out = migratePreferences({ preferencesVersion: 3 });
    expect(out.readingFocus).toBe(false);
    expect(out.singleKeyShortcuts).toBe(true);
    expect(out.preferencesVersion).toBe(6);
  });

  it("preserves explicit singleKeyShortcuts=false during migration", () => {
    const out = migratePreferences({ preferencesVersion: 6, singleKeyShortcuts: false });
    expect(out.singleKeyShortcuts).toBe(false);
  });
});

describe("normalizeOnlineSources", () => {
  it("returns the default gutenberg source when input is empty", () => {
    const out = normalizeOnlineSources(undefined);
    expect(out.length).toBeGreaterThan(0);
    expect(out[0].kind).toBe("gutenberg");
    expect(out[0].kind).toBe(defaultOnlineSource().kind);
  });

  it("treats a legacy string URL (second arg) as a fallback source", () => {
    const out = normalizeOnlineSources(undefined, "https://example.test/api");
    expect(out.some((s) => s.value === "https://example.test/api")).toBe(true);
  });

  it("filters non-gutenberg entries with empty value", () => {
    const out = normalizeOnlineSources([
      { id: "a", name: "no value", kind: "url", value: "" },
      { id: "b", name: "with value", kind: "url", value: "https://ok.test" }
    ]);
    expect(out.some((s) => s.value === "https://ok.test")).toBe(true);
    expect(out.some((s) => s.kind === "url" && s.value === "")).toBe(false);
  });
});

describe("bookToClient", () => {
  it("strips filePath and adds a manga-reader fileUrl", () => {
    const book: BookRecord = {
      id: "abc",
      hash: "h",
      title: "T",
      format: "epub",
      fileName: "t.epub",
      filePath: "/secret/path/t.epub",
      size: 100,
      importedAt: "2026-05-24T00:00:00.000Z",
      bookmarks: [],
      highlights: [],
      coverSeed: 1
    };
    const client = bookToClient(book);
    expect((client as unknown as { filePath?: string }).filePath).toBeUndefined();
    expect(client.fileUrl).toBe("manga-reader://book/abc");
  });

  it("defaults highlights to empty array", () => {
    const book = {
      id: "x",
      hash: "h",
      title: "T",
      format: "epub" as const,
      fileName: "t.epub",
      filePath: "/p",
      size: 1,
      importedAt: "2026-05-24",
      bookmarks: [],
      highlights: undefined as unknown as [],
      coverSeed: 1
    };
    const client = bookToClient(book as unknown as BookRecord);
    expect(client.highlights).toEqual([]);
  });
});

function makeBookRecord(id: string, filePath: string, format: BookRecord["format"] = "epub"): BookRecord {
  return {
    id,
    hash: `hash-${id}`,
    title: `Title ${id}`,
    format,
    fileName: `${id}.${format}`,
    filePath,
    size: 123,
    importedAt: "2026-05-24T00:00:00.000Z",
    bookmarks: [],
    highlights: [],
    coverSeed: 1
  };
}

describe("book protocol index", () => {
  beforeEach(() => {
    backing.clear();
    getBooksCallCount = 0;
    invalidateBookProtocolIndex();
  });

  it("throws 'Store not initialized' when called before initStore()", async () => {
    vi.resetModules();
    const freshStore = await import("./store");
    expect(() => freshStore.getBookProtocolMeta("b1")).toThrow(/Store not initialized/);
  });

  it("populates lazily once and serves subsequent hits and misses from memory", () => {
    initStore();
    backing.set("natsu", {
      books: [makeBookRecord("b1", "/books/b1.pdf", "pdf")],
      preferences: {},
      collections: []
    });

    expect(getBookProtocolMeta("b1")).toEqual({ filePath: "/books/b1.pdf", format: "pdf" });
    expect(getBookProtocolMeta("b1")).toEqual({ filePath: "/books/b1.pdf", format: "pdf" });
    expect(getBookProtocolMeta("missing")).toBeUndefined();
    expect(getBookProtocolMeta("missing")).toBeUndefined();
    expect(getBooksCallCount).toBe(1);
  });

  it("updates immediately after store.set('books', ...) adds, modifies, or removes books", () => {
    initStore();
    const store = getStore();

    // Warm the index (empty initially)
    expect(getBookProtocolMeta("b1")).toBeUndefined();
    expect(getBooksCallCount).toBe(1);

    // Add a book
    store.set("books", [makeBookRecord("b1", "/books/v1.epub", "epub")]);
    expect(getBookProtocolMeta("b1")).toEqual({ filePath: "/books/v1.epub", format: "epub" });

    // Modify filePath and format
    store.set("books", [
      makeBookRecord("b1", "/books/v2.pdf", "pdf"),
      makeBookRecord("b2", "/books/b2.cbz", "cbz")
    ]);
    expect(getBookProtocolMeta("b1")).toEqual({ filePath: "/books/v2.pdf", format: "pdf" });
    expect(getBookProtocolMeta("b2")).toEqual({ filePath: "/books/b2.cbz", format: "cbz" });

    // Remove a book
    store.set("books", [makeBookRecord("b2", "/books/b2.cbz", "cbz")]);
    expect(getBookProtocolMeta("b1")).toBeUndefined();
    expect(getBookProtocolMeta("b2")).toEqual({ filePath: "/books/b2.cbz", format: "cbz" });

    // None of the set("books", ...) updates required re-reading store.get("books")
    expect(getBooksCallCount).toBe(1);
  });

  it("updates when store.set receives an object containing books and ignores unrelated keys", () => {
    initStore();
    const store = getStore();

    expect(getBookProtocolMeta("b1")).toBeUndefined();
    expect(getBooksCallCount).toBe(1);

    store.set({ books: [makeBookRecord("b1", "/books/obj.pdf", "pdf")] });
    expect(getBookProtocolMeta("b1")).toEqual({ filePath: "/books/obj.pdf", format: "pdf" });

    // Unrelated key write should not invalidate the index
    store.set("preferences", defaultPreferences());
    expect(getBookProtocolMeta("b1")).toEqual({ filePath: "/books/obj.pdf", format: "pdf" });
    expect(getBooksCallCount).toBe(1);
  });

  it("reloads from the store after invalidateBookProtocolIndex(), delete('books'), or clear()", () => {
    initStore();
    const store = getStore();

    store.set("books", [makeBookRecord("b1", "/books/b1.epub", "epub")]);
    expect(getBookProtocolMeta("b1")).toEqual({ filePath: "/books/b1.epub", format: "epub" });
    expect(getBooksCallCount).toBe(0);

    // Simulate external mutation + explicit invalidation
    backing.set("natsu", {
      books: [makeBookRecord("b1", "/books/reloaded.pdf", "pdf")],
      preferences: {},
      collections: []
    });
    invalidateBookProtocolIndex();
    expect(getBookProtocolMeta("b1")).toEqual({ filePath: "/books/reloaded.pdf", format: "pdf" });
    expect(getBooksCallCount).toBe(1);

    // delete("books") invalidates the index
    store.delete("books" as never);
    expect(getBookProtocolMeta("b1")).toBeUndefined();
    expect(getBooksCallCount).toBe(2);

    // clear() invalidates the index
    store.set("books", [makeBookRecord("b2", "/books/b2.pdf", "pdf")]);
    expect(getBookProtocolMeta("b2")).toEqual({ filePath: "/books/b2.pdf", format: "pdf" });
    store.clear();
    expect(getBookProtocolMeta("b2")).toBeUndefined();
    expect(getBooksCallCount).toBe(3);
  });
});
