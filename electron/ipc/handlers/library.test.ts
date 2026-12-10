import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";

const backing = new Map<string, Record<string, unknown>>();
const handlers = new Map<string, (event: unknown, ...args: unknown[]) => unknown>();

const mockShowSaveDialog = vi.fn();
const mockShowOpenDialog = vi.fn();

vi.mock("electron", () => ({
  app: {
    getLocale: () => "en-US",
    getPath: () => os.tmpdir()
  },
  ipcMain: {
    handle: (channel: string, fn: (event: unknown, ...args: unknown[]) => unknown) => {
      handlers.set(channel, fn);
    }
  },
  dialog: {
    showSaveDialog: (...args: unknown[]) => mockShowSaveDialog(...args),
    showOpenDialog: (...args: unknown[]) => mockShowOpenDialog(...args)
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

import { IPC_CHANNELS } from "../channels";
import type { BookRecord, ClientBookRecord, ReaderProgress } from "../types";
import { getStore, initStore } from "../../services/store";
import { initSessionStore } from "../../services/sessions";
import {
  flushProgressUpdates,
  getPendingProgress,
  PROGRESS_FLUSH_DELAY_MS
} from "../../services/progressBuffer";
import { registerLibraryHandlers } from "./library";

function invoke<T = unknown>(channel: string, ...args: unknown[]): T {
  const handler = handlers.get(channel);
  if (!handler) {
    throw new Error(`No handler registered for ${channel}`);
  }
  return handler({}, ...args) as T;
}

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
    filePath: path.join(os.tmpdir(), `natsu-test-${id}.epub`),
    size: 512,
    importedAt: "2026-01-01T00:00:00.000Z",
    bookmarks: [],
    highlights: [],
    coverSeed: 1,
    progress
  };
}

describe("library IPC handlers with read-through progress buffer", () => {
  let tempDir: string;

  beforeEach(async () => {
    vi.useFakeTimers();
    backing.clear();
    handlers.clear();
    mockShowSaveDialog.mockReset();
    mockShowOpenDialog.mockReset();
    initStore();
    initSessionStore();
    flushProgressUpdates();
    registerLibraryHandlers();
    tempDir = await fs.mkdtemp(path.join(os.tmpdir(), "natsu-lib-test-"));
  });

  afterEach(async () => {
    flushProgressUpdates();
    vi.useRealTimers();
    await fs.rm(tempDir, { recursive: true, force: true });
  });

  it("returns queued progress from libraryListBooks, libraryOpenBook, and librarySaveReadingSession within 5s", () => {
    const initial = makeProgress(0.1, 10);
    const next = makeProgress(0.55, 55);
    getStore().set("books", [makeBook("b1", initial)]);

    invoke(IPC_CHANNELS.librarySaveProgress, "b1", next);

    const listed = invoke<ClientBookRecord[]>(IPC_CHANNELS.libraryListBooks);
    expect(listed[0].progress).toEqual(next);

    const sessionResult = invoke<ClientBookRecord>(IPC_CHANNELS.librarySaveReadingSession, "b1", {
      bookId: "b1",
      start: "2026-06-08T00:00:00.000Z",
      end: "2026-06-08T00:05:00.000Z",
      charsRead: 500
    });
    expect(sessionResult.progress).toEqual(next);

    const opened = invoke<ClientBookRecord>(IPC_CHANNELS.libraryOpenBook, "b1");
    expect(opened.progress).toEqual(next);
    expect(opened.lastOpenedAt).toBeDefined();
  });

  it("preserves and persists queued progress across bookmark, highlight, tag, and metadata updates", () => {
    const initial = makeProgress(0.1, 10);
    const next = makeProgress(0.48, 48);
    getStore().set("books", [makeBook("b1", initial)]);

    invoke(IPC_CHANNELS.librarySaveProgress, "b1", next);
    const withBookmark = invoke<ClientBookRecord>(IPC_CHANNELS.librarySaveBookmark, "b1", {
      id: "bm-1",
      label: "Page 48",
      progress: next,
      createdAt: "2026-06-08T00:00:00.000Z"
    });
    expect(withBookmark.progress).toEqual(next);
    expect(withBookmark.bookmarks).toHaveLength(1);

    const next2 = makeProgress(0.62, 62);
    invoke(IPC_CHANNELS.librarySaveProgress, "b1", next2);
    const withHighlight = invoke<ClientBookRecord>(IPC_CHANNELS.librarySaveHighlight, "b1", {
      id: "hl-1",
      text: "Sample",
      color: "yellow",
      chapterId: "ch-1",
      createdAt: "2026-06-08T00:01:00.000Z"
    });
    expect(withHighlight.progress).toEqual(next2);
    expect(withHighlight.highlights).toHaveLength(1);

    const next3 = makeProgress(0.75, 75);
    invoke(IPC_CHANNELS.librarySaveProgress, "b1", next3);
    const withTags = invoke<ClientBookRecord>(IPC_CHANNELS.libraryUpdateBookTags, "b1", ["sci-fi"]);
    expect(withTags.progress).toEqual(next3);

    const next4 = makeProgress(0.88, 88);
    invoke(IPC_CHANNELS.librarySaveProgress, "b1", next4);
    const withMeta = invoke<ClientBookRecord>(IPC_CHANNELS.libraryUpdateBookMeta, "b1", {
      title: "Updated Title"
    });
    expect(withMeta.progress).toEqual(next4);
    expect(withMeta.title).toBe("Updated Title");
  });

  it("flushes queued progress into the exported JSON payload in libraryExportData", async () => {
    const initial = makeProgress(0.1, 10);
    const queued = makeProgress(0.72, 72);
    getStore().set("books", [makeBook("b1", initial)]);

    invoke(IPC_CHANNELS.librarySaveProgress, "b1", queued);

    const exportPath = path.join(tempDir, "backup.json");
    mockShowSaveDialog.mockResolvedValue({ canceled: false, filePath: exportPath });

    const ok = await invoke<Promise<boolean>>(IPC_CHANNELS.libraryExportData);
    expect(ok).toBe(true);

    const exported = JSON.parse(await fs.readFile(exportPath, "utf-8")) as {
      books: Array<{ id: string; progress?: ReaderProgress }>;
    };
    expect(exported.books[0].progress).toEqual(queued);
  });

  it("flushes pending updates before merge in libraryImportData so delayed timer does not overwrite imported progress", async () => {
    const initial = makeProgress(0.1, 10);
    const queued = makeProgress(0.8, 80);
    const importedProgress = makeProgress(0.35, 35);
    getStore().set("books", [makeBook("b1", initial)]);

    // Queue progress so the 5000ms debounce timer is active
    invoke(IPC_CHANNELS.librarySaveProgress, "b1", queued);
    expect(getPendingProgress("b1")).toEqual(queued);

    const backupPath = path.join(tempDir, "import.json");
    await fs.writeFile(
      backupPath,
      JSON.stringify({
        version: 1,
        books: [
          {
            id: "b1",
            hash: "hash-b1",
            progress: importedProgress,
            bookmarks: [],
            highlights: []
          }
        ]
      }),
      "utf-8"
    );

    mockShowOpenDialog.mockResolvedValue({ canceled: false, filePaths: [backupPath] });
    const ok = await invoke<Promise<boolean>>(IPC_CHANNELS.libraryImportData);
    expect(ok).toBe(true);

    // Advance past 5000ms — imported progress must remain intact
    vi.advanceTimersByTime(PROGRESS_FLUSH_DELAY_MS + 1000);

    const listed = invoke<ClientBookRecord[]>(IPC_CHANNELS.libraryListBooks);
    expect(listed[0].progress).toEqual(importedProgress);
    const stored = getStore().get("books", []) as BookRecord[];
    expect(stored[0].progress).toEqual(importedProgress);
  });

  it("clears pending progress entries in libraryRemoveBook and libraryRemoveBooks", async () => {
    const b1 = makeBook("b1", makeProgress(0.1, 10));
    const b2 = makeBook("b2", makeProgress(0.1, 10));
    const b3 = makeBook("b3", makeProgress(0.1, 10));
    await fs.writeFile(b1.filePath, "a");
    await fs.writeFile(b2.filePath, "b");
    await fs.writeFile(b3.filePath, "c");
    getStore().set("books", [b1, b2, b3]);

    invoke(IPC_CHANNELS.librarySaveProgress, "b1", makeProgress(0.5, 50));
    invoke(IPC_CHANNELS.librarySaveProgress, "b2", makeProgress(0.6, 60));
    invoke(IPC_CHANNELS.librarySaveProgress, "b3", makeProgress(0.7, 70));

    await invoke<Promise<ClientBookRecord[]>>(IPC_CHANNELS.libraryRemoveBook, "b1");
    expect(getPendingProgress("b1")).toBeUndefined();
    expect(getPendingProgress("b2")).toBeDefined();

    await invoke<Promise<ClientBookRecord[]>>(IPC_CHANNELS.libraryRemoveBooks, ["b2", "b3"]);
    expect(getPendingProgress("b2")).toBeUndefined();
    expect(getPendingProgress("b3")).toBeUndefined();
  });
});
