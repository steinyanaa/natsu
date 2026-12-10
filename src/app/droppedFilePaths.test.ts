import { describe, expect, it, vi } from "vitest";
import { extractDroppedFilePaths } from "./droppedFilePaths";

function createFile(name: string): File {
  return new File(["content"], name, { type: "application/epub+zip" });
}

describe("extractDroppedFilePaths", () => {
  it("resolves paths for Electron 41 File objects without a path property", () => {
    const bookA = createFile("a.epub");
    const bookB = createFile("b.cbz");
    expect("path" in bookA).toBe(false);

    const lookup = new Map<File, string>([
      [bookA, "/books/a.epub"],
      [bookB, "/books/b.cbz"]
    ]);
    const getPathForFile = vi.fn((file: File) => lookup.get(file) ?? "");

    expect(extractDroppedFilePaths([bookA, bookB], getPathForFile)).toEqual([
      "/books/a.epub",
      "/books/b.cbz"
    ]);
    expect(getPathForFile).toHaveBeenCalledTimes(2);
    expect(getPathForFile).toHaveBeenNthCalledWith(1, bookA);
    expect(getPathForFile).toHaveBeenNthCalledWith(2, bookB);
  });

  it("skips empty paths returned for synthetic or in-memory files", () => {
    const realFile = createFile("real.epub");
    const syntheticFile = createFile("memory.epub");

    const paths = extractDroppedFilePaths([syntheticFile, realFile], (file) =>
      file === realFile ? "/books/real.epub" : ""
    );

    expect(paths).toEqual(["/books/real.epub"]);
  });

  it("catches errors thrown by getPathForFile and continues with remaining files", () => {
    const brokenFile = createFile("broken.epub");
    const validFile = createFile("valid.pdf");

    const paths = extractDroppedFilePaths([brokenFile, validFile], (file) => {
      if (file === brokenFile) {
        throw new Error("Invalid File object");
      }
      return "/books/valid.pdf";
    });

    expect(paths).toEqual(["/books/valid.pdf"]);
  });

  it("deduplicates resolved paths while preserving order", () => {
    const first = createFile("first.epub");
    const duplicate = createFile("first-copy.epub");
    const second = createFile("second.epub");

    const paths = extractDroppedFilePaths([first, duplicate, second], (file) => {
      if (file === second) return "/books/second.epub";
      return "/books/first.epub";
    });

    expect(paths).toEqual(["/books/first.epub", "/books/second.epub"]);
  });
});
