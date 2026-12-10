import { beforeEach, describe, expect, it, vi } from "vitest";
import type { HtmlSourceConfig } from "../../ipc/types.js";

interface MockBrowserWindowInstance {
  id: number;
  destroyed: boolean;
  currentUrl: string;
  loadedUrls: string[];
  loadURL: ReturnType<typeof vi.fn>;
  destroy: ReturnType<typeof vi.fn>;
  isDestroyed: ReturnType<typeof vi.fn>;
  webContents: {
    getURL: ReturnType<typeof vi.fn>;
    executeJavaScript: ReturnType<typeof vi.fn>;
  };
}

const {
  createdWindows,
  windowBehavior,
  netFetchMock,
  loadHtmlOverride
} = vi.hoisted(() => {
  const windows: MockBrowserWindowInstance[] = [];
  const behavior: {
    htmlByUrl: Map<string, string>;
    delayMs: number;
    crashOnUrl: Set<string>;
    failLoadOnUrl: Set<string>;
  } = {
    htmlByUrl: new Map(),
    delayMs: 0,
    crashOnUrl: new Set(),
    failLoadOnUrl: new Set()
  };

  return {
    createdWindows: windows,
    windowBehavior: behavior,
    netFetchMock: vi.fn(),
    loadHtmlOverride: {
      fn: null as null | ((...args: unknown[]) => Promise<string>)
    }
  };
});

vi.mock("electron", () => {
  class MockBrowserWindow {
    id: number;
    destroyed = false;
    currentUrl = "";
    loadedUrls: string[] = [];
    loadURL: ReturnType<typeof vi.fn>;
    destroy: ReturnType<typeof vi.fn>;
    isDestroyed: ReturnType<typeof vi.fn>;
    webContents: {
      getURL: ReturnType<typeof vi.fn>;
      executeJavaScript: ReturnType<typeof vi.fn>;
    };

    constructor() {
      this.id = createdWindows.length + 1;

      this.loadURL = vi.fn(async (url: string) => {
        this.loadedUrls.push(url);
        if (windowBehavior.delayMs > 0) {
          await new Promise((resolve) => setTimeout(resolve, windowBehavior.delayMs));
        }
        if (windowBehavior.crashOnUrl.has(url)) {
          this.destroyed = true;
          throw new Error("renderer crashed");
        }
        if (windowBehavior.failLoadOnUrl.has(url)) {
          throw new Error("navigation failed");
        }
        this.currentUrl = url;
      });

      this.destroy = vi.fn(() => {
        this.destroyed = true;
      });

      this.isDestroyed = vi.fn(() => this.destroyed);

      this.webContents = {
        getURL: vi.fn(() => this.currentUrl),
        executeJavaScript: vi.fn(async (code: string) => {
          if (this.destroyed) {
            throw new Error("window destroyed");
          }
          if (code === "document.documentElement.outerHTML") {
            return windowBehavior.htmlByUrl.get(this.currentUrl) ?? "";
          }
          return true;
        })
      };

      createdWindows.push(this as unknown as MockBrowserWindowInstance);
    }
  }

  return {
    BrowserWindow: MockBrowserWindow,
    net: {
      fetch: (...args: unknown[]) => netFetchMock(...args)
    },
    app: {
      getPath: () => "/tmp"
    }
  };
});

vi.mock("../zlib/session.js", () => ({
  isZlibUrl: () => false,
  zlibSession: () => undefined
}));

vi.mock("./fetch.js", async (importOriginal) => {
  const actual = await importOriginal<typeof import("./fetch.js")>();
  return {
    ...actual,
    loadHtml: vi.fn((...args: Parameters<typeof actual.loadHtml>) => {
      if (loadHtmlOverride.fn) {
        return loadHtmlOverride.fn(...args);
      }
      return actual.loadHtml(...args);
    })
  };
});

