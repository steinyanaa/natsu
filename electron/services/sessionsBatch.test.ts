import { beforeEach, describe, expect, it, vi } from "vitest";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import type { BookRecord, ReadingSession } from "../ipc/types";
import { IPC_CHANNELS } from "../ipc/channels";

// In-memory electron-store stand-in with call-count spies per store name.
const backing = new Map<string, Record<string, unknown>>();
const callLog: Array<{ store: string; op: "get" | "set"; key: string }> = [];
const handlers = new Map<string, (...args: unknown[]) => unknown>();

const showSaveDialogMock = vi.fn();
const showOpenDialogMock = vi.fn();

vi.mock("electron", () => ({
  app: {
    getLocale: () => "en-US",
    getPath: () => os.tmpdir()
  },
  ipcMain: {
    handle: vi.fn((channel: string, handler: (...args: unknown[]) => unknown) => {
      handlers.set(channel, handler);
    }),
    on: vi.fn()
  },
  dialog: {
    showSaveDialog: (...args: unknown[]) => showSaveDialogMock(...args),
    showOpenDialog: (...args: unknown[]) => showOpenDialogMock(...args)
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
      callLog.push({ store: this.name, op: "get", key });
      const data = this.data();
      return key in data ? structuredClone(data[key]) : fallback;
    }
    set(key: string, value: unknown) {
      callLog.push({ store: this.name, op: "set", key });
      this.data()[key] = structuredClone(value);
    }
  }
  return { default: FakeStore };
});

import {
  initStore,
  getStore,
  bookToClient,
  booksToClient,
  migrateSessionsOutOfBooks
} from "./store";
import {
  SESSION_CAP,
  initSessionStore,
  getSessions,
  setAllSessions,
  appendSession
} from "./sessions";
import { registerLibraryHandlers } from "../ipc/handlers/library";

function makeSession(bookId: string, index: number, charsRead = 100): ReadingSession {
  const start = new Date(Date.UTC(2026, 0, 1, 0, index)).toISOString();
  const end = new Date(Date.UTC(2026, 0, 1, 0, index, 30)).toISOString();
  return { bookId, start, end, charsRead };
}

function makeBook(id: string, embeddedSessions: ReadingSession[] = []): BookRecord {
  return {
    id,
    hash: `hash-${id}`,
    title: `Book ${id}`,
    format: "epub",
    fileName: `${id}.epub`,
    filePath: path.join(os.tmpdir(), `natsu-test-nonexistent-${id}.epub`),
    size: 1024,
    importedAt: "2026-01-01T00:00:00.000Z",
    bookmarks: [],
    highlights: [],
    coverSeed: 1,
    readingSessions: embeddedSessions
  };
}

function sessionStoreCalls(op?: "get" | "set") {
  return callLog.filter(
    (entry) => entry.store === "natsu-sessions" && (op ? entry.op === op : true)
  );
}

