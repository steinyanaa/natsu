import { beforeEach, describe, expect, it, vi } from "vitest";

const backing = new Map<string, Record<string, unknown>>();
const handlers = new Map<string, (...args: unknown[]) => unknown>();
let rmHook: ((targetPath: string) => Promise<void>) | null = null;
const recordOrphanMock = vi.fn(async (_filePath: string) => {});

vi.mock("electron", () => ({
  ipcMain: {
    handle: vi.fn((channel: string, handler: (...args: unknown[]) => unknown) => {
      handlers.set(channel, handler);
    })
  },
  dialog: {
    showOpenDialog: vi.fn(),
    showSaveDialog: vi.fn()
  },
  app: {
    getLocale: () => "en-US",
    getPath: () => "/tmp/natsu-test"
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
      const data = this.data();
      return key in data ? data[key] : fallback;
    }
    set(key: string, value: unknown) {
      this.data()[key] = value;
    }
  }
  return { default: FakeStore };
});

vi.mock("node:fs/promises", () => {
  const rm = vi.fn(async (targetPath: string) => {
    if (rmHook) {
      await rmHook(targetPath);
    }
  });
  return {
    default: {
      rm,
      mkdir: vi.fn(async () => undefined),
      readFile: vi.fn(async () => ""),
      writeFile: vi.fn(async () => undefined)
    },
    rm
  };
});

vi.mock("../../services/orphans.js", () => ({
  recordOrphan: (filePath: string) => recordOrphanMock(filePath)
}));

import { IPC_CHANNELS } from "../channels";
import type { BookRecord, ClientBookRecord } from "../types";
import { getStore, initStore } from "../../services/store";
import { registerLibraryHandlers } from "./library";

function deferred<T = void>() {
  let resolve!: (value: T | PromiseLike<T>) => void;
  let reject!: (reason?: unknown) => void;
  const promise = new Promise<T>((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { promise, resolve, reject };
}

function makeBook(id: string, overrides: Partial<BookRecord> = {}): BookRecord {
  return {
    id,
    hash: `hash-${id}`,
    title: `Book ${id}`,
    format: "epub",
    fileName: `${id}.epub`,
    filePath: `/library/${id}.epub`,
    size: 100,
    importedAt: "2026-01-01T00:00:00.000Z",
    bookmarks: [],
    highlights: [],
    coverSeed: 1,
    ...overrides
  };
}

describe("library IPC removal handlers concurrency", () => {
  beforeEach(() => {
    backing.clear();
    handlers.clear();
    rmHook = null;
    recordOrphanMock.mockClear();
    initStore();
    registerLibraryHandlers();
  });

  it("keeps both deletions when two libraryRemoveBook calls overlap", async () => {
    const b1 = makeBook("b1");
    const b2 = makeBook("b2");
    const b3 = makeBook("b3");
    getStore().set("books", [b1, b2, b3]);

    const b1RmStarted = deferred();
    const b2RmStarted = deferred();
    const allowB1Rm = deferred();
    const allowB2Rm = deferred();

    rmHook = async (targetPath: string) => {
      if (targetPath === b1.filePath) {
        b1RmStarted.resolve();
        await allowB1Rm.promise;
      } else if (targetPath === b2.filePath) {
        b2RmStarted.resolve();
        await allowB2Rm.promise;
      }
    };

    const removeBook = handlers.get(IPC_CHANNELS.libraryRemoveBook) as (
      event: unknown,
      id: string
    ) => Promise<ClientBookRecord[]>;

    const p1 = removeBook({}, b1.id);
    const p2 = removeBook({}, b2.id);

    await Promise.all([b1RmStarted.promise, b2RmStarted.promise]);

    allowB1Rm.resolve();
    await p1;

    allowB2Rm.resolve();
    const finalResult = await p2;

    expect(finalResult.map((b) => b.id)).toEqual(["b3"]);
    expect(getStore().get("books", []).map((b) => b.id)).toEqual(["b3"]);
  });

  it("preserves concurrent imports and progress updates while libraryRemoveBook awaits disk I/O", async () => {
    const b1 = makeBook("b1");
    const b2 = makeBook("b2");
    getStore().set("books", [b1, b2]);

    const rmStarted = deferred();
    const allowRm = deferred();
    rmHook = async (targetPath: string) => {
      if (targetPath === b1.filePath) {
        rmStarted.resolve();
        await allowRm.promise;
      }
    };

    const removeBook = handlers.get(IPC_CHANNELS.libraryRemoveBook) as (
      event: unknown,
      id: string
    ) => Promise<ClientBookRecord[]>;

    const removePromise = removeBook({}, b1.id);
    await rmStarted.promise;

    const addedBook = makeBook("b-added");
    const updatedProgress = {
      mode: "paged" as const,
      percent: 0.6,
      chapterIndex: 2,
      updatedAt: "2026-01-04T00:00:00.000Z"
    };
    getStore().set("books", [addedBook, b1, { ...b2, progress: updatedProgress }]);

    allowRm.resolve();
    const result = await removePromise;

    expect(result.map((b) => b.id)).toEqual(["b-added", "b2"]);
    expect(result.find((b) => b.id === "b2")?.progress).toEqual(updatedProgress);
    expect(getStore().get("books", []).map((b) => b.id)).toEqual(["b-added", "b2"]);
  });

  it("handles overlapping libraryRemoveBooks calls and concurrent additions without losing updates", async () => {
    const b1 = makeBook("b1");
    const b2 = makeBook("b2");
    const b3 = makeBook("b3");
    const b4 = makeBook("b4");
    getStore().set("books", [b1, b2, b3, b4]);

    const batch1Started = deferred();
    const batch2Started = deferred();
    const allowBatch1 = deferred();
    const allowBatch2 = deferred();

    rmHook = async (targetPath: string) => {
      if (targetPath === b1.filePath) {
        batch1Started.resolve();
        await allowBatch1.promise;
      } else if (targetPath === b3.filePath) {
        batch2Started.resolve();
        await allowBatch2.promise;
      }
    };

    const removeBooks = handlers.get(IPC_CHANNELS.libraryRemoveBooks) as (
      event: unknown,
      ids: string[]
    ) => Promise<ClientBookRecord[]>;

    const p1 = removeBooks({}, ["b1", "b2"]);
    const p2 = removeBooks({}, ["b3", "b2", "non-existent"]);

    await Promise.all([batch1Started.promise, batch2Started.promise]);

    const concurrentImport = makeBook("b5");
    getStore().set("books", [concurrentImport, ...getStore().get("books", [])]);

    allowBatch1.resolve();
    await p1;

    allowBatch2.resolve();
    const finalResult = await p2;

    expect(finalResult.map((b) => b.id)).toEqual(["b5", "b4"]);
    expect(getStore().get("books", []).map((b) => b.id)).toEqual(["b5", "b4"]);
  });

  it("records orphan when fs.rm fails and still removes the book from the fresh store", async () => {
    const b1 = makeBook("b1");
    const b2 = makeBook("b2");
    getStore().set("books", [b1, b2]);

    rmHook = async (targetPath: string) => {
      if (targetPath === b1.filePath) {
        throw new Error("EBUSY");
      }
    };

    const removeBook = handlers.get(IPC_CHANNELS.libraryRemoveBook) as (
      event: unknown,
      id: string
    ) => Promise<ClientBookRecord[]>;

    const result = await removeBook({}, b1.id);

    expect(recordOrphanMock).toHaveBeenCalledWith(b1.filePath);
    expect(result.map((b) => b.id)).toEqual(["b2"]);
    expect(getStore().get("books", []).map((b) => b.id)).toEqual(["b2"]);
  });
});
