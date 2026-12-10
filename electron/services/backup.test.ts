import { beforeEach, describe, expect, it, vi } from "vitest";

const backing = new Map<string, Record<string, unknown>>();

vi.mock("electron", () => ({
  app: { getLocale: () => "en-US" }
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
      const data = this.data();
      return key in data ? data[key] : fallback;
    }
    set(key: string, value: unknown) {
      this.data()[key] = value;
    }
  }
  return { default: FakeStore };
});

import type { BookRecord, Collection, ReadingSession } from "../ipc/types";
import { initStore, getStore } from "./store";
import { initSessionStore, getSessions, setSessions } from "./sessions";
import { buildBackupPayload, importBackupPayload, mergeCollections } from "./backup";

function makeBook(overrides: Partial<BookRecord> = {}): BookRecord {
  return {
    id: "0123456789abcdef0123",
    hash: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    title: "Test Book",
    format: "epub",
    fileName: "test.epub",
    filePath: "/Users/test/Library/Application Support/Natsu/library/0123456789abcdef0123.epub",
    size: 2048,
    importedAt: "2026-01-01T00:00:00.000Z",
    bookmarks: [],
    highlights: [],
    coverSeed: 12345,
    tags: ["manga"],
    ...overrides
  };
}

describe("mergeCollections", () => {
  it("merges collections by ID and deduplicates bookIds while preserving existing entries", () => {
    const existing: Collection[] = [
      { id: "c1", name: "Favorites", bookIds: ["b1", "b2"], color: "#ff0000", createdAt: "2026-01-01T00:00:00Z" },
      { id: "c2", name: "Local Only", bookIds: ["b3"], createdAt: "2026-01-02T00:00:00Z" }
    ];
    const incoming: Partial<Collection>[] = [
      { id: "c1", name: "Top Favorites", bookIds: ["b2", "b4"], color: "#00ff00", createdAt: "2026-01-05T00:00:00Z" },
      { id: "c3", name: "Imported", bookIds: ["b5", "b5"], createdAt: "2026-01-06T00:00:00Z" }
    ];

    const merged = mergeCollections(existing, incoming);
    expect(merged).toHaveLength(3);
    expect(merged[0]).toEqual({
      id: "c1",
      name: "Top Favorites",
      bookIds: ["b1", "b2", "b4"],
      color: "#00ff00",
      createdAt: "2026-01-01T00:00:00Z"
    });
    expect(merged[1].id).toBe("c2");
    expect(merged[2]).toEqual({
      id: "c3",
      name: "Imported",
      bookIds: ["b5"],
      createdAt: "2026-01-06T00:00:00Z"
    });
  });
});

describe("buildBackupPayload and importBackupPayload", () => {
  beforeEach(() => {
    backing.clear();
    initStore();
    initSessionStore();
  });

  it("exports version 1 backup with collections, re-attached sessions, and no filePath", () => {
    const book = makeBook();
    const session: ReadingSession = {
      bookId: book.id,
      start: "2026-02-01T10:00:00Z",
      end: "2026-02-01T10:30:00Z",
      charsRead: 4200
    };
    const collection: Collection = {
      id: "col-1",
      name: "Reading List",
      bookIds: [book.id],
      color: "#35a7d8",
      createdAt: "2026-02-01T00:00:00Z"
    };

    getStore().set("books", [book]);
    getStore().set("collections", [collection]);
    setSessions(book.id, [session]);

    const payload = buildBackupPayload();
    expect(payload.version).toBe(1);
    expect(payload.books).toHaveLength(1);
    expect((payload.books[0] as unknown as { filePath?: string }).filePath).toBeUndefined();
    expect(payload.books[0].readingSessions).toEqual([session]);
    expect(payload.books[0].tags).toEqual(["manga"]);
    expect(payload.collections).toEqual([collection]);
    expect(payload.preferences).toBeDefined();
  });

  it("imports backup with collections, tags, progress, sessions, and v6 preference migration", () => {
    const book = makeBook({ tags: ["old"] });
    const existingCollection: Collection = {
      id: "col-1",
      name: "Reading List",
      bookIds: [book.id],
      createdAt: "2026-01-01T00:00:00Z"
    };
    getStore().set("books", [book]);
    getStore().set("collections", [existingCollection]);
    setSessions(book.id, [
      { bookId: book.id, start: "2026-02-01T10:00:00Z", end: "2026-02-01T10:30:00Z", charsRead: 1000 }
    ]);

    const ok = importBackupPayload({
      version: 1,
      books: [
        {
          id: book.id,
          hash: book.hash,
          title: book.title,
          tags: ["manga", "favorites"],
          progress: {
            kind: "epub",
            current: 5,
            total: 20,
            percent: 25,
            chapterId: "ch-5",
            chapterOffset: 0.4,
            pageIndex: 12,
            pageOffset: 0.25,
            updatedAt: "2026-02-02T12:00:00Z"
          },
          readingSessions: [
            { bookId: book.id, start: "2026-02-01T10:00:00Z", end: "2026-02-01T10:30:00Z", charsRead: 1000 },
            { bookId: book.id, start: "2026-02-02T11:00:00Z", end: "2026-02-02T11:20:00Z", charsRead: 2000 }
          ]
        }
      ],
      preferences: {
        preferencesVersion: 3,
        fontSize: 21,
        preloadIntensity: "high",
        pageTurnDistance: "compact",
        readerChromeDelayMs: 2500,
        comicNightFilter: "dim"
      },
      collections: [
        { id: "col-1", name: "Reading List", bookIds: [book.id, "other-book"], createdAt: "2026-01-01T00:00:00Z" },
        { id: "col-2", name: "Completed", bookIds: [book.id], color: "#00aa88", createdAt: "2026-02-02T00:00:00Z" }
      ]
    });

    expect(ok).toBe(true);
    const updatedBooks = getStore().get("books", []) as BookRecord[];
    expect(updatedBooks[0].tags).toEqual(["manga", "favorites"]);
    expect(updatedBooks[0].progress?.chapterId).toBe("ch-5");
    expect(updatedBooks[0].progress?.pageIndex).toBe(12);
    expect(getSessions(book.id)).toHaveLength(2);

    const prefs = getStore().get("preferences");
    expect(prefs.preferencesVersion).toBe(6);
    expect(prefs.fontSize).toBe(21);
    expect(prefs.preloadIntensity).toBe("high");
    expect(prefs.comicNightFilter).toBe("dim");

    const collections = getStore().get("collections", []) as Collection[];
    expect(collections).toHaveLength(2);
    expect(collections[0].bookIds).toEqual([book.id, "other-book"]);
    expect(collections[1].id).toBe("col-2");
  });

  it("imports legacy version 1 backup without collections while preserving existing collections", () => {
    const book = makeBook();
    const existingCollection: Collection = {
      id: "col-keep",
      name: "Keep Me",
      bookIds: [book.id],
      createdAt: "2026-01-01T00:00:00Z"
    };
    getStore().set("books", [book]);
    getStore().set("collections", [existingCollection]);

    const ok = importBackupPayload({
      version: 1,
      books: [
        {
          id: book.id,
          hash: book.hash,
          progress: {
            kind: "text",
            current: 2,
            percent: 50,
            updatedAt: "2026-02-03T00:00:00Z"
          }
        }
      ],
      preferences: { fontSize: 20 }
    });

    expect(ok).toBe(true);
    expect(getStore().get("collections", [])).toEqual([existingCollection]);
    const updatedBooks = getStore().get("books", []) as BookRecord[];
    expect(updatedBooks[0].progress?.percent).toBe(50);
  });
});