import { withRenderedHtmlPool } from "./fetch.js";
import { searchHtmlAdapterBooks, testHtmlAdapterBooks } from "./html.js";

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function makeSearchHtml(count: number): string {
  return Array.from(
    { length: count },
    (_, i) =>
      `<div class="item">` +
      `<span class="title">Book ${i}</span> ` +
      `<span class="author">Author ${i}</span> ` +
      `<img class="cover" src="/covers/${i}.jpg" /> ` +
      `<a class="detail" href="/detail/${i}">Detail ${i}</a> ` +
      `<span>${i + 1}.5 MB</span>` +
      `</div>`
  ).join("");
}

describe("searchHtmlAdapterBooks", () => {
  beforeEach(() => {
    createdWindows.length = 0;
    windowBehavior.htmlByUrl.clear();
    windowBehavior.delayMs = 0;
    windowBehavior.crashOnUrl.clear();
    windowBehavior.failLoadOnUrl.clear();
    netFetchMock.mockReset();
    netFetchMock.mockResolvedValue({ ok: false, text: async () => "" });
    loadHtmlOverride.fn = null;
  });

  it("fetches 8 plain-HTTP detail pages concurrently (C = 4) well under the 800 ms sequential baseline", async () => {
    const searchHtml = makeSearchHtml(8);
    let active = 0;
    let peakActive = 0;

    loadHtmlOverride.fn = async (url: unknown) => {
      const target = String(url);
      if (target.includes("/search")) {
        return searchHtml;
      }
      active += 1;
      peakActive = Math.max(peakActive, active);
      await sleep(100);
      active -= 1;
      const id = target.split("/").pop();
      return `<a class="dl" href="/files/book-${id}.epub">Download</a>`;
    };

    const config: HtmlSourceConfig = {
      adapter: "html",
      sourceName: "Mock HTML",
      searchUrl: "https://books.test/search?q={query}",
      itemSelector: ".item",
      titleSelector: ".title",
      authorSelector: ".author",
      coverSelector: ".cover",
      detailLinkSelector: ".detail",
      downloadSelector: ".dl",
      maxDetailPages: 8
    };

    const start = Date.now();
    const results = await searchHtmlAdapterBooks("novel", config);
    const elapsed = Date.now() - start;

    expect(results).toHaveLength(8);
    expect(peakActive).toBe(4);
    expect(elapsed).toBeLessThan(500);
    expect(results.map((r) => r.title)).toEqual(Array.from({ length: 8 }, (_, i) => `Book ${i}`));
    expect(results[0]).toEqual({
      id: "html-detail-0-https://books.test/files/book-0.epub",
      source: "Mock HTML",
      title: "Book 0",
      author: "Author 0",
      subjects: [],
      coverUrl: "https://books.test/covers/0.jpg",
      downloadUrl: "https://books.test/files/book-0.epub",
      format: "epub",
      sizeLabel: "1.5 MB",
      requestHeaders: { Referer: "https://books.test/detail/0" }
    });
  });

  it("caps concurrency at C = 2 when renderJs is enabled and completes well under 800 ms", async () => {
    const searchHtml = makeSearchHtml(8);
    let active = 0;
    let peakActive = 0;

    loadHtmlOverride.fn = async (url: unknown) => {
      const target = String(url);
      if (target.includes("/search")) {
        return searchHtml;
      }
      active += 1;
      peakActive = Math.max(peakActive, active);
      await sleep(100);
      active -= 1;
      const id = target.split("/").pop();
      return `<a class="dl" href="/files/book-${id}.epub">Download</a>`;
    };

    const start = Date.now();
    const results = await searchHtmlAdapterBooks("novel", {
      adapter: "html",
      sourceName: "JS Source",
      searchUrl: "https://books.test/search?q={query}",
      itemSelector: ".item",
      titleSelector: ".title",
      detailLinkSelector: ".detail",
      downloadSelector: ".dl",
      renderJs: true,
      maxDetailPages: 8
    });
    const elapsed = Date.now() - start;

    expect(results).toHaveLength(8);
    expect(peakActive).toBe(2);
    expect(elapsed).toBeLessThan(650);
  });

  it("preserves exact DOM order across mixed direct and out-of-order detail results", async () => {
    const searchHtml = [
      `<div class="item"><span class="title">Direct 0</span><a class="dl" href="/direct/0.epub">DL</a></div>`,
      `<div class="item"><span class="title">Detail 1</span><a class="detail" href="/detail/1">D1</a></div>`,
      `<div class="item"><span class="title">Detail 2</span><a class="detail" href="/detail/2">D2</a></div>`,
      `<div class="item"><span class="title">Direct 3</span><a class="dl" href="/direct/3.pdf">DL</a></div>`,
      `<div class="item"><span class="title">Detail 4</span><a class="detail" href="/detail/4">D4</a></div>`
    ].join("");

    const delays: Record<string, number> = {
      "https://books.test/detail/1": 90,
      "https://books.test/detail/2": 10,
      "https://books.test/detail/4": 40
    };

    loadHtmlOverride.fn = async (url: unknown) => {
      const target = String(url);
      if (target.includes("/search")) {
        return searchHtml;
      }
      await sleep(delays[target] ?? 0);
      const id = target.split("/").pop();
      return `<a class="dl" href="/files/detail-${id}.epub">DL</a>`;
    };

    const results = await searchHtmlAdapterBooks("order", {
      adapter: "html",
      searchUrl: "https://books.test/search?q={query}",
      itemSelector: ".item",
      titleSelector: ".title",
      detailLinkSelector: ".detail",
      downloadSelector: ".dl"
    });

    expect(results.map((r) => r.id)).toEqual([
      "html-0-https://books.test/direct/0.epub",
      "html-detail-1-https://books.test/files/detail-1.epub",
      "html-detail-2-https://books.test/files/detail-2.epub",
      "html-3-https://books.test/direct/3.pdf",
      "html-detail-4-https://books.test/files/detail-4.epub"
    ]);
  });

  it("enforces default maxDetailPages (8) and upper clamp (20)", async () => {
    const fetchedDetails: string[] = [];
    loadHtmlOverride.fn = async (url: unknown) => {
      const target = String(url);
      if (target.includes("/search")) {
        return makeSearchHtml(25);
      }
      fetchedDetails.push(target);
      const id = target.split("/").pop();
      return `<a class="dl" href="/files/book-${id}.epub">DL</a>`;
    };

    const defaultResults = await searchHtmlAdapterBooks("cap", {
      adapter: "html",
      searchUrl: "https://books.test/search?q={query}",
      itemSelector: ".item",
      detailLinkSelector: ".detail",
      downloadSelector: ".dl"
    });
    expect(defaultResults).toHaveLength(8);
    expect(fetchedDetails).toHaveLength(8);

    fetchedDetails.length = 0;
    const clampedResults = await searchHtmlAdapterBooks("cap", {
      adapter: "html",
      searchUrl: "https://books.test/search?q={query}",
      itemSelector: ".item",
      detailLinkSelector: ".detail",
      downloadSelector: ".dl",
      maxDetailPages: 50
    });
    expect(clampedResults).toHaveLength(20);
    expect(fetchedDetails).toHaveLength(20);
  });

  it("isolates per-page detail fetch errors and empty HTML without aborting the batch", async () => {
    loadHtmlOverride.fn = async (url: unknown) => {
      const target = String(url);
      if (target.includes("/search")) {
        return makeSearchHtml(5);
      }
      if (target.endsWith("/detail/1")) {
        throw new Error("network reset");
      }
      if (target.endsWith("/detail/3")) {
        return "";
      }
      const id = target.split("/").pop();
      return `<a class="dl" href="/files/book-${id}.epub">DL</a>`;
    };

    const results = await searchHtmlAdapterBooks("err", {
      adapter: "html",
      searchUrl: "https://books.test/search?q={query}",
      itemSelector: ".item",
      titleSelector: ".title",
      detailLinkSelector: ".detail",
      downloadSelector: ".dl"
    });

    expect(results.map((r) => r.title)).toEqual(["Book 0", "Book 2", "Book 4"]);
    expect(results.map((r) => r.id)).toEqual([
      "html-detail-0-https://books.test/files/book-0.epub",
      "html-detail-2-https://books.test/files/book-2.epub",
      "html-detail-4-https://books.test/files/book-4.epub"
    ]);
  });
});

