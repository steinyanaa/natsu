import Module, { createRequire } from "node:module";
import { afterEach, describe, expect, it, vi } from "vitest";

interface PreloadLibraryGroup {
  getPathForFile: (file: File) => string;
  importByPaths: (paths: string[]) => Promise<unknown>;
}

const require = createRequire(import.meta.url);
const libraryModulePath = require.resolve("./library.cjs");

type ModuleLoad = (
  request: string,
  parent: NodeJS.Module | null | undefined,
  isMain: boolean
) => unknown;

const nodeModule = Module as unknown as { _load: ModuleLoad };

function loadLibraryGroup(electronMock: {
  ipcRenderer: { invoke: ReturnType<typeof vi.fn> };
  webUtils: { getPathForFile: ReturnType<typeof vi.fn> };
}): PreloadLibraryGroup {
  delete require.cache[libraryModulePath];
  const originalLoad = nodeModule._load;
  nodeModule._load = function mockedLoad(request, parent, isMain) {
    if (request === "electron") {
      return electronMock;
    }
    return originalLoad.call(this, request, parent, isMain);
  };

  try {
    return require(libraryModulePath) as PreloadLibraryGroup;
  } finally {
    nodeModule._load = originalLoad;
  }
}

describe("preload library group", () => {
  afterEach(() => {
    delete require.cache[libraryModulePath];
  });

  it("delegates getPathForFile to webUtils.getPathForFile", () => {
    const file = new File(["book"], "sample.epub");
    const mockGetPathForFile = vi.fn().mockReturnValue("/library/sample.epub");
    const library = loadLibraryGroup({
      ipcRenderer: { invoke: vi.fn() },
      webUtils: { getPathForFile: mockGetPathForFile }
    });

    expect(library.getPathForFile(file)).toBe("/library/sample.epub");
    expect(mockGetPathForFile).toHaveBeenCalledTimes(1);
    expect(mockGetPathForFile).toHaveBeenCalledWith(file);
  });

  it("returns an empty string when webUtils.getPathForFile throws", () => {
    const invalidFile = {} as File;
    const mockGetPathForFile = vi.fn(() => {
      throw new TypeError("Failed to convert value to File");
    });
    const library = loadLibraryGroup({
      ipcRenderer: { invoke: vi.fn() },
      webUtils: { getPathForFile: mockGetPathForFile }
    });

    expect(library.getPathForFile(invalidFile)).toBe("");
    expect(mockGetPathForFile).toHaveBeenCalledTimes(1);
    expect(mockGetPathForFile).toHaveBeenCalledWith(invalidFile);
  });
});
