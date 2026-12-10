import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

const backing = new Map<string, Record<string, unknown>>();
let getBooksCallCount = 0;

vi.mock("electron", () => ({
  app: {
    getLocale: () => "en-US",
    getPath: () => os.tmpdir()
  },
  net: {
    fetch: vi.fn()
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

import type { BookRecord } from "../ipc/types.js";
import { handleBookProtocol, parseRangeHeader } from "./protocol.js";
import { initStore, invalidateBookProtocolIndex } from "./store.js";

function makeBook(id: string, filePath: string, format: BookRecord["format"] = "pdf"): BookRecord {
  return {
    id,
    hash: `hash-${id}`,
    title: `Book ${id}`,
    format,
    fileName: path.basename(filePath),
    filePath,
    size: 1024,
    importedAt: "2026-01-01T00:00:00.000Z",
    bookmarks: [],
    highlights: [],
    coverSeed: 1
  };
}

describe("parseRangeHeader", () => {
  const size = 1000;

  it("returns null when there is no range header", () => {
    expect(parseRangeHeader(null, size)).toBeNull();
    expect(parseRangeHeader("", size)).toBeNull();
  });

  it("parses a full open-ended range bytes=0-", () => {
    expect(parseRangeHeader("bytes=0-", size)).toEqual({ start: 0, end: 999 });
  });

  it("parses an explicit inclusive range bytes=100-200", () => {
    expect(parseRangeHeader("bytes=100-200", size)).toEqual({ start: 100, end: 200 });
  });

  it("parses an open-ended range from an offset bytes=500-", () => {
    expect(parseRangeHeader("bytes=500-", size)).toEqual({ start: 500, end: 999 });
  });

  it("parses a suffix range bytes=-500 as the last N bytes", () => {
    expect(parseRangeHeader("bytes=-500", size)).toEqual({ start: 500, end: 999 });
  });

  it("clamps a suffix range larger than the resource to the whole resource", () => {
    expect(parseRangeHeader("bytes=-5000", size)).toEqual({ start: 0, end: 999 });
  });

  it("clamps an end past EOF to size-1", () => {
    expect(parseRangeHeader("bytes=900-99999", size)).toEqual({ start: 900, end: 999 });
  });

  it("tolerates surrounding whitespace", () => {
    expect(parseRangeHeader("  bytes=0-10  ", size)).toEqual({ start: 0, end: 10 });
  });

  it("treats a start at or past EOF as unsatisfiable", () => {
    expect(parseRangeHeader("bytes=1000-", size)).toBe("unsatisfiable");
    expect(parseRangeHeader("bytes=1500-2000", size)).toBe("unsatisfiable");
  });

  it("treats an inverted range (end < start) as unsatisfiable", () => {
    expect(parseRangeHeader("bytes=500-100", size)).toBe("unsatisfiable");
  });

  it("treats a zero-length suffix as unsatisfiable", () => {
    expect(parseRangeHeader("bytes=-0", size)).toBe("unsatisfiable");
  });

  it("treats any range against an empty resource as unsatisfiable", () => {
    expect(parseRangeHeader("bytes=0-", 0)).toBe("unsatisfiable");
    expect(parseRangeHeader("bytes=0-100", 0)).toBe("unsatisfiable");
  });

  it("returns null for garbage headers", () => {
    expect(parseRangeHeader("bytes=", size)).toBeNull();
    expect(parseRangeHeader("bytes=-", size)).toBeNull();
    expect(parseRangeHeader("items=0-100", size)).toBeNull();
    expect(parseRangeHeader("bytes=abc-def", size)).toBeNull();
    expect(parseRangeHeader("bytes=0-100, 200-300", size)).toBeNull();
    expect(parseRangeHeader("totally not a range", size)).toBeNull();
  });
});

describe("handleBookProtocol", () => {
  let tmpDir: string;
  let pdfPath: string;
  const payload = Buffer.from("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ".repeat(32));

  beforeAll(async () => {
    tmpDir = await fs.mkdtemp(path.join(os.tmpdir(), "natsu-protocol-test-"));
    pdfPath = path.join(tmpDir, "sample.pdf");
    await fs.writeFile(pdfPath, payload);
  });

  afterAll(async () => {
    await fs.rm(tmpDir, { recursive: true, force: true });
  });

  beforeEach(() => {
    backing.clear();
    getBooksCallCount = 0;
    invalidateBookProtocolIndex();
    initStore();
    // Seed persisted books directly in backing storage so the first lookup exercises lazy loading.
    backing.set("natsu", {
      books: [
        makeBook("book-1", pdfPath, "pdf"),
        makeBook("book-missing-file", path.join(tmpDir, "does-not-exist.pdf"), "pdf")
      ],
      preferences: {},
      collections: []
    });
  });

  it("serves HTTP 200 for a full book request with expected headers and body", async () => {
    const response = await handleBookProtocol(new Request("manga-reader://book/book-1"));

    expect(response.status).toBe(200);
    expect(response.headers.get("content-type")).toBe("application/pdf");
    expect(response.headers.get("accept-ranges")).toBe("bytes");
    expect(response.headers.get("content-length")).toBe(String(payload.length));
    expect(response.headers.get("cache-control")).toBe("no-store");

    const body = Buffer.from(await response.arrayBuffer());
    expect(body.equals(payload)).toBe(true);
  });

  it("serves HTTP 206 for a satisfiable Range request with exact byte slice and headers", async () => {
    const start = 10;
    const end = 73;
    const response = await handleBookProtocol(
      new Request("manga-reader://book/book-1", {
        headers: { range: `bytes=${start}-${end}` }
      })
    );

    expect(response.status).toBe(206);
    expect(response.headers.get("content-type")).toBe("application/pdf");
    expect(response.headers.get("content-range")).toBe(`bytes ${start}-${end}/${payload.length}`);
    expect(response.headers.get("accept-ranges")).toBe("bytes");
    expect(response.headers.get("content-length")).toBe(String(end - start + 1));
    expect(response.headers.get("cache-control")).toBe("no-store");

    const body = Buffer.from(await response.arrayBuffer());
    expect(body.equals(payload.subarray(start, end + 1))).toBe(true);
  });

  it("returns HTTP 404 when the book ID is not in the store", async () => {
    const response = await handleBookProtocol(new Request("manga-reader://book/no-such-book"));

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("Book not found");
  });

  it("returns HTTP 404 when the book file is missing on disk", async () => {
    const response = await handleBookProtocol(new Request("manga-reader://book/book-missing-file"));

    expect(response.status).toBe(404);
    expect(await response.text()).toBe("Book file missing");
  });

  it("returns HTTP 416 for an unsatisfiable Range request", async () => {
    const response = await handleBookProtocol(
      new Request("manga-reader://book/book-1", {
        headers: { range: `bytes=${payload.length}-` }
      })
    );

    expect(response.status).toBe(416);
    expect(response.headers.get("content-range")).toBe(`bytes */${payload.length}`);
    expect(response.headers.get("accept-ranges")).toBe("bytes");
    expect(response.headers.get("cache-control")).toBe("no-store");
    expect(await response.text()).toBe("Requested range not satisfiable");
  });

  it("reads store.get('books') only once across repeated Range and 404 requests", async () => {
    const chunkSize = 64;
    for (let i = 0; i < 20; i++) {
      const start = i * chunkSize;
      const end = start + chunkSize - 1;
      const res = await handleBookProtocol(
        new Request("manga-reader://book/book-1", {
          headers: { range: `bytes=${start}-${end}` }
        })
      );
      expect(res.status).toBe(206);
      const chunk = Buffer.from(await res.arrayBuffer());
      expect(chunk.equals(payload.subarray(start, end + 1))).toBe(true);
    }

    // Repeated 404 lookups should also stay in memory without re-reading disk.
    for (let i = 0; i < 5; i++) {
      const missing = await handleBookProtocol(new Request(`manga-reader://book/missing-${i}`));
      expect(missing.status).toBe(404);
    }

    expect(getBooksCallCount).toBe(1);
  });
});
