import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

let mockUserDataDir = "";
const backing = new Map<string, Record<string, unknown>>();

vi.mock("electron", () => ({
  app: {
    getLocale: () => "en-US",
    getPath: (name: string) => {
      if (name === "userData") {
        return mockUserDataDir;
      }
      return mockUserDataDir;
    }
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

const mockLog = vi.hoisted(() => ({
  info: vi.fn(),
  warn: vi.fn(),
  error: vi.fn()
}));

vi.mock("./logger.js", () => ({
  log: mockLog
}));

import type { BookRecord } from "../ipc/types.js";
import { hashBuffer, importOneBook } from "./library.js";
import { clearOrphan, recordOrphan, sweepOrphans } from "./orphans.js";
import { getStore, initStore } from "./store.js";

function makeBook(id: string, filePath: string): BookRecord {
  return {
    id,
    hash: `hash-${id}`,
    title: `Book ${id}`,
    format: "epub",
    fileName: `${id}.epub`,
    filePath,
    size: 16,
    importedAt: "2026-01-01T00:00:00.000Z",
    bookmarks: [],
    highlights: [],
    coverSeed: 1
  };
}

async function readOrphansJson(): Promise<string[]> {
  const raw = await fs.readFile(path.join(mockUserDataDir, "orphans.json"), "utf-8");
  return JSON.parse(raw) as string[];
}

async function fileExists(targetPath: string): Promise<boolean> {
  try {
    await fs.stat(targetPath);
    return true;
  } catch {
    return false;
  }
}

describe("orphans service", () => {
  beforeEach(async () => {
    mockUserDataDir = await fs.mkdtemp(path.join(os.tmpdir(), "natsu-orphans-test-"));
    backing.clear();
    mockLog.info.mockClear();
    mockLog.warn.mockClear();
    mockLog.error.mockClear();
    initStore();
  });

  afterEach(async () => {
    vi.restoreAllMocks();
    if (mockUserDataDir) {
      await fs.rm(mockUserDataDir, { recursive: true, force: true });
    }
  });

  it("sweepOrphans skips and removes an entry owned by an active BookRecord while keeping the file on disk", async () => {
    const libraryDir = path.join(mockUserDataDir, "library");
    await fs.mkdir(libraryDir, { recursive: true });
    const activeBookPath = path.join(libraryDir, "active-book.epub");
    await fs.writeFile(activeBookPath, "active-book-content");

    getStore().set("books", [makeBook("active-book", activeBookPath)]);
    await recordOrphan(activeBookPath);

    await sweepOrphans();

    expect(await fileExists(activeBookPath)).toBe(true);
    expect(await readOrphansJson()).toEqual([]);
    expect(mockLog.info).toHaveBeenCalledWith(
      expect.stringContaining("skipping active library file"),
      activeBookPath
    );
  });

  it("sweepOrphans deletes unreferenced orphan files, drops ENOENT entries, and retains locked files that fail fs.rm", async () => {
    const libraryDir = path.join(mockUserDataDir, "library");
    await fs.mkdir(libraryDir, { recursive: true });

    const unreferencedPath = path.join(libraryDir, "orphan.epub");
    const missingPath = path.join(libraryDir, "already-gone.epub");
    const lockedPath = path.join(libraryDir, "locked.epub");

    await fs.writeFile(unreferencedPath, "orphan-content");
    await fs.writeFile(lockedPath, "locked-content");

    await recordOrphan(unreferencedPath);
    await recordOrphan(missingPath);
    await recordOrphan(lockedPath);

    const realRm = fs.rm.bind(fs);
    vi.spyOn(fs, "rm").mockImplementation(async (targetPath, options) => {
      if (path.resolve(String(targetPath)) === path.resolve(lockedPath)) {
        const err = new Error("resource busy or locked") as NodeJS.ErrnoException;
        err.code = "EBUSY";
        throw err;
      }
      return realRm(targetPath, options);
    });

    await sweepOrphans();

    expect(await fileExists(unreferencedPath)).toBe(false);
    expect(await fileExists(lockedPath)).toBe(true);
    expect(await readOrphansJson()).toEqual([lockedPath]);
  });

  it("sweepOrphans catches errors and skips deletion when getStore() is not initialized", async () => {
    const libraryDir = path.join(mockUserDataDir, "library");
    await fs.mkdir(libraryDir, { recursive: true });
    const bookPath = path.join(libraryDir, "protected.epub");
    await fs.writeFile(bookPath, "content");
    await fs.writeFile(
      path.join(mockUserDataDir, "orphans.json"),
      JSON.stringify([bookPath]),
      "utf-8"
    );

    vi.resetModules();
    const freshOrphans = await import("./orphans.js");
    await freshOrphans.sweepOrphans();

    expect(await fileExists(bookPath)).toBe(true);
    expect(await readOrphansJson()).toEqual([bookPath]);
    expect(mockLog.error).toHaveBeenCalledWith("orphans: sweep failed", expect.any(Error));
  });

  it("recordOrphan deduplicates equivalent paths using normalization", async () => {
    const libraryDir = path.join(mockUserDataDir, "library");
    const canonicalPath = path.join(libraryDir, "dup.epub");
    const nonCanonicalPath = path.join(libraryDir, "sub", "..", "dup.epub");

    await recordOrphan(canonicalPath);
    await recordOrphan(nonCanonicalPath);

    expect(await readOrphansJson()).toEqual([canonicalPath]);
  });

  it("clearOrphan removes a matching path, leaves other paths intact, and handles missing orphans.json safely", async () => {
    const orphansPath = path.join(mockUserDataDir, "orphans.json");
    const targetPath = path.join(mockUserDataDir, "library", "target.epub");
    const otherPath = path.join(mockUserDataDir, "library", "other.epub");

    // Missing orphans.json should not throw or create the file
    await expect(clearOrphan(targetPath)).resolves.toBeUndefined();
    expect(await fileExists(orphansPath)).toBe(false);

    // Record both paths, then clear only targetPath (even via non-canonical form)
    await recordOrphan(targetPath);
    await recordOrphan(otherPath);

    const nonCanonicalTarget = path.join(mockUserDataDir, "library", "nested", "..", "target.epub");
    await clearOrphan(nonCanonicalTarget);

    expect(await readOrphansJson()).toEqual([otherPath]);
  });

  it("importOneBook clears a previously recorded orphan entry for the reused SHA-256 storedPath", async () => {
    const sourceDir = path.join(mockUserDataDir, "downloads");
    const libraryDir = path.join(mockUserDataDir, "library");
    await fs.mkdir(sourceDir, { recursive: true });
    await fs.mkdir(libraryDir, { recursive: true });

    const content = Buffer.from("PK\x03\x04reimported-epub-content");
    const sourcePath = path.join(sourceDir, "reimport.epub");
    await fs.writeFile(sourcePath, content);

    const expectedHash = hashBuffer(content);
    const expectedId = expectedHash.slice(0, 20);
    const expectedStoredPath = path.join(libraryDir, `${expectedId}.epub`);

    // Simulate a prior failed deletion leaving expectedStoredPath in orphans.json
    await recordOrphan(expectedStoredPath);
    expect(await readOrphansJson()).toEqual([expectedStoredPath]);

    const imported = await importOneBook(sourcePath);

    expect(imported).toBeDefined();
    expect(imported?.id).toBe(expectedId);
    expect(await fileExists(expectedStoredPath)).toBe(true);
    expect(await readOrphansJson()).toEqual([]);

    // Subsequent startup sweep must leave the re-imported file intact
    await sweepOrphans();
    expect(await fileExists(expectedStoredPath)).toBe(true);
  });
});
