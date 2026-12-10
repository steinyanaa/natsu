import { EventEmitter } from "node:events";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { IPC_CHANNELS } from "../channels";
import type { ZLibStatus } from "../types";

interface MockWebContents extends EventEmitter {
  isDestroyed: ReturnType<typeof vi.fn<() => boolean>>;
  off: ReturnType<typeof vi.fn>;
  _destroyed: boolean;
}

class MockBrowserWindow extends EventEmitter {
  private _destroyed = false;
  private readonly _webContents: MockWebContents;
  readonly destroy: ReturnType<typeof vi.fn>;
  readonly loadURL: ReturnType<typeof vi.fn>;
  readonly offSpy: ReturnType<typeof vi.fn>;

  constructor() {
    super();
    const wc = new EventEmitter() as MockWebContents;
    wc._destroyed = false;
    wc.isDestroyed = vi.fn(() => wc._destroyed);
    const originalWcOff = wc.off.bind(wc);
    wc.off = vi.fn((event: string | symbol, listener: (...args: unknown[]) => void) => {
      if (wc._destroyed) {
        throw new TypeError("Object has been destroyed");
      }
      return originalWcOff(event, listener);
    });
    this._webContents = wc;

    const originalWinOff = super.off.bind(this);
    this.offSpy = vi.fn((event: string | symbol, listener: (...args: unknown[]) => void) => {
      if (this._destroyed) {
        throw new TypeError("Object has been destroyed");
      }
      return originalWinOff(event, listener);
    });

    this.destroy = vi.fn(() => {
      this._destroyed = true;
      this._webContents._destroyed = true;
    });

    this.loadURL = vi.fn(() => Promise.resolve());
  }

  override off(event: string | symbol, listener: (...args: unknown[]) => void): this {
    this.offSpy(event, listener);
    return this;
  }

  isDestroyed(): boolean {
    return this._destroyed;
  }

  get webContents(): MockWebContents {
    if (this._destroyed) {
      throw new TypeError("Object has been destroyed");
    }
    return this._webContents;
  }

  /**
   * Simulates Electron closing the window: marks window and webContents as destroyed
   * before emitting the `closed` event.
   */
  simulateUserClose(): void {
    this._destroyed = true;
    this._webContents._destroyed = true;
    this.emit("closed");
  }

  /**
   * Simulates webContents being destroyed while the BrowserWindow wrapper is not yet destroyed.
   */
  markWebContentsDestroyed(): void {
    this._webContents._destroyed = true;
  }

  /**
   * Simulates the window being destroyed externally without emitting `closed`.
   */
  markWindowDestroyed(): void {
    this._destroyed = true;
    this._webContents._destroyed = true;
  }

  /**
   * Direct access to the underlying mock webContents for assertions even after destroy.
   */
  get rawWebContents(): MockWebContents {
    return this._webContents;
  }
}

