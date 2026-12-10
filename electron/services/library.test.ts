import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const backing = new Map<string, Record<string, unknown>>();
let tempUserDataDir = "";
let copyFileHook:
  | ((src: string, dest: string, original: typeof fs.copyFile) => Promise<void>)
  | null = null;
let writeFileHook:
  | ((filePath: string, data: unknown, original: typeof fs.writeFile) => Promise<void>)
  | null = null;

vi.mock("electron", () => ({
  app: {
    getLocale: () => "en-US",
    getPath: () => tempUserDataDir
  },
  BrowserWindow: class {},
  net: { fetch: vi.fn() },
  session: {
    defaultSession: { cookies: { get: vi.fn(() => Promise.resolve([])) } },
    fromPartition: vi.fn(() => ({ cookies: { get: vi.fn(() => Promise.resolve([])) } }))
  },
  shell: { openExternal: vi.fn() }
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

vi.mock("node:fs/promises", async (importOriginal) => {
  const actual = await importOriginal<typeof import("node:fs/promises")>();
  const wrapped = {
    ...actual,
    copyFile: vi.fn((src: string, dest: string) =>
      copyFileHook ? copyFileHook(src, dest, actual.copyFile) : actual.copyFile(src, dest)
    ),
    writeFile: vi.fn((filePath: string, data: Parameters<typeof actual.writeFile>[1], options?: Parameters<typeof actual.writeFile>[2]) =>
      writeFileHook
        ? writeFileHook(filePath, data, actual.writeFile)
        : actual.writeFile(filePath, data, options)
    )
  };
  return {
    ...wrapped,
    default: wrapped
  };
});

import type { BookRecord } from "../ipc/types";
import {
  hashBuffer,
  isLikelyHtml,
  bufferLooksLikeFormat,
  sizeLabelFromText,
  importOneBook,
  queueProgressUpdate,
  flushProgressUpdates
} from "./library";
import { importOnlineBuffer } from "./online-import";
import { getStore, initStore } from "./store";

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
    filePath: `/books/${id}.epub`,
    size: 128,
    importedAt: "2026-01-01T00:00:00.000Z",
    bookmarks: [],
    highlights: [],
    coverSeed: 1,
    ...overrides
  };
}

describe("hashBuffer", () => {
  it("is deterministic for identical input", () => {
    expect(hashBuffer(Buffer.from("hello"))).toBe(hashBuffer(Buffer.from("hello")));
  });

  it("differs for different input", () => {
    expect(hashBuffer(Buffer.from("a"))).not.toBe(hashBuffer(Buffer.from("b")));
  });
});

describe("isLikelyHtml", () => {
  it("returns true for buffers starting with <!doctype html>", () => {
    expect(isLikelyHtml(Buffer.from("<!doctype html><html><body></body></html>"))).toBe(true);
  });

  it("returns true for content-type text/html", () => {
    expect(isLikelyHtml(Buffer.from("anything"), "text/html; charset=utf-8")).toBe(true);
  });

  it("returns false for EPUB magic bytes", () => {
    const epub = Buffer.from([0x50, 0x4b, 0x03, 0x04, 0x00, 0x00]);
    expect(isLikelyHtml(epub)).toBe(false);
  });
});

describe("bufferLooksLikeFormat", () => {
  it("matches EPUB by PK magic bytes", () => {
    const epub = Buffer.from([0x50, 0x4b, 0x03, 0x04, 0x00, 0x00, 0x00, 0x00]);
    expect(bufferLooksLikeFormat(epub, "epub")).toBe(true);
  });

  it("matches PDF by %PDF prefix", () => {
    const pdf = Buffer.from("%PDF-1.4\n");
    expect(bufferLooksLikeFormat(pdf, "pdf")).toBe(true);
  });

  it("rejects HTML masquerading as epub", () => {
    const html = Buffer.from("<!doctype html>");
    expect(bufferLooksLikeFormat(html, "epub", "text/html")).toBe(false);
  });
});

describe("sizeLabelFromText", () => {
  it("returns the input cleaned up", () => {
    expect(sizeLabelFromText("  2.5 MB  ")).toBe("2.5 MB");
  });

  it("returns undefined for empty input", () => {
    expect(sizeLabelFromText("")).toBeUndefined();
    expect(sizeLabelFromText(undefined)).toBeUndefined();
  });
});

describe("books store concurrency after awaited disk I/O", () => {
  beforeEach(async () => {
    backing.clear();
    copyFileHook = null;
    writeFileHook = null;
    tempUserDataDir = await fs.mkdtemp(path.join(os.tmpdir(), "natsu-lib-test-"));
    initStore();
  });

  afterEach(async () => {
    flushProgressUpdates();
    copyFileHook = null;
    writeFileHook = null;
    if (tempUserDataDir) {
      await fs.rm(tempUserDataDir, { recursive: true, force: true });
      tempUserDataDir = "";
    }
  });

  it("preserves flushProgressUpdates written while importOneBook awaits fs.copyFile", async () => {
    const existing = makeBook("existing-1", {
      progress: {
        mode: "paged",
        percent: 0.1,
        chapterIndex: 0,
        updatedAt: "2026-01-01T00:00:00.000Z"
      }
    });
    getStore().set("books", [existing]);

    const sourceFile = path.join(tempUserDataDir, "new-book.txt");
    await fs.writeFile(sourceFile, "chapter 1 content", "utf-8");

    const copyStarted = deferred();
    const allowCopyFinish = deferred();
    copyFileHook = async (src, dest, original) => {
      copyStarted.resolve();
      await allowCopyFinish.promise;
      await original(src, dest);
    };

    const importPromise = importOneBook(sourceFile);
    await copyStarted.promise;

    const updatedProgress = {
      mode: "paged" as const,
      percent: 0.75,
      chapterIndex: 3,
      updatedAt: "2026-01-02T00:00:00.000Z"
    };
    queueProgressUpdate(existing.id, updatedProgress);
    flushProgressUpdates();

    allowCopyFinish.resolve();
    const imported = await importPromise;

    expect(imported).toBeDefined();
    const books = getStore().get("books", []);
    expect(books).toHaveLength(2);
    expect(books.find((b) => b.id === imported!.id)).toBeDefined();
    expect(books.find((b) => b.id === existing.id)?.progress).toEqual(updatedProgress);
  });

  it("deduplicates parallel importOneBook calls with the same file hash", async () => {
    const fileA = path.join(tempUserDataDir, "same-a.txt");
    const fileB = path.join(tempUserDataDir, "same-b.txt");
    await fs.writeFile(fileA, "identical book payload", "utf-8");
    await fs.writeFile(fileB, "identical book payload", "utf-8");

    const bothEnteredCopy = deferred();
    const gates = [deferred(), deferred()];
    let copyCount = 0;

    copyFileHook = async (src, dest, original) => {
      const idx = copyCount++;
      if (copyCount === 2) {
        bothEnteredCopy.resolve();
      }
      await gates[idx].promise;
      await original(src, dest);
    };

    const p1 = importOneBook(fileA);
    const p2 = importOneBook(fileB);
    await bothEnteredCopy.promise;

    gates[0].resolve();
    const first = await p1;
    gates[1].resolve();
    const second = await p2;

    expect(first).toBeDefined();
    expect(second).toBeDefined();
    expect(second!.id).toBe(first!.id);
    expect(second!.hash).toBe(first!.hash);

    const books = getStore().get("books", []);
    expect(books).toHaveLength(1);
    expect(books[0].id).toBe(first!.id);
  });

  it("preserves concurrent store updates while importOnlineBuffer awaits fs.writeFile", async () => {
    const existing = makeBook("existing-online");
    getStore().set("books", [existing]);

    const writeStarted = deferred();
    const allowWriteFinish = deferred();
    writeFileHook = async (filePath, data, original) => {
      writeStarted.resolve();
      await allowWriteFinish.promise;
      await original(filePath, data as Buffer);
    };

    const buffer = Buffer.from("PK\x03\x04online-epub-content");
    const importPromise = importOnlineBuffer(
      {
        id: "online-1",
        sourceId: "src-1",
        sourceName: "Test Source",
        title: "Online Book",
        downloadUrl: "https://example.com/online-book.epub"
      },
      "https://example.com/online-book.epub",
      "epub",
      buffer
    );

    await writeStarted.promise;

    const concurrentBook = makeBook("concurrent-2");
    const updatedProgress = {
      mode: "scroll" as const,
      percent: 0.4,
      updatedAt: "2026-01-03T00:00:00.000Z"
    };
    getStore().set("books", [concurrentBook, { ...existing, progress: updatedProgress }]);

    allowWriteFinish.resolve();
    const imported = await importPromise;

    expect(imported).toBeDefined();
    const books = getStore().get("books", []);
    expect(books.map((b) => b.id)).toEqual([imported!.id, concurrentBook.id, existing.id]);
    expect(books.find((b) => b.id === existing.id)?.progress).toEqual(updatedProgress);
  });

  it("deduplicates parallel importOnlineBuffer calls with the same buffer hash", async () => {
    const bothEnteredWrite = deferred();
    const gates = [deferred(), deferred()];
    let writeCount = 0;

    writeFileHook = async (filePath, data, original) => {
      const idx = writeCount++;
      if (writeCount === 2) {
        bothEnteredWrite.resolve();
      }
      await gates[idx].promise;
      await original(filePath, data as Buffer);
    };

    const buffer = Buffer.from("PK\x03\x04duplicate-online-epub");
    const meta = {
      id: "online-dup",
      sourceId: "src-1",
      sourceName: "Test Source",
      title: "Duplicate Online Book",
      downloadUrl: "https://example.com/dup.epub"
    };

    const p1 = importOnlineBuffer(meta, meta.downloadUrl, "epub", buffer);
    const p2 = importOnlineBuffer(meta, meta.downloadUrl, "epub", buffer);
    await bothEnteredWrite.promise;

    gates[0].resolve();
    const first = await p1;
    gates[1].resolve();
    const second = await p2;

    expect(first).toBeDefined();
    expect(second).toBeDefined();
    expect(second!.id).toBe(first!.id);
    expect(getStore().get("books", [])).toHaveLength(1);
  });
});
