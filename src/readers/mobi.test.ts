import { parse as parseHtml, type HTMLElement as ParsedHtmlElement, type Node as ParsedHtmlNode } from "node-html-parser";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { initKf8File, initMobiFile } from "@lingo-reader/mobi-parser";
import { parseMobiDocument } from "./mobi";

vi.mock("@lingo-reader/mobi-parser", () => ({
  initKf8File: vi.fn(),
  initMobiFile: vi.fn()
}));

const mockedInitKf8File = vi.mocked(initKf8File);
const mockedInitMobiFile = vi.mocked(initMobiFile);

interface StubElement {
  nodeType: number;
  tagName: string;
  readonly childNodes: StubNode[];
  readonly attributes: Array<{ name: string; value: string }>;
  readonly innerHTML: string;
  removeChild(child: StubNode): void;
  removeAttribute(name: string): void;
  _raw: ParsedHtmlNode;
}

type StubNode = StubElement | { nodeType: number; _raw: ParsedHtmlNode };

function wrapNode(node: ParsedHtmlNode): StubNode {
  if (node.nodeType !== 1) {
    return { nodeType: node.nodeType, _raw: node };
  }
  const el = node as ParsedHtmlElement;
  return {
    nodeType: 1,
    tagName: el.rawTagName.toUpperCase(),
    get childNodes() {
      return el.childNodes.map(wrapNode);
    },
    get attributes() {
      return Object.entries(el.attributes).map(([name, value]) => ({ name, value }));
    },
    get innerHTML() {
      return el.innerHTML;
    },
    removeChild(child: StubNode) {
      el.removeChild(child._raw);
    },
    removeAttribute(name: string) {
      el.removeAttribute(name);
    },
    _raw: el
  };
}

class StubDOMParser {
  parseFromString(html: string) {
    const root = parseHtml(`<body>${html}</body>`);
    const body = root.querySelector("body")!;
    return { body: wrapNode(body) };
  }
}

describe("parseMobiDocument", () => {
  let revokeSpy: ReturnType<typeof vi.spyOn>;

  beforeEach(() => {
    vi.clearAllMocks();
    vi.stubGlobal("DOMParser", StubDOMParser);
    vi.stubGlobal("Node", { ELEMENT_NODE: 1 });
    revokeSpy = vi.spyOn(URL, "revokeObjectURL").mockImplementation(() => {});
  });

  afterEach(() => {
    vi.unstubAllGlobals();
    revokeSpy.mockRestore();
  });

  it("hands off deduplicated KF8 image URLs in objectUrls, skips destroy, and revokes unused URLs", async () => {
    const destroy = vi.fn();
    mockedInitKf8File.mockResolvedValue({
      getMetadata: () => ({ title: "AZW3 Book", author: ["Author A"] }),
      getSpine: () => [{ id: "ch-1" }, { id: "ch-2" }],
      loadChapter: (id: string) => {
        if (id === "ch-1") {
          return {
            html: [
              `<p>Intro</p>`,
              `<img src="blob:https://natsu.test/img-1" data-unused="blob:https://natsu.test/attr-unused" />`,
              `<video src="blob:https://natsu.test/stripped-video"></video>`,
              `<video src="blob:https://natsu.test/shared-kept"></video>`
            ].join(""),
            css: [{ id: "css-1", href: "blob:https://natsu.test/style-1" }]
          };
        }
        return {
          html: [
            `<img src="blob:https://natsu.test/img-1" />`,
            `<img src="blob:https://natsu.test/shared-kept" />`
          ].join(""),
          css: [{ id: "css-1", href: "blob:https://natsu.test/style-1" }]
        };
      },
      getToc: () => [{ label: "Start", href: "ch-1" }],
      destroy
    } as never);

    const parsed = await parseMobiDocument(new ArrayBuffer(8), "Fallback");

    expect(destroy).not.toHaveBeenCalled();
    expect(parsed.title).toBe("AZW3 Book");
    expect(parsed.author).toBe("Author A");
    expect(parsed.objectUrls).toEqual([
      "blob:https://natsu.test/img-1",
      "blob:https://natsu.test/shared-kept"
    ]);
    expect(revokeSpy).toHaveBeenCalledTimes(3);
    expect(revokeSpy).toHaveBeenCalledWith("blob:https://natsu.test/attr-unused");
    expect(revokeSpy).toHaveBeenCalledWith("blob:https://natsu.test/stripped-video");
    expect(revokeSpy).toHaveBeenCalledWith("blob:https://natsu.test/style-1");
    expect(revokeSpy).not.toHaveBeenCalledWith("blob:https://natsu.test/img-1");
    expect(revokeSpy).not.toHaveBeenCalledWith("blob:https://natsu.test/shared-kept");
  });

  it("falls back to initMobiFile when initKf8File rejects and returns objectUrls without calling destroy", async () => {
    const destroy = vi.fn();
    mockedInitKf8File.mockRejectedValue(new Error("not a KF8 file"));
    mockedInitMobiFile.mockResolvedValue({
      getMetadata: () => ({ title: "Classic MOBI", author: ["Author B"] }),
      getSpine: () => [{ id: "0" }],
      loadChapter: () => ({
        html: `<p>Text</p><img src="blob:https://natsu.test/mobi-img" />`,
        css: []
      }),
      getToc: () => [],
      destroy
    } as never);

    const parsed = await parseMobiDocument(new ArrayBuffer(8), "Fallback");

    expect(mockedInitKf8File).toHaveBeenCalledTimes(1);
    expect(mockedInitMobiFile).toHaveBeenCalledTimes(1);
    expect(destroy).not.toHaveBeenCalled();
    expect(parsed.objectUrls).toEqual(["blob:https://natsu.test/mobi-img"]);
    expect(revokeSpy).not.toHaveBeenCalled();
  });

  it("returns empty objectUrls with no revocations when a book has no images", async () => {
    const destroy = vi.fn();
    mockedInitKf8File.mockResolvedValue({
      getMetadata: () => ({ title: "Text Only", author: [] }),
      getSpine: () => [{ id: "0" }],
      loadChapter: () => ({
        html: "<p>Just plain prose.</p>",
        css: []
      }),
      getToc: () => [],
      destroy
    } as never);

    const parsed = await parseMobiDocument(new ArrayBuffer(8), "Fallback");

    expect(destroy).not.toHaveBeenCalled();
    expect(parsed.objectUrls).toEqual([]);
    expect(revokeSpy).not.toHaveBeenCalled();
  });

  it("calls parser.destroy() and rethrows when parsing fails mid-parse", async () => {
    const destroy = vi.fn();
    mockedInitKf8File.mockResolvedValue({
      getMetadata: () => ({ title: "Broken Book", author: [] }),
      getSpine: () => [{ id: "ch-1" }, { id: "ch-2" }],
      loadChapter: (id: string) => {
        if (id === "ch-2") {
          throw new Error("corrupt chapter record");
        }
        return {
          html: `<img src="blob:https://natsu.test/ch1-img" />`,
          css: []
        };
      },
      getToc: () => [],
      destroy
    } as never);

    await expect(parseMobiDocument(new ArrayBuffer(8), "Fallback")).rejects.toThrow(
      "corrupt chapter record"
    );
    expect(destroy).toHaveBeenCalledTimes(1);
  });
});