describe("ipc/handlers/zlib (zlib:login)", () => {
  let handlers: Map<string, () => Promise<ZLibStatus>>;
  let createdWindows: MockBrowserWindow[];
  let mockSession: Record<string, unknown>;
  let fetchZlibAccountMock: ReturnType<typeof vi.fn>;
  let nextLoadURLImpl: (() => Promise<void>) | null;

  beforeEach(() => {
    vi.resetModules();
    handlers = new Map();
    createdWindows = [];
    nextLoadURLImpl = null;
    mockSession = {
      cookies: { get: vi.fn(() => Promise.resolve([])) },
      clearStorageData: vi.fn(() => Promise.resolve())
    };
    fetchZlibAccountMock = vi.fn(() =>
      Promise.resolve({ loggedIn: true, email: "reader@example.com", remaining: 8, dailyLimit: 10 })
    );

    vi.doMock("electron", () => ({
      ipcMain: {
        handle: vi.fn((channel: string, handler: () => Promise<ZLibStatus>) => {
          handlers.set(channel, handler);
        })
      },
      BrowserWindow: class extends MockBrowserWindow {
        constructor() {
          super();
          if (nextLoadURLImpl) {
            this.loadURL.mockImplementation(nextLoadURLImpl);
          }
          createdWindows.push(this);
        }
      },
      session: {
        fromPartition: vi.fn(() => mockSession)
      }
    }));

    vi.doMock("../../services/zlib/account.js", () => ({
      fetchZlibAccount: fetchZlibAccountMock
    }));

    vi.doMock("../../services/store.js", () => ({
      getStore: vi.fn(() => ({
        get: vi.fn(),
        set: vi.fn(),
        delete: vi.fn()
      }))
    }));
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  async function invokeZlibLogin(): Promise<{
    promise: Promise<ZLibStatus>;
    win: MockBrowserWindow;
  }> {
    const { registerZlibHandlers } = await import("./zlib");
    registerZlibHandlers();
    const loginHandler = handlers.get(IPC_CHANNELS.zlibLogin);
    expect(loginHandler).toBeDefined();
    const promise = loginHandler!();
    expect(createdWindows).toHaveLength(1);
    return { promise, win: createdWindows[0]! };
  }

  it("resolves { loggedIn: false } without throwing when user closes the login window", async () => {
    const { promise, win } = await invokeZlibLogin();

    win.simulateUserClose();

    await expect(promise).resolves.toEqual({ loggedIn: false });
    expect(win.rawWebContents.off).not.toHaveBeenCalled();
    expect(win.offSpy).not.toHaveBeenCalled();
    expect(win.destroy).not.toHaveBeenCalled();
    expect(fetchZlibAccountMock).not.toHaveBeenCalled();
  });

  it("resolves { loggedIn: false } when loadURL rejects after the window is destroyed", async () => {
    let rejectLoad!: (reason?: unknown) => void;
    nextLoadURLImpl = () =>
      new Promise<void>((_resolve, reject) => {
        rejectLoad = reject;
      });

    const { promise, win } = await invokeZlibLogin();

    win.markWindowDestroyed();
    rejectLoad(new Error("ERR_ABORTED"));

    await expect(promise).resolves.toEqual({ loggedIn: false });
    expect(win.rawWebContents.off).not.toHaveBeenCalled();
    expect(win.destroy).not.toHaveBeenCalled();
    expect(fetchZlibAccountMock).not.toHaveBeenCalled();
  });

  it("skips webContents.off but still destroys window when webContents is already destroyed", async () => {
    let rejectLoad!: (reason?: unknown) => void;
    nextLoadURLImpl = () =>
      new Promise<void>((_resolve, reject) => {
        rejectLoad = reject;
      });

    const { promise, win } = await invokeZlibLogin();

    win.markWebContentsDestroyed();
    rejectLoad(new Error("ERR_FAILED"));

    await expect(promise).resolves.toEqual({ loggedIn: false });
    expect(win.rawWebContents.isDestroyed).toHaveBeenCalledTimes(1);
    expect(win.rawWebContents.off).not.toHaveBeenCalled();
    expect(win.offSpy).toHaveBeenCalledWith("closed", expect.any(Function));
    expect(win.destroy).toHaveBeenCalledTimes(1);
  });

  it("resolves account status on successful navigation away from /login", async () => {
    const { promise, win } = await invokeZlibLogin();

    // Staying on /login or navigating to an invalid URL should not settle.
    win.rawWebContents.emit("did-navigate", {}, "https://z-library.sk/login?retry=1");
    win.rawWebContents.emit("did-navigate", {}, "not-a-valid-url");
    expect(win.destroy).not.toHaveBeenCalled();

    // Navigating to a non-login path settles login successfully.
    win.rawWebContents.emit("did-navigate", {}, "https://z-library.sk/");

    await expect(promise).resolves.toEqual({
      loggedIn: true,
      email: "reader@example.com",
      remaining: 8,
      dailyLimit: 10
    });
    expect(win.rawWebContents.off).toHaveBeenCalledWith("did-navigate", expect.any(Function));
    expect(win.offSpy).toHaveBeenCalledWith("closed", expect.any(Function));
    expect(win.destroy).toHaveBeenCalledTimes(1);
    expect(fetchZlibAccountMock).toHaveBeenCalledWith(mockSession);
  });

  it("falls back to { loggedIn: true } if fetchZlibAccount rejects after successful navigation", async () => {
    fetchZlibAccountMock.mockRejectedValueOnce(new Error("network timeout"));
    const { promise, win } = await invokeZlibLogin();

    win.rawWebContents.emit("did-navigate", {}, "https://z-library.sk/profile");

    await expect(promise).resolves.toEqual({ loggedIn: true });
    expect(win.destroy).toHaveBeenCalledTimes(1);
  });

  it("resolves { loggedIn: false } and cleans up after the 5-minute timeout", async () => {
    vi.useFakeTimers();
    const { promise, win } = await invokeZlibLogin();

    await vi.advanceTimersByTimeAsync(5 * 60 * 1000);

    await expect(promise).resolves.toEqual({ loggedIn: false });
    expect(win.rawWebContents.off).toHaveBeenCalledWith("did-navigate", expect.any(Function));
    expect(win.offSpy).toHaveBeenCalledWith("closed", expect.any(Function));
    expect(win.destroy).toHaveBeenCalledTimes(1);
    expect(fetchZlibAccountMock).not.toHaveBeenCalled();
  });

  it("ignores duplicate settlement events after initial settlement", async () => {
    let rejectLoad!: (reason?: unknown) => void;
    nextLoadURLImpl = () =>
      new Promise<void>((_resolve, reject) => {
        rejectLoad = reject;
      });

    const { promise, win } = await invokeZlibLogin();

    // First settlement via successful navigation
    win.rawWebContents.emit("did-navigate", {}, "https://z-library.sk/profile");
    // Subsequent events (window closed + loadURL rejection) should be no-ops
    win.emit("closed");
    rejectLoad(new Error("ERR_ABORTED"));

    await expect(promise).resolves.toEqual({
      loggedIn: true,
      email: "reader@example.com",
      remaining: 8,
      dailyLimit: 10
    });
    expect(win.rawWebContents.off).toHaveBeenCalledTimes(1);
    expect(win.offSpy).toHaveBeenCalledTimes(1);
    expect(win.destroy).toHaveBeenCalledTimes(1);
    expect(fetchZlibAccountMock).toHaveBeenCalledTimes(1);
  });
});