describe("testHtmlAdapterBooks", () => {
  beforeEach(() => {
    createdWindows.length = 0;
    windowBehavior.htmlByUrl.clear();
    windowBehavior.delayMs = 0;
    windowBehavior.crashOnUrl.clear();
    windowBehavior.failLoadOnUrl.clear();
    netFetchMock.mockReset();
    netFetchMock.mockResolvedValue({ ok: false, text: async () => "" });
    loadHtmlOverride.fn = null;
  });

  it("populates OnlineSourceTestReport in index order with bounded concurrency and per-page error isolation", async () => {
    const searchHtml = [
      `<div class="item"><span class="title">Direct 0</span><a class="dl" href="/files/0.epub">DL</a></div>`,
      `<div class="item"><span class="title">Detail 1</span><a class="detail" href="/detail/1">D1</a></div>`,
      `<div class="item"><span class="title">Detail 2</span><a class="detail" href="/detail/2">D2</a></div>`,
      `<div class="item"><span class="title">Detail 3</span><a class="detail" href="/detail/3">D3</a></div>`,
      `<div class="item"><span class="title">Detail 4</span><a class="detail" href="/detail/4">D4</a></div>`,
      `<div class="item"><span class="title">Detail 5</span><a class="detail" href="/detail/5">D5</a></div>`
    ].join("");

    let active = 0;
    let peakActive = 0;

    loadHtmlOverride.fn = async (url: unknown) => {
      const target = String(url);
      if (target.includes("/search")) {
        return searchHtml;
      }
      active += 1;
      peakActive = Math.max(peakActive, active);
      const id = Number(target.split("/").pop());
      await sleep((6 - id) * 15);
      active -= 1;
      if (id === 2) {
        throw new Error("timeout");
      }
      return `<a class="dl" href="/files/detail-${id}.epub">DL</a>`;
    };

    const report = await testHtmlAdapterBooks("sample", {
      adapter: "html",
      sourceName: "Test Source",
      searchUrl: "https://books.test/search?q={query}",
      itemSelector: ".item",
      titleSelector: ".title",
      detailLinkSelector: ".detail",
      downloadSelector: ".dl",
      maxDetailPages: 4
    });

    expect(peakActive).toBeLessThanOrEqual(4);
    expect(peakActive).toBeGreaterThan(1);
    expect(report.ok).toBe(true);
    expect(report.sourceName).toBe("Test Source");
    expect(report.kind).toBe("html");
    expect(report.fetched).toBe(true);
    expect(report.renderedJs).toBe(false);
    expect(report.itemCount).toBe(6);
    expect(report.items.map((item) => item.index)).toEqual([0, 1, 2, 3, 4, 5]);
    expect(report.items[0].ok).toBe(true);
    expect(report.items[0].downloadUrl).toBe("https://books.test/files/0.epub");
    expect(report.items[1].ok).toBe(true);
    expect(report.items[1].downloadUrl).toBe("https://books.test/files/detail-1.epub");
    expect(report.items[2].ok).toBe(false);
    expect(report.items[2].reason).toBeDefined();
    expect(report.items[3].ok).toBe(true);
    expect(report.items[4].ok).toBe(true);
    // Item 5 exceeds maxDetailPages: 4 (items 1..4 consumed the 4 detail slots)
    expect(report.items[5].ok).toBe(false);
    expect(report.items[5].downloadUrl).toBeUndefined();
  });
});

