import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const { getPathMock, logErrorMock, storeOptionsLog, forcedErrorRef } = vi.hoisted(() => ({
  getPathMock: vi.fn<() => string>(),
  logErrorMock: vi.fn(),
  storeOptionsLog: [] as Array<{ name: string; clearInvalidConfig?: boolean }>,
  forcedErrorRef: { current: null as Error | null }
}));

let currentUserDataDir = "";

vi.mock("electron", () => ({
  app: {
    getPath: getPathMock
  }
}));

vi.mock("./logger.js", () => ({
  log: {
    info: vi.fn(),
    warn: vi.fn(),
    error: logErrorMock
  }
}));

// Realistic electron-store stand-in that mirrors conf's JSON parse and
// clearInvalidConfig behavior against currentUserDataDir.
vi.mock("electron-store", () => {
  class FileBackedStore<T extends Record<string, any>> {
    private data: T;
    readonly path: string;

    constructor(opts: { name: string; defaults: T; clearInvalidConfig?: boolean }) {
      storeOptionsLog.push({
        name: opts.name,
        clearInvalidConfig: opts.clearInvalidConfig
      });

      if (forcedErrorRef.current) {
        throw forcedErrorRef.current;
      }

      this.path = path.join(currentUserDataDir, `${opts.name}.json`);
      let parsed: Partial<T> = {};

      if (fs.existsSync(this.path)) {
        const raw = fs.readFileSync(this.path, "utf8");
        try {
          parsed = JSON.parse(raw) as Partial<T>;
        } catch (error) {
          if (error instanceof SyntaxError && opts.clearInvalidConfig) {
            parsed = {};
            fs.writeFileSync(this.path, JSON.stringify(opts.defaults, null, 2), "utf8");
          } else {
            throw error;
          }
        }
      }

      this.data = { ...structuredClone(opts.defaults), ...parsed };
    }

    get<K extends keyof T>(key: K, fallback?: T[K]): T[K] {
      return key in this.data ? this.data[key] : (fallback as T[K]);
    }

    set<K extends keyof T>(key: K, value: T[K]): void {
      this.data[key] = value;
      fs.writeFileSync(this.path, JSON.stringify(this.data, null, 2), "utf8");
    }
  }

  return { default: FileBackedStore };
});

import { openStoreWithRecovery } from "./storeRecovery";