describe("batched session reads and writes", () => {
  beforeEach(() => {
    backing.clear();
    callLog.length = 0;
    handlers.clear();
    showSaveDialogMock.mockReset();
    showOpenDialogMock.mockReset();
    initStore();
    initSessionStore();
    registerLibraryHandlers();
  });

  it("setAllSessions accepts a Map or Record, caps lists to SESSION_CAP, and writes once with zero reads", () => {
    const oversized = Array.from({ length: SESSION_CAP + 25 }, (_, i) =>
      makeSession("b1", i)
    );
    const mapInput = new Map<string, ReadingSession[]>([
      ["b1", oversized],
      ["b2", [makeSession("b2", 1)]]
    ]);

    callLog.length = 0;
    setAllSessions(mapInput);

    expect(sessionStoreCalls("get")).toHaveLength(0);
    expect(sessionStoreCalls("set")).toHaveLength(1);
    const storedB1 = getSessions("b1");
    expect(storedB1).toHaveLength(SESSION_CAP);
    expect(storedB1[0]).toEqual(oversized[25]);
    expect(getSessions("b2")).toEqual([makeSession("b2", 1)]);

    // Also accepts a plain Record
    callLog.length = 0;
    setAllSessions({ b3: oversized });
    expect(sessionStoreCalls("get")).toHaveLength(0);
    expect(sessionStoreCalls("set")).toHaveLength(1);
    expect(getSessions("b3")).toHaveLength(SESSION_CAP);
    expect(getSessions("b1")).toEqual([]);
  });

  it("appendSession performs exactly 1 read and 1 write", () => {
    const s1 = makeSession("b1", 1);
    const s2 = makeSession("b1", 2);
    setAllSessions({ b1: [s1] });

    callLog.length = 0;
    const next = appendSession("b1", s2);

    expect(sessionStoreCalls("get")).toHaveLength(1);
    expect(sessionStoreCalls("set")).toHaveLength(1);
    expect(next).toEqual([s1, s2]);
    expect(getSessions("b1")).toEqual([s1, s2]);
  });

  it("booksToClient on 200 books reads the session store once and matches per-book bookToClient byte-for-byte", () => {
    const books: BookRecord[] = [];
    const sessionsRecord: Record<string, ReadingSession[]> = {};
    for (let i = 0; i < 200; i++) {
      const id = `book-${i}`;
      books.push(makeBook(id, i % 10 === 0 ? [makeSession(id, 999)] : []));
      sessionsRecord[id] = [makeSession(id, 1), makeSession(id, 2)];
    }
    setAllSessions(sessionsRecord);

    callLog.length = 0;
    const batched = booksToClient(books);
    expect(sessionStoreCalls("get")).toHaveLength(1);
    expect(sessionStoreCalls("set")).toHaveLength(0);

    const perBook = books.map((b) => bookToClient(b));
    expect(JSON.stringify(batched)).toBe(JSON.stringify(perBook));
  });

  it("bookToClient guards preloadedSessions with instanceof Map for Array.prototype.map(bookToClient)", () => {
    const books = [makeBook("b1"), makeBook("b2")];
    setAllSessions({
      b1: [makeSession("b1", 1)],
      b2: [makeSession("b2", 2)]
    });

    const mapped = books.map(bookToClient);
    expect(mapped[0].readingSessions).toEqual([makeSession("b1", 1)]);
    expect(mapped[1].readingSessions).toEqual([makeSession("b2", 2)]);
  });

  it("booksToClient falls back safely when the session store is uninitialized", async () => {
    vi.resetModules();
    const freshStore = await import("./store");
    const embedded = [makeSession("u1", 1)];
    const result = freshStore.booksToClient([makeBook("u1", embedded), makeBook("u2")]);
    expect(result).toHaveLength(2);
    expect(result[0].readingSessions).toEqual(embedded);
    expect(result[1].readingSessions).toEqual([]);
  });

  it("migrateSessionsOutOfBooks reads once and writes once before updating books, and writes nothing on a second run", () => {
    const books = Array.from({ length: 20 }, (_, i) =>
      makeBook(`m-${i}`, [makeSession(`m-${i}`, 1), makeSession(`m-${i}`, 2)])
    );
    getStore().set("books", books);
    setAllSessions({ "m-0": [makeSession("m-0", 0)] });

    callLog.length = 0;
    const migrated = migrateSessionsOutOfBooks();

    expect(migrated).toBe(20);
    expect(sessionStoreCalls("get")).toHaveLength(1);
    expect(sessionStoreCalls("set")).toHaveLength(1);

    // Session store write must happen before books store write
    const sessionSetIdx = callLog.findIndex(
      (c) => c.store === "natsu-sessions" && c.op === "set"
    );
    const booksSetIdx = callLog.findIndex(
      (c) => c.store === "natsu" && c.op === "set" && c.key === "books"
    );
    expect(sessionSetIdx).toBeGreaterThanOrEqual(0);
    expect(booksSetIdx).toBeGreaterThan(sessionSetIdx);

    // Existing session for m-0 preserved and merged
    expect(getSessions("m-0")).toHaveLength(3);
    expect(getSessions("m-19")).toHaveLength(2);

    // Second run: no reads or writes to sessions store, no write to books store
    callLog.length = 0;
    expect(migrateSessionsOutOfBooks()).toBe(0);
    expect(sessionStoreCalls("get")).toHaveLength(0);
    expect(sessionStoreCalls("set")).toHaveLength(0);
    expect(callLog.filter((c) => c.store === "natsu" && c.op === "set")).toHaveLength(0);
  });

  it("libraryListBooks, libraryRemoveBook, and libraryRemoveBooks read sessions at most once for 200 books", async () => {
    const books = Array.from({ length: 200 }, (_, i) => makeBook(`b-${i}`));
    const sessionsRecord: Record<string, ReadingSession[]> = {};
    for (const b of books) {
      sessionsRecord[b.id] = [makeSession(b.id, 1)];
    }
    getStore().set("books", books);
    setAllSessions(sessionsRecord);

    const listHandler = handlers.get(IPC_CHANNELS.libraryListBooks)!;
    const removeHandler = handlers.get(IPC_CHANNELS.libraryRemoveBook)!;
    const removeManyHandler = handlers.get(IPC_CHANNELS.libraryRemoveBooks)!;

    // libraryListBooks
    callLog.length = 0;
    const listed = (await listHandler({})) as Array<{ id: string; readingSessions: ReadingSession[] }>;
    expect(listed).toHaveLength(200);
    expect(sessionStoreCalls("get")).toHaveLength(1);

    // libraryRemoveBook
    callLog.length = 0;
    const afterOne = (await removeHandler({}, "b-0")) as Array<{ id: string }>;
    expect(afterOne).toHaveLength(199);
    expect(sessionStoreCalls("get")).toHaveLength(1);

    // libraryRemoveBooks
    callLog.length = 0;
    const afterMany = (await removeManyHandler({}, ["b-1", "b-2", "b-3"])) as Array<{ id: string }>;
    expect(afterMany).toHaveLength(196);
    expect(sessionStoreCalls("get")).toHaveLength(1);
  });

  it("libraryExportData reads sessions once for 200 books and preserves backup JSON format", async () => {
    const books = Array.from({ length: 200 }, (_, i) => makeBook(`exp-${i}`));
    const sessionsRecord: Record<string, ReadingSession[]> = {};
    for (const b of books) {
      sessionsRecord[b.id] = [makeSession(b.id, 1)];
    }
    getStore().set("books", books);
    setAllSessions(sessionsRecord);

    const exportPath = path.join(os.tmpdir(), `natsu-export-test-${Date.now()}.json`);
    showSaveDialogMock.mockResolvedValue({ canceled: false, filePath: exportPath });

    const exportHandler = handlers.get(IPC_CHANNELS.libraryExportData)!;
    callLog.length = 0;
    const ok = await exportHandler({});

    expect(ok).toBe(true);
    expect(sessionStoreCalls("get")).toHaveLength(1);
    expect(sessionStoreCalls("set")).toHaveLength(0);

    const exported = JSON.parse(await fs.readFile(exportPath, "utf-8")) as {
      version: number;
      books: Array<Record<string, unknown>>;
      preferences: Record<string, unknown>;
    };
    await fs.rm(exportPath, { force: true });

    expect(exported.version).toBe(1);
    expect(exported.books).toHaveLength(200);
    expect(exported.books[0].filePath).toBeUndefined();
    expect(exported.books[0].readingSessions).toEqual([makeSession("exp-0", 1)]);
    expect(exported.preferences).toBeDefined();
  });

  it("libraryImportData batches 50 matched books into at most 1 read and 1 write, and skips writes when no sessions are imported", async () => {
    const existingBooks = Array.from({ length: 50 }, (_, i) => makeBook(`imp-${i}`));
    const existingSessions: Record<string, ReadingSession[]> = {};
    for (const b of existingBooks) {
      existingSessions[b.id] = [makeSession(b.id, 1)];
    }
    getStore().set("books", existingBooks);
    setAllSessions(existingSessions);

    const importHandler = handlers.get(IPC_CHANNELS.libraryImportData)!;

    // 1. Import with incoming sessions for all 50 matched books
    const importWithSessionsPath = path.join(os.tmpdir(), `natsu-import-sessions-${Date.now()}.json`);
    const backupWithSessions = {
      version: 1,
      books: existingBooks.map((b) => ({
        id: b.id,
        hash: b.hash,
        readingSessions: [makeSession(b.id, 1), makeSession(b.id, 2)]
      }))
    };
    await fs.writeFile(importWithSessionsPath, JSON.stringify(backupWithSessions), "utf-8");
    showOpenDialogMock.mockResolvedValue({ canceled: false, filePaths: [importWithSessionsPath] });

    callLog.length = 0;
    const ok1 = await importHandler({});
    await fs.rm(importWithSessionsPath, { force: true });

    expect(ok1).toBe(true);
    expect(sessionStoreCalls("get")).toHaveLength(1);
    expect(sessionStoreCalls("set")).toHaveLength(1);
    expect(getSessions("imp-0")).toEqual([makeSession("imp-0", 1), makeSession("imp-0", 2)]);
    expect(getSessions("imp-49")).toEqual([makeSession("imp-49", 1), makeSession("imp-49", 2)]);

    // 2. Import with NO readingSessions on any book -> 0 session reads, 0 session writes
    const importNoSessionsPath = path.join(os.tmpdir(), `natsu-import-nosessions-${Date.now()}.json`);
    const backupNoSessions = {
      version: 1,
      books: existingBooks.map((b) => ({
        id: b.id,
        hash: b.hash,
        bookmarks: b.bookmarks
      }))
    };
    await fs.writeFile(importNoSessionsPath, JSON.stringify(backupNoSessions), "utf-8");
    showOpenDialogMock.mockResolvedValue({ canceled: false, filePaths: [importNoSessionsPath] });

    callLog.length = 0;
    const ok2 = await importHandler({});
    await fs.rm(importNoSessionsPath, { force: true });

    expect(ok2).toBe(true);
    expect(sessionStoreCalls("get")).toHaveLength(0);
    expect(sessionStoreCalls("set")).toHaveLength(0);
  });
});