describe("BrowserWindow pool reuse (renderJs)", () => {
  beforeEach(() => {
    createdWindows.length = 0;
    windowBehavior.htmlByUrl.clear();
    windowBehavior.delayMs = 0;
    windowBehavior.crashOnUrl.clear();
    windowBehavior.failLoadOnUrl.clear();
    netFetchMock.mockReset();
    netFetchMock.mockResolvedValue({ ok: false, text: async () => "" });
    loadHtmlOverride.fn = null;
  });

  it("reuses at most 2 BrowserWindow instances across search + 8 detail pages and destroys all in finally", async () => {
    windowBehavior.delayMs = 15;
    windowBehavior.htmlByUrl.set("https://js.test/search?q=manga", makeSearchHtml(8));
    for (let i = 0; i < 8; i += 1) {
      windowBehavior.htmlByUrl.set(
        `https://js.test/detail/${i}`,
        `<a class="dl" href="/files/book-${i}.epub">Download</a>`
      );
    }

    const results = await searchHtmlAdapterBooks("manga", {
      adapter: "html",
      sourceName: "JS Pool Source",
      searchUrl: "https://js.test/search?q={query}",
      itemSelector: ".item",
      titleSelector: ".title",
      detailLinkSelector: ".detail",
      downloadSelector: ".dl",
      renderJs: true,
      delay: 0,
      maxDetailPages: 8
    });

    expect(results).toHaveLength(8);
    expect(createdWindows.length).toBeLessThanOrEqual(2);
    expect(createdWindows.length).toBe(2);
    const totalLoads = createdWindows.reduce((sum, win) => sum + win.loadedUrls.length, 0);
    expect(totalLoads).toBe(9);
    for (const win of createdWindows) {
      expect(win.isDestroyed()).toBe(true);
      expect(win.destroy).toHaveBeenCalledTimes(1);
    }
  });

  it("discards crashed/destroyed windows, replaces them, avoids stale HTML, and cleans up on unexpected error", async () => {
    windowBehavior.htmlByUrl.set("https://js.test/a", "<html><body>Page A</body></html>");
    windowBehavior.htmlByUrl.set("https://js.test/b", "<html><body>Page B</body></html>");
    windowBehavior.crashOnUrl.add("https://js.test/crash");
    windowBehavior.failLoadOnUrl.add("https://js.test/fail");

    const config: HtmlSourceConfig = {
      adapter: "html",
      searchUrl: "https://js.test/search?q={query}",
      renderJs: true,
      delay: 0
    };

    const pages = await withRenderedHtmlPool(1, undefined, async (renderHtml) => {
      const first = await renderHtml("https://js.test/a", config);
      // Failed navigation on a reused window must not return Page A's HTML
      const failed = await renderHtml("https://js.test/fail", config);
      // Renderer crash destroys window; next call should replace it transparently
      const crashed = await renderHtml("https://js.test/crash", config);
      const recovered = await renderHtml("https://js.test/b", config);
      return { first, failed, crashed, recovered };
    });

    expect(pages.first).toBe("<html><body>Page A</body></html>");
    expect(pages.failed).toBe("");
    expect(pages.crashed).toBe("");
    expect(pages.recovered).toBe("<html><body>Page B</body></html>");
    expect(createdWindows).toHaveLength(2);
    expect(createdWindows[0].isDestroyed()).toBe(true);
    expect(createdWindows[1].isDestroyed()).toBe(true);

    // Unexpected error inside pool callback still destroys all windows in finally
    createdWindows.length = 0;
    await expect(
      withRenderedHtmlPool(2, undefined, async (renderHtml) => {
        await renderHtml("https://js.test/a", config);
        throw new Error("boom");
      })
    ).rejects.toThrow("boom");

    expect(createdWindows).toHaveLength(1);
    expect(createdWindows[0].isDestroyed()).toBe(true);
  });
});
