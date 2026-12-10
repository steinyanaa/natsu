import { BlobWriter, TextReader, Uint8ArrayReader, ZipReader, ZipWriter, type Entry } from "@zip.js/zip.js";
import { parse as parseHtml, type HTMLElement as ParsedHtmlElement } from "node-html-parser";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { getEpubDecompressionConcurrency, parseEpubDocument } from "./epub";
import { chapterDomId } from "./epubPaths";

/**
 * Minimal DOMParser shim backed by node-html-parser so parseEpubDocument
 * can be exercised end-to-end under Vitest's node environment.
 */
function wrapDomNode(node: ParsedHtmlElement): unknown {
  const existing = (node as unknown as { __domWrapper?: unknown }).__domWrapper;
  if (existing) {
    return existing;
  }

  const wrapper = {
    _node: node,
    get localName(): string {
      const raw = node.rawTagName || node.tagName || "";
      const colonIdx = raw.indexOf(":");
      return (colonIdx >= 0 ? raw.slice(colonIdx + 1) : raw).toLowerCase();
    },
    get tagName(): string {
      return (node.tagName || "").toUpperCase();
    },
    get textContent(): string {
      return node.textContent ?? "";
    },
    set textContent(value: string) {
      node.textContent = String(value ?? "");
    },
    get innerHTML(): string {
      return node.innerHTML ?? "";
    },
    set innerHTML(value: string) {
      node.innerHTML = String(value ?? "");
    },
    get outerHTML(): string {
      return node.outerHTML ?? "";
    },
    get attributes(): Array<{ name: string; value: string }> {
      return Object.entries(node.attributes ?? {}).map(([name, value]) => ({ name, value }));
    },
    get firstChild(): unknown {
      const first = node.childNodes?.[0];
      return first ? wrapDomNode(first as ParsedHtmlElement) : null;
    },
    getAttribute(name: string): string | null {
      const attrs = node.attributes ?? {};
      if (name in attrs) {
        return attrs[name];
      }
      const lower = name.toLowerCase();
      for (const key of Object.keys(attrs)) {
        if (key.toLowerCase() === lower) {
          return attrs[key];
        }
      }
      return null;
    },
    setAttribute(name: string, value: string): void {
      node.setAttribute(name, String(value));
    },
    removeAttribute(name: string): void {
      node.removeAttribute(name);
    },
    remove(): void {
      node.remove();
    },
    replaceWith(replacement: { _isFragment?: boolean; _children?: Array<{ _node: ParsedHtmlElement }>; _node?: ParsedHtmlElement } | string): void {
      if (typeof replacement === "string") {
        node.replaceWith(replacement);
      } else if (replacement._isFragment && replacement._children) {
        node.replaceWith(replacement._children.map((child) => child._node.toString()).join(""));
      } else if (replacement._node) {
        node.replaceWith(replacement._node);
      }
    },
    closest(selector: string): unknown {
      const found = node.closest(selector);
      return found ? wrapDomNode(found) : null;
    },
    querySelector(selector: string): unknown {
      const normalized = selector.replace(/\\:/g, ":").replace(/\s+i\]/g, "]");
      try {
        const found = node.querySelector(normalized);
        return found ? wrapDomNode(found) : null;
      } catch {
        return null;
      }
    },
    querySelectorAll(selector: string): unknown[] {
      const normalized = selector.replace(/\\:/g, ":").replace(/\s+i\]/g, "]");
      try {
        return node.querySelectorAll(normalized).map((el) => wrapDomNode(el));
      } catch {
        return [];
      }
    },
    getElementsByTagName(tag: string): unknown[] {
      const results: unknown[] = [];
      const walk = (current: ParsedHtmlElement) => {
        for (const child of current.childNodes ?? []) {
          if (child.nodeType === 1) {
            const el = child as ParsedHtmlElement;
            if (tag === "*" || (el.rawTagName || "").toLowerCase() === tag.toLowerCase()) {
              results.push(wrapDomNode(el));
            }
            walk(el);
          }
        }
      };
      walk(node);
      return results;
    }
  };

  (node as unknown as { __domWrapper?: unknown }).__domWrapper = wrapper;
  return wrapper;
}

