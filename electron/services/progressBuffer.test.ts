import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const backing = new Map<string, Record<string, unknown>>();
let setBooksCalls = 0;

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
      if (this.name === "natsu" && key === "books") {
        setBooksCalls += 1;
      }
      this.data()[key] = value;
    }
  }
  return { default: FakeStore };
});

import type { BookRecord, ReaderProgress } from "../ipc/types";
import { bookToClient, getStore, initStore, updateBook } from "./store";
import { initSessionStore } from "./sessions";
import {
  clearPendingProgress,
  flushProgressUpdates,
  getPendingProgress,
  PROGRESS_FLUSH_DELAY_MS,
  queueProgressUpdate
} from "./progressBuffer";

function makeProgress(percent: number, current = Math.round(percent * 100)): ReaderProgress {
  return {
    kind: "text",
    current,
    total: 100,
    percent,
    updatedAt: `2026-06-08T00:00:${String(current % 60).padStart(2, "0")}.000Z`
  };
}

function makeBook(id: string, progress?: ReaderProgress): BookRecord {
  return {
    id,
    hash: `hash-${id}`,
    title: `Book ${id}`,
    format: "epub",
    fileName: `${id}.epub`,
    filePath: `/books/${id}.epub`,
    size: 1234,
    importedAt: "2026-01-01T00:00:00.000Z",
    bookmarks: [],
    highlights: [],
    coverSeed: 1,
    progress
  };
}

describe("progressBuffer", () => {
  beforeEach(() => {
    vi.useFakeTimers();
    backing.clear();
    setBooksCalls = 0;
    initStore();
    initSessionStore();
    flushProgressUpdates();
  });

  afterEach(() => {
    flushProgressUpdates();
    vi.useRealTimers();
  });

  it("overlays queued progress in bookToClient before the 5000ms flush timer fires", () => {
    const initial = makeProgress(0.1, 10);
    const next = makeProgress(0.42, 42);
    const book = makeBook("b1", initial);
    getStore().set("books", [book]);

    queueProgressUpdate("b1", next);

    const client = bookToClient(book);
    expect(client.progress).toEqual(next);

    // Underlying store is still untouched until the debounce window elapses
    const stored = getStore().get("books", []) as BookRecord[];
    expect(stored[0].progress).toEqual(initial);
  });

  it("merges and consumes queued progress inside updateBook", () => {
    const initial = makeProgress(0.1, 10);
    const queued = makeProgress(0.65, 65);
    const otherQueued = makeProgress(0.25, 25);
    getStore().set("books", [makeBook("b1", initial), makeBook("b2", initial)]);

    queueProgressUpdate("b1", queued);
    queueProgressUpdate("b2", otherQueued);

    const updated = updateBook("b1", (current) => ({
      ...current,
      tags: ["favorite"]
    }));

    expect(updated?.progress).toEqual(queued);
    expect(updated?.tags).toEqual(["favorite"]);
    expect(getPendingProgress("b1")).toBeUndefined();
    expect(getPendingProgress("b2")).toEqual(otherQueued);

    // Persisted store record for b1 now holds queued progress
    const storedAfterUpdate = getStore().get("books", []) as BookRecord[];
    expect(storedAfterUpdate[0].progress).toEqual(queued);
    expect(storedAfterUpdate[0].tags).toEqual(["favorite"]);

    // Subsequent timer flush persists b2 without clobbering b1
    vi.advanceTimersByTime(PROGRESS_FLUSH_DELAY_MS);
    const storedAfterFlush = getStore().get("books", []) as BookRecord[];
    expect(storedAfterFlush[0].progress).toEqual(queued);
    expect(storedAfterFlush[0].tags).toEqual(["favorite"]);
    expect(storedAfterFlush[1].progress).toEqual(otherQueued);
  });

  it("coalesces rapid page turns into a single store write per 5000ms window", () => {
    getStore().set("books", [makeBook("b1", makeProgress(0.1, 10))]);
    setBooksCalls = 0;

    queueProgressUpdate("b1", makeProgress(0.2, 20));
    vi.advanceTimersByTime(1000);
    queueProgressUpdate("b1", makeProgress(0.3, 30));
    vi.advanceTimersByTime(1000);
    const latest = makeProgress(0.4, 40);
    queueProgressUpdate("b1", latest);

    expect(setBooksCalls).toBe(0);

    vi.advanceTimersByTime(PROGRESS_FLUSH_DELAY_MS - 1);
    expect(setBooksCalls).toBe(0);

    vi.advanceTimersByTime(1);
    expect(setBooksCalls).toBe(1);
    const stored = getStore().get("books", []) as BookRecord[];
    expect(stored[0].progress).toEqual(latest);
  });

  it("clears pending progress for deleted books and cancels empty flush timer", () => {
    getStore().set("books", [makeBook("b1", makeProgress(0.1, 10))]);
    setBooksCalls = 0;

    queueProgressUpdate("b1", makeProgress(0.7, 70));
    clearPendingProgress("b1");

    expect(getPendingProgress("b1")).toBeUndefined();
    vi.advanceTimersByTime(PROGRESS_FLUSH_DELAY_MS);
    expect(setBooksCalls).toBe(0);
  });
});
