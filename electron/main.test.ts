import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const {
  whenReadyMock,
  appOnMock,
  appQuitMock,
  showErrorBoxMock,
  registerSchemesMock,
  protocolHandleMock,
  initStoreMock,
  initSessionStoreMock,
  migrateSessionsMock,
  createWindowMock,
  registerIpcMock,
  sweepOrphansMock,
  logErrorMock
} = vi.hoisted(() => ({
  whenReadyMock: vi.fn<() => Promise<void>>(),
  appOnMock: vi.fn(),
  appQuitMock: vi.fn(),
  showErrorBoxMock: vi.fn(),
  registerSchemesMock: vi.fn(),
  protocolHandleMock: vi.fn(),
  initStoreMock: vi.fn(),
  initSessionStoreMock: vi.fn(),
  migrateSessionsMock: vi.fn(),
  createWindowMock: vi.fn(),
  registerIpcMock: vi.fn(),
  sweepOrphansMock: vi.fn(),
  logErrorMock: vi.fn()
}));

vi.mock("electron", () => ({
  app: {
    whenReady: whenReadyMock,
    on: appOnMock,
    quit: appQuitMock
  },
  BrowserWindow: {
    getAllWindows: vi.fn(() => [])
  },
  dialog: {
    showErrorBox: showErrorBoxMock
  },
  protocol: {
    registerSchemesAsPrivileged: registerSchemesMock,
    handle: protocolHandleMock
  }
}));

vi.mock("./window/createWindow.js", () => ({
  createWindow: createWindowMock
}));

vi.mock("./services/protocol.js", () => ({
  handleBookProtocol: vi.fn()
}));

vi.mock("./services/library.js", () => ({
  flushProgressUpdates: vi.fn()
}));

vi.mock("./services/store.js", () => ({
  initStore: initStoreMock,
  migrateSessionsOutOfBooks: migrateSessionsMock
}));

vi.mock("./services/sessions.js", () => ({
  initSessionStore: initSessionStoreMock
}));

vi.mock("./ipc/register.js", () => ({
  registerIpc: registerIpcMock
}));

vi.mock("./services/orphans.js", () => ({
  sweepOrphans: sweepOrphansMock
}));

vi.mock("./services/logger.js", () => ({
  log: {
    info: vi.fn(),
    warn: vi.fn(),
    error: logErrorMock
  }
}));

describe("main startup error guard", () => {
  beforeEach(() => {
    vi.resetModules();
    vi.clearAllMocks();
    whenReadyMock.mockResolvedValue(undefined);
    createWindowMock.mockResolvedValue(undefined);
    sweepOrphansMock.mockResolvedValue(undefined);
  });

  afterEach(() => {
    process.removeAllListeners("uncaughtException");
    process.removeAllListeners("unhandledRejection");
  });

  it("logs, shows an error dialog, and quits when startup fails with an unrecoverable error", async () => {
    const fatalError = new Error("EACCES: permission denied");
    initStoreMock.mockImplementation(() => {
      throw fatalError;
    });

    await import("./main.js");
    // Flush microtasks for app.whenReady().then(...).catch(...)
    await new Promise((resolve) => setImmediate(resolve));

    expect(logErrorMock).toHaveBeenCalledWith("Fatal error during startup:", fatalError);
    expect(showErrorBoxMock).toHaveBeenCalledTimes(1);
    expect(showErrorBoxMock.mock.calls[0][1]).toContain("EACCES: permission denied");
    expect(appQuitMock).toHaveBeenCalledTimes(1);
    expect(createWindowMock).not.toHaveBeenCalled();
  });

  it("still calls app.quit() even if dialog.showErrorBox throws", async () => {
    const fatalError = new Error("ENOSPC: disk full");
    const dialogError = new Error("dialog unavailable");
    initStoreMock.mockImplementation(() => {
      throw fatalError;
    });
    showErrorBoxMock.mockImplementation(() => {
      throw dialogError;
    });

    await import("./main.js");
    await new Promise((resolve) => setImmediate(resolve));

    expect(logErrorMock).toHaveBeenCalledWith("Fatal error during startup:", fatalError);
    expect(logErrorMock).toHaveBeenCalledWith("Failed to show startup error dialog:", dialogError);
    expect(appQuitMock).toHaveBeenCalledTimes(1);
  });
});