class TestDOMParser {
  parseFromString(markup: string): unknown {
    const root = parseHtml(markup, { lowerCaseTagName: false, comment: false });
    const wrappedRoot = wrapDomNode(root) as {
      getElementsByTagName: (tag: string) => unknown[];
      querySelector: (selector: string) => unknown;
      querySelectorAll: (selector: string) => unknown[];
    };

    return {
      get documentElement() {
        const htmlEl = root.querySelector("html") ?? (root.firstChild as ParsedHtmlElement | null) ?? root;
        return wrapDomNode(htmlEl);
      },
      get head() {
        const headEl = root.querySelector("head");
        return headEl ? wrapDomNode(headEl) : null;
      },
      get body() {
        const bodyEl = root.querySelector("body") ?? root;
        return wrapDomNode(bodyEl);
      },
      getElementsByTagName(tag: string) {
        return wrappedRoot.getElementsByTagName(tag);
      },
      querySelector(selector: string) {
        return wrappedRoot.querySelector(selector);
      },
      querySelectorAll(selector: string) {
        return wrappedRoot.querySelectorAll(selector);
      },
      getElementById(id: string) {
        const match = root.querySelectorAll("[id]").find((el) => el.getAttribute("id") === id);
        return match ? wrapDomNode(match) : null;
      },
      createElement(tagName: string) {
        return wrapDomNode(parseHtml(`<${tagName}></${tagName}>`).firstChild as ParsedHtmlElement);
      },
      createDocumentFragment() {
        const fragment = {
          _isFragment: true,
          _children: [] as Array<{ _node: ParsedHtmlElement }>,
          appendChild(child: { _node?: ParsedHtmlElement }) {
            if (child._node) {
              child._node.remove();
              fragment._children.push({ _node: child._node });
            }
            return child;
          }
        };
        return fragment;
      }
    };
  }
}

interface SyntheticEpubSpec {
  title?: string;
  author?: string;
  manifest: Array<{ id: string; href: string; mediaType: string; properties?: string }>;
  spine: Array<{ idref: string; linear?: boolean; properties?: string }>;
  files: Record<string, string | Uint8Array>;
  coverMetaId?: string;
}

async function createSyntheticEpubBlob(spec: SyntheticEpubSpec): Promise<Blob> {
  const writer = new ZipWriter(new BlobWriter("application/epub+zip"));

  await writer.add(
    "META-INF/container.xml",
    new TextReader(`<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>`)
  );

  const manifestXml = spec.manifest
    .map((item) => {
      const props = item.properties ? ` properties="${item.properties}"` : "";
      return `<item id="${item.id}" href="${item.href}" media-type="${item.mediaType}"${props}/>`;
    })
    .join("\n");

  const spineXml = spec.spine
    .map((item) => {
      const linear = item.linear === false ? ` linear="no"` : "";
      const props = item.properties ? ` properties="${item.properties}"` : "";
      return `<itemref idref="${item.idref}"${linear}${props}/>`;
    })
    .join("\n");

  const coverMeta = spec.coverMetaId ? `<meta name="cover" content="${spec.coverMetaId}"/>` : "";
  const opf = `<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    ${spec.title ? `<dc:title>${spec.title}</dc:title>` : ""}
    ${spec.author ? `<dc:creator>${spec.author}</dc:creator>` : ""}
    ${coverMeta}
  </metadata>
  <manifest>${manifestXml}</manifest>
  <spine>${spineXml}</spine>
</package>`;

  await writer.add("OEBPS/content.opf", new TextReader(opf));

  for (const [path, content] of Object.entries(spec.files)) {
    if (typeof content === "string") {
      await writer.add(path, new TextReader(content));
    } else {
      await writer.add(path, new Uint8ArrayReader(content));
    }
  }

  return writer.close();
}

describe("getEpubDecompressionConcurrency", () => {
  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it("clamps navigator.hardwareConcurrency between 4 and 8", () => {
    vi.stubGlobal("navigator", { hardwareConcurrency: 2 });
    expect(getEpubDecompressionConcurrency()).toBe(4);

    vi.stubGlobal("navigator", { hardwareConcurrency: 6 });
    expect(getEpubDecompressionConcurrency()).toBe(6);

    vi.stubGlobal("navigator", { hardwareConcurrency: 32 });
    expect(getEpubDecompressionConcurrency()).toBe(8);

    vi.stubGlobal("navigator", { hardwareConcurrency: Number.NaN });
    expect(getEpubDecompressionConcurrency()).toBe(4);
  });
});