describe("openStoreWithRecovery", () => {
  beforeEach(() => {
    currentUserDataDir = fs.mkdtempSync(path.join(os.tmpdir(), "natsu-store-recovery-"));
    getPathMock.mockReset();
    getPathMock.mockImplementation(() => currentUserDataDir);
    logErrorMock.mockReset();
    storeOptionsLog.length = 0;
    forcedErrorRef.current = null;
  });

  afterEach(() => {
    vi.restoreAllMocks();
    fs.rmSync(currentUserDataDir, { recursive: true, force: true });
  });

  it("opens valid JSON without creating a backup or touching app.getPath", () => {
    const filePath = path.join(currentUserDataDir, "natsu.json");
    fs.writeFileSync(filePath, JSON.stringify({ books: [{ id: "b1" }], collections: [] }), "utf8");

    const store = openStoreWithRecovery<{ books: Array<{ id: string }>; collections: string[] }>({
      name: "natsu",
      defaults: { books: [], collections: [] }
    });

    expect(store.get("books")).toEqual([{ id: "b1" }]);
    expect(storeOptionsLog).toEqual([{ name: "natsu", clearInvalidConfig: undefined }]);
    expect(getPathMock).not.toHaveBeenCalled();
    expect(logErrorMock).not.toHaveBeenCalled();
    expect(fs.readdirSync(currentUserDataDir)).toEqual(["natsu.json"]);
  });

  it("backs up corrupted natsu.json and recovers with defaults", () => {
    const corruptContent = "{ not valid json !!!";
    const filePath = path.join(currentUserDataDir, "natsu.json");
    fs.writeFileSync(filePath, corruptContent, "utf8");

    const store = openStoreWithRecovery<{ books: unknown[]; collections: unknown[] }>({
      name: "natsu",
      defaults: { books: [], collections: [] }
    });

    expect(store.get("books")).toEqual([]);
    expect(store.get("collections")).toEqual([]);
    expect(storeOptionsLog).toEqual([
      { name: "natsu", clearInvalidConfig: undefined },
      { name: "natsu", clearInvalidConfig: true }
    ]);

    const files = fs.readdirSync(currentUserDataDir);
    const backupFile = files.find((f) => /^natsu\.corrupt-.+\.json$/.test(f));
    expect(backupFile).toBeDefined();
    expect(fs.readFileSync(path.join(currentUserDataDir, backupFile!), "utf8")).toBe(corruptContent);

    expect(logErrorMock).toHaveBeenCalledTimes(1);
    expect(String(logErrorMock.mock.calls[0][0])).toContain(backupFile!);
  });

  it("backs up corrupted natsu-sessions.json and recovers with defaults", () => {
    const corruptContent = '{"sessions": [broken';
    const filePath = path.join(currentUserDataDir, "natsu-sessions.json");
    fs.writeFileSync(filePath, corruptContent, "utf8");

    const store = openStoreWithRecovery<{ sessions: Record<string, unknown[]> }>({
      name: "natsu-sessions",
      defaults: { sessions: {} }
    });

    expect(store.get("sessions")).toEqual({});
    expect(storeOptionsLog).toEqual([
      { name: "natsu-sessions", clearInvalidConfig: undefined },
      { name: "natsu-sessions", clearInvalidConfig: true }
    ]);

    const files = fs.readdirSync(currentUserDataDir);
    const backupFile = files.find((f) => /^natsu-sessions\.corrupt-.+\.json$/.test(f));
    expect(backupFile).toBeDefined();
    expect(fs.readFileSync(path.join(currentUserDataDir, backupFile!), "utf8")).toBe(corruptContent);

    expect(logErrorMock).toHaveBeenCalledTimes(1);
    expect(String(logErrorMock.mock.calls[0][0])).toContain(backupFile!);
  });

  it("falls back to copyFileSync when renameSync fails on a locked file", () => {
    const corruptContent = "{locked corrupt json";
    const filePath = path.join(currentUserDataDir, "natsu.json");
    fs.writeFileSync(filePath, corruptContent, "utf8");

    vi.spyOn(fs, "renameSync").mockImplementation(() => {
      const err = new Error("EBUSY: resource busy or locked") as NodeJS.ErrnoException;
      err.code = "EBUSY";
      throw err;
    });

    const store = openStoreWithRecovery<{ books: unknown[] }>({
      name: "natsu",
      defaults: { books: [] }
    });

    expect(store.get("books")).toEqual([]);
    expect(storeOptionsLog).toEqual([
      { name: "natsu", clearInvalidConfig: undefined },
      { name: "natsu", clearInvalidConfig: true }
    ]);

    const files = fs.readdirSync(currentUserDataDir);
    const backupFile = files.find((f) => /^natsu\.corrupt-.+\.json$/.test(f));
    expect(backupFile).toBeDefined();
    expect(fs.readFileSync(path.join(currentUserDataDir, backupFile!), "utf8")).toBe(corruptContent);
    expect(logErrorMock).toHaveBeenCalledTimes(1);
    expect(String(logErrorMock.mock.calls[0][0])).toContain(backupFile!);
  });

  it("still recovers with clearInvalidConfig when both renameSync and copyFileSync fail", () => {
    const filePath = path.join(currentUserDataDir, "natsu.json");
    fs.writeFileSync(filePath, "{corrupt", "utf8");

    vi.spyOn(fs, "renameSync").mockImplementation(() => {
      throw new Error("EPERM: rename failed");
    });
    vi.spyOn(fs, "copyFileSync").mockImplementation(() => {
      throw new Error("ENOSPC: no space left on device");
    });

    const store = openStoreWithRecovery<{ books: unknown[] }>({
      name: "natsu",
      defaults: { books: [] }
    });

    expect(store.get("books")).toEqual([]);
    expect(storeOptionsLog).toEqual([
      { name: "natsu", clearInvalidConfig: undefined },
      { name: "natsu", clearInvalidConfig: true }
    ]);
    expect(logErrorMock).toHaveBeenCalledTimes(1);
  });

  it("rethrows non-SyntaxError errors without backing up or retrying", () => {
    const eacces = new Error("EACCES: permission denied") as NodeJS.ErrnoException;
    eacces.code = "EACCES";
    forcedErrorRef.current = eacces;

    expect(() =>
      openStoreWithRecovery<{ books: unknown[] }>({
        name: "natsu",
        defaults: { books: [] }
      })
    ).toThrow("EACCES: permission denied");

    expect(storeOptionsLog).toEqual([{ name: "natsu", clearInvalidConfig: undefined }]);
    expect(getPathMock).not.toHaveBeenCalled();
    expect(logErrorMock).not.toHaveBeenCalled();
  });
});
