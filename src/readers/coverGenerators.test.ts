import { afterEach, describe, expect, it, vi } from "vitest";
import { coverEligibleFormat, coverUrl, generateCover } from "./coverGenerators";

const extractEpubCoverMock = vi.fn();
vi.mock("./epub", () => ({
  extractEpubCover: (...args: unknown[]) => extractEpubCoverMock(...args)
}));

describe("coverEligibleFormat", () => {
  it("maps epub to the epub path", () => { expect(coverEligibleFormat("epub")).toBe("epub"); });
  it("maps pdf to the pdf path", () => { expect(coverEligibleFormat("pdf")).toBe("pdf"); });
  it("maps every comic archive extension to the comic path", () => {
    expect(coverEligibleFormat("cbz")).toBe("comic");
    expect(coverEligibleFormat("zip")).toBe("comic");
    expect(coverEligibleFormat("cbr")).toBe("comic");
    expect(coverEligibleFormat("rar")).toBe("comic");
  });
  it("returns null for formats without a first-page cover", () => {
    expect(coverEligibleFormat("txt")).toBeNull();
    expect(coverEligibleFormat("mobi")).toBeNull();
    expect(coverEligibleFormat("azw3")).toBeNull();
  });
});

describe("coverUrl", () => {
  it("builds the protocol url with an encoded id and version", () => {
    expect(coverUrl("abc 1", "h7")).toBe("manga-reader://cover/abc%201?v=h7");
  });
  it("falls back to the id as the version when none is given", () => {
    expect(coverUrl("abc", "")).toBe("manga-reader://cover/abc?v=abc");
    expect(coverUrl("abc")).toBe("manga-reader://cover/abc?v=abc");
  });
});

describe("generateCover", () => {
  afterEach(() => {
    extractEpubCoverMock.mockReset();
    vi.restoreAllMocks();
  });

  it("returns undefined for ineligible formats without loading parsers", async () => {
    const result = await generateCover("txt", new Blob(["hello"]));
    expect(result).toBeUndefined();
    expect(extractEpubCoverMock).not.toHaveBeenCalled();
  });

  it("dynamically loads epub cover extraction, returns the cover blob, and revokes the temporary url", async () => {
    const coverBlob = new Blob(["fake-image"], { type: "image/jpeg" });
    extractEpubCoverMock.mockResolvedValueOnce("blob:cover-1");
    const fetchSpy = vi.spyOn(globalThis, "fetch").mockResolvedValueOnce({
      blob: async () => coverBlob
    } as Response);
    const revokeSpy = vi.spyOn(URL, "revokeObjectURL").mockImplementation(() => {});

    const epubFile = new Blob(["fake-epub"]);
    const result = await generateCover("epub", epubFile);

    expect(extractEpubCoverMock).toHaveBeenCalledWith(epubFile);
    expect(fetchSpy).toHaveBeenCalledWith("blob:cover-1");
    expect(result).toBe(coverBlob);
    expect(revokeSpy).toHaveBeenCalledWith("blob:cover-1");
  });

  it("returns undefined when epub cover extraction finds no cover", async () => {
    extractEpubCoverMock.mockResolvedValueOnce(undefined);
    const result = await generateCover("epub", new Blob(["no-cover"]));
    expect(result).toBeUndefined();
  });
});