describe("parseEpubDocument", () => {
  let createdUrls: string[];
  let revokedUrls: string[];
  let originalCreateObjectURL: typeof URL.createObjectURL;
  let originalRevokeObjectURL: typeof URL.revokeObjectURL;

  beforeEach(() => {
    createdUrls = [];
    revokedUrls = [];
    vi.stubGlobal("DOMParser", TestDOMParser);

    originalCreateObjectURL = URL.createObjectURL;
    originalRevokeObjectURL = URL.revokeObjectURL;

    URL.createObjectURL = vi.fn(() => {
      const url = `blob:test-epub-${createdUrls.length + 1}`;
      createdUrls.push(url);
      return url;
    });
    URL.revokeObjectURL = vi.fn((url: string) => {
      revokedUrls.push(url);
    });
  });

  afterEach(() => {
    URL.createObjectURL = originalCreateObjectURL;
    URL.revokeObjectURL = originalRevokeObjectURL;
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
  });

  it("preserves multi-chapter spine order and fallback chapter titles even when decompression finishes out of order", async () => {
    const epubBlob = await createSyntheticEpubBlob({
      title: "Ordered Novel",
      author: "Test Author",
      manifest: [
        { id: "nav", href: "nav.xhtml", mediaType: "application/xhtml+xml", properties: "nav" },
        { id: "ch1", href: "text/ch1.xhtml", mediaType: "application/xhtml+xml" },
        { id: "ch2", href: "text/ch2.xhtml", mediaType: "application/xhtml+xml" },
        { id: "ch3", href: "text/ch3.xhtml", mediaType: "application/xhtml+xml" },
        { id: "ch4", href: "text/ch4.xhtml", mediaType: "application/xhtml+xml" }
      ],
      spine: [
        { idref: "ch1" },
        { idref: "ch2" },
        { idref: "ch3" },
        { idref: "ch4" }
      ],
      files: {
        "OEBPS/nav.xhtml": `<html><body><nav epub:type="toc"><ol><li><a href="text/ch1.xhtml">Prologue</a></li></ol></nav></body></html>`,
        "OEBPS/text/ch1.xhtml": `<html><body><p>First chapter text</p></body></html>`,
        "OEBPS/text/ch2.xhtml": `<html><body><h1>Heading Title Two</h1><p>Second chapter text</p></body></html>`,
        "OEBPS/text/ch3.xhtml": `<html><body><p>Third chapter with no heading</p></body></html>`,
        "OEBPS/text/ch4.xhtml": `<html><body><p>Fourth chapter with no heading</p></body></html>`
      }
    });

    const delays: Record<string, number> = {
      "OEBPS/text/ch1.xhtml": 35,
      "OEBPS/text/ch2.xhtml": 20,
      "OEBPS/text/ch3.xhtml": 10,
      "OEBPS/text/ch4.xhtml": 0
    };

    const originalGetEntries = ZipReader.prototype.getEntries;
    vi.spyOn(ZipReader.prototype, "getEntries").mockImplementation(async function (this: ZipReader<unknown>, ...args) {
      const entries = await originalGetEntries.apply(this, args);
      return entries.map((entry: Entry) => {
        const delay = delays[entry.filename];
        if (delay === undefined || entry.directory || !("getData" in entry) || typeof entry.getData !== "function") {
          return entry;
        }
        const originalGetData = entry.getData.bind(entry);
        return Object.assign(Object.create(Object.getPrototypeOf(entry)), entry, {
          getData: async (...getDataArgs: Parameters<typeof originalGetData>) => {
            await new Promise((resolve) => setTimeout(resolve, delay));
            return originalGetData(...getDataArgs);
          }
        });
      });
    });

    const doc = await parseEpubDocument(epubBlob, "Fallback Title");

    expect(doc.title).toBe("Ordered Novel");
    expect(doc.author).toBe("Test Author");
    expect(doc.chapters.map((c) => c.id)).toEqual([
      chapterDomId("OEBPS/text/ch1.xhtml"),
      chapterDomId("OEBPS/text/ch2.xhtml"),
      chapterDomId("OEBPS/text/ch3.xhtml"),
      chapterDomId("OEBPS/text/ch4.xhtml")
    ]);
    expect(doc.chapters.map((c) => c.title)).toEqual([
      "Prologue",
      "Heading Title Two",
      "Chapter 3",
      "Chapter 4"
    ]);
    expect(doc.chapters.map((c) => c.plainText.trim())).toEqual([
      "First chapter text",
      "Heading Title TwoSecond chapter text",
      "Third chapter with no heading",
      "Fourth chapter with no heading"
    ]);
  });

  it("keeps resource URLs, CSS scoping, and findCoverUrl fallback deterministic", async () => {
    const epubBlob = await createSyntheticEpubBlob({
      title: "Illustrated Book",
      manifest: [
        { id: "img-first", href: "images/first.png", mediaType: "image/png" },
        { id: "img-second", href: "images/second.png", mediaType: "image/png" },
        { id: "img-third", href: "images/third.png", mediaType: "image/png" },
        { id: "css-main", href: "styles/main.css", mediaType: "text/css" },
        { id: "ch1", href: "text/ch1.xhtml", mediaType: "application/xhtml+xml" }
      ],
      spine: [{ idref: "ch1" }],
      files: {
        "OEBPS/images/first.png": new Uint8Array([1, 2, 3, 4]),
        "OEBPS/images/second.png": new Uint8Array([5, 6, 7, 8]),
        "OEBPS/images/third.png": new Uint8Array([9, 10, 11, 12]),
        "OEBPS/styles/main.css": `p { color: navy; background: url("../images/second.png"); }`,
        "OEBPS/text/ch1.xhtml": `<html>
          <head><link rel="stylesheet" href="../styles/main.css"/></head>
          <body><h1>Scene</h1><img src="../images/third.png"/><p>Hello</p></body>
        </html>`
      }
    });

    // Reverse resolution delays so third.png finishes before first.png
    const delays: Record<string, number> = {
      "OEBPS/images/first.png": 35,
      "OEBPS/images/second.png": 15,
      "OEBPS/images/third.png": 0
    };

    const originalGetEntries = ZipReader.prototype.getEntries;
    vi.spyOn(ZipReader.prototype, "getEntries").mockImplementation(async function (this: ZipReader<unknown>, ...args) {
      const entries = await originalGetEntries.apply(this, args);
      return entries.map((entry: Entry) => {
        const delay = delays[entry.filename];
        if (delay === undefined || entry.directory || !("getData" in entry) || typeof entry.getData !== "function") {
          return entry;
        }
        const originalGetData = entry.getData.bind(entry);
        return Object.assign(Object.create(Object.getPrototypeOf(entry)), entry, {
          getData: async (...getDataArgs: Parameters<typeof originalGetData>) => {
            await new Promise((resolve) => setTimeout(resolve, delay));
            return originalGetData(...getDataArgs);
          }
        });
      });
    });

    const doc = await parseEpubDocument(epubBlob, "Fallback");
    const chapterId = chapterDomId("OEBPS/text/ch1.xhtml");

    // Deterministic candidate order: first.png -> blob #1, second.png -> blob #2, third.png -> blob #3
    expect(doc.objectUrls).toEqual([
      "blob:test-epub-1",
      "blob:test-epub-2",
      "blob:test-epub-3"
    ]);
    // No explicit cover metadata => findCoverUrl falls back to first resource in candidate order
    expect(doc.coverUrl).toBe("blob:test-epub-1");
    // CSS is scoped to the chapter and internal url() rewritten to second.png's blob URL
    expect(doc.chapters[0].html).toContain(`#${chapterId} .epub-chapter-body p {`);
    expect(doc.chapters[0].html).toContain(`url("blob:test-epub-2")`);
    // Image src in chapter HTML rewritten to third.png's blob URL
    expect(doc.chapters[0].html).toContain(`src="blob:test-epub-3"`);
  });

  it("tolerates missing stylesheet entries without failing parsing", async () => {
    const epubBlob = await createSyntheticEpubBlob({
      title: "Broken CSS Book",
      manifest: [
        { id: "css-missing", href: "styles/missing.css", mediaType: "text/css" },
        { id: "css-ok", href: "styles/ok.css", mediaType: "text/css" },
        { id: "ch1", href: "text/ch1.xhtml", mediaType: "application/xhtml+xml" }
      ],
      spine: [{ idref: "ch1" }],
      files: {
        "OEBPS/styles/ok.css": `p { font-weight: bold; }`,
        "OEBPS/text/ch1.xhtml": `<html>
          <head>
            <link rel="stylesheet" href="../styles/missing.css"/>
            <link rel="stylesheet" href="../styles/ok.css"/>
          </head>
          <body><h1>Readable</h1><p>Content survives broken css.</p></body>
        </html>`
      }
    });

    const doc = await parseEpubDocument(epubBlob, "Fallback");

    expect(doc.chapters).toHaveLength(1);
    expect(doc.chapters[0].plainText).toContain("Content survives broken css.");
    expect(doc.chapters[0].html).toContain("font-weight: bold");
    expect(revokedUrls).toEqual([]);
  });

  it("rejects on a missing spine entry and revokes all created blob URLs", async () => {
    const epubBlob = await createSyntheticEpubBlob({
      title: "Broken Spine Book",
      manifest: [
        { id: "img-1", href: "images/a.png", mediaType: "image/png" },
        { id: "img-2", href: "images/b.png", mediaType: "image/png" },
        { id: "ch1", href: "text/ch1.xhtml", mediaType: "application/xhtml+xml" },
        { id: "ch2", href: "text/missing.xhtml", mediaType: "application/xhtml+xml" }
      ],
      spine: [{ idref: "ch1" }, { idref: "ch2" }],
      files: {
        "OEBPS/images/a.png": new Uint8Array([1, 2, 3]),
        "OEBPS/images/b.png": new Uint8Array([4, 5, 6]),
        "OEBPS/text/ch1.xhtml": `<html><body><h1>Chapter 1</h1><p>Valid chapter</p></body></html>`
      }
    });

    await expect(parseEpubDocument(epubBlob, "Fallback")).rejects.toThrow("Missing EPUB entry: OEBPS/text/missing.xhtml");

    expect(createdUrls).toEqual(["blob:test-epub-1", "blob:test-epub-2"]);
    expect(revokedUrls).toEqual(createdUrls);
  });

  it("runs entry.getData concurrently (> 1 active) while staying within the configured concurrency bound", async () => {
    vi.stubGlobal("navigator", { hardwareConcurrency: 4 });
    const configuredBound = getEpubDecompressionConcurrency();
    expect(configuredBound).toBe(4);

    const manifest: SyntheticEpubSpec["manifest"] = [
      { id: "nav", href: "nav.xhtml", mediaType: "application/xhtml+xml", properties: "nav" }
    ];
    const spine: SyntheticEpubSpec["spine"] = [];
    const files: SyntheticEpubSpec["files"] = {
      "OEBPS/nav.xhtml": `<html><body><nav epub:type="toc"><ol><li><a href="text/ch1.xhtml">Ch 1</a></li></ol></nav></body></html>`
    };

    for (let i = 1; i <= 10; i += 1) {
      manifest.push({ id: `img-${i}`, href: `images/img-${i}.png`, mediaType: "image/png" });
      files[`OEBPS/images/img-${i}.png`] = new Uint8Array([i, i + 1, i + 2, i + 3]);
    }
    for (let i = 1; i <= 4; i += 1) {
      manifest.push({ id: `css-${i}`, href: `styles/s-${i}.css`, mediaType: "text/css" });
      files[`OEBPS/styles/s-${i}.css`] = `.c${i} { color: red; }`;
    }
    for (let i = 1; i <= 8; i += 1) {
      manifest.push({ id: `ch-${i}`, href: `text/ch${i}.xhtml`, mediaType: "application/xhtml+xml" });
      spine.push({ idref: `ch-${i}` });
      files[`OEBPS/text/ch${i}.xhtml`] = `<html><body><h1>Ch ${i}</h1><p>Body ${i}</p></body></html>`;
    }

    const epubBlob = await createSyntheticEpubBlob({
      title: "Concurrency Book",
      manifest,
      spine,
      files
    });

    let activeCalls = 0;
    let peakActiveCalls = 0;

    const originalGetEntries = ZipReader.prototype.getEntries;
    vi.spyOn(ZipReader.prototype, "getEntries").mockImplementation(async function (this: ZipReader<unknown>, ...args) {
      const entries = await originalGetEntries.apply(this, args);
      return entries.map((entry: Entry) => {
        if (entry.directory || !("getData" in entry) || typeof entry.getData !== "function") {
          return entry;
        }
        const originalGetData = entry.getData.bind(entry);
        return Object.assign(Object.create(Object.getPrototypeOf(entry)), entry, {
          getData: async (...getDataArgs: Parameters<typeof originalGetData>) => {
            activeCalls += 1;
            peakActiveCalls = Math.max(peakActiveCalls, activeCalls);
            try {
              await new Promise((resolve) => setTimeout(resolve, 10));
              return await originalGetData(...getDataArgs);
            } finally {
              activeCalls -= 1;
            }
          }
        });
      });
    });

    const doc = await parseEpubDocument(epubBlob, "Fallback");

    expect(doc.chapters).toHaveLength(8);
    expect(doc.objectUrls).toHaveLength(10);
    expect(peakActiveCalls).toBeGreaterThan(1);
    expect(peakActiveCalls).toBeLessThanOrEqual(configuredBound);
  });
});
