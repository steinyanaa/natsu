import { describe, expect, it } from "vitest";
import { decodeText, parseTxtDocument } from "./text";

function utf8(text: string): ArrayBuffer {
  return new TextEncoder().encode(text).buffer;
}

function bytes(...values: number[]): ArrayBuffer {
  return new Uint8Array(values).buffer;
}

describe("decodeText", () => {
  it("decodes plain UTF-8", () => {
    expect(decodeText(utf8("hello 世界"))).toBe("hello 世界");
  });

  it("strips a UTF-8 BOM", () => {
    expect(decodeText(bytes(0xef, 0xbb, 0xbf, 0x68, 0x69))).toBe("hi");
  });

  it("decodes UTF-16LE with BOM", () => {
    // "Hi" in UTF-16LE: 0x48 0x00 0x69 0x00, prefixed with FF FE BOM
    expect(decodeText(bytes(0xff, 0xfe, 0x48, 0x00, 0x69, 0x00))).toBe("Hi");
  });

  it("decodes UTF-16BE with BOM", () => {
    // "Hi" in UTF-16BE: 0x00 0x48 0x00 0x69, prefixed with FE FF BOM
    expect(decodeText(bytes(0xfe, 0xff, 0x00, 0x48, 0x00, 0x69))).toBe("Hi");
  });

  it("falls back to gb18030 for non-UTF-8 Chinese bytes", () => {
    // "你好" encoded in GB18030: C4 E3 BA C3 — invalid as UTF-8
    expect(decodeText(bytes(0xc4, 0xe3, 0xba, 0xc3))).toBe("你好");
  });

  it("handles empty and short buffers without out-of-bounds errors", () => {
    expect(decodeText(bytes())).toBe("");
    expect(decodeText(bytes(0x61))).toBe("a");
    expect(decodeText(bytes(0x68, 0x69))).toBe("hi");
  });

  it("returns empty string for BOM-only buffers", () => {
    expect(decodeText(bytes(0xef, 0xbb, 0xbf))).toBe("");
    expect(decodeText(bytes(0xff, 0xfe))).toBe("");
    expect(decodeText(bytes(0xfe, 0xff))).toBe("");
  });

  it("strips BOMs on multi-byte UTF-8, UTF-16LE, and UTF-16BE inputs without mutating the buffer", () => {
    const utf8Payload = new TextEncoder().encode("你好世界");
    const utf8WithBom = new Uint8Array(utf8Payload.length + 3);
    utf8WithBom.set([0xef, 0xbb, 0xbf], 0);
    utf8WithBom.set(utf8Payload, 3);
    const utf8Snapshot = new Uint8Array(utf8WithBom);

    expect(decodeText(utf8WithBom.buffer)).toBe("你好世界");
    expect(Array.from(utf8WithBom)).toEqual(Array.from(utf8Snapshot));

    // "世界" (U+4E16, U+754C) in UTF-16LE and UTF-16BE
    const utf16le = new Uint8Array([0xff, 0xfe, 0x16, 0x4e, 0x4c, 0x75]);
    const utf16leSnapshot = new Uint8Array(utf16le);
    expect(decodeText(utf16le.buffer)).toBe("世界");
    expect(Array.from(utf16le)).toEqual(Array.from(utf16leSnapshot));

    const utf16be = new Uint8Array([0xfe, 0xff, 0x4e, 0x16, 0x75, 0x4c]);
    const utf16beSnapshot = new Uint8Array(utf16be);
    expect(decodeText(utf16be.buffer)).toBe("世界");
    expect(Array.from(utf16be)).toEqual(Array.from(utf16beSnapshot));
  });

  it("respects the 0.01 replacement score boundary for gb18030 fallback", () => {
    // 0xC4 0xE3 is GB18030 for "你", and decodes to two U+FFFD chars in UTF-8.
    // Below 0.01: 199 'a' + 2 U+FFFD => 2 / 201 < 0.01 => keep UTF-8 result.
    const belowThreshold = new Uint8Array(201);
    belowThreshold.fill(0x61, 0, 199);
    belowThreshold[199] = 0xc4;
    belowThreshold[200] = 0xe3;
    expect(decodeText(belowThreshold.buffer)).toBe(`${"a".repeat(199)}\uFFFD\uFFFD`);

    // At 0.01: 198 'a' + 2 U+FFFD => 2 / 200 === 0.01 => fall back to GB18030.
    const atThreshold = new Uint8Array(200);
    atThreshold.fill(0x61, 0, 198);
    atThreshold[198] = 0xc4;
    atThreshold[199] = 0xe3;
    expect(decodeText(atThreshold.buffer)).toBe(`${"a".repeat(198)}你`);
  });

  it("decodes UTF-8 text containing surrogate pairs accurately", () => {
    const sample = "序章 😀 𠀀 旅途继续 🚀";
    expect(decodeText(utf8(sample))).toBe(sample);
  });

  it("decodes a large UTF-8 buffer with exact output and preserves ArrayBuffer immutability", () => {
    const chunk = "第一章 江南烟雨\n春风拂过青石板路，远山如黛。\n\n";
    const expected = chunk.repeat(4000);
    const encoded = new TextEncoder().encode(expected);
    const buffer = encoded.buffer.slice(encoded.byteOffset, encoded.byteOffset + encoded.byteLength);
    const before = new Uint8Array(buffer).slice();

    const decoded = decodeText(buffer);
    expect(decoded).toBe(expected);
    const after = new Uint8Array(buffer);
    expect(after.length).toBe(before.length);
    expect(after.every((value, index) => value === before[index])).toBe(true);

    // Also verify large BOM-prefixed UTF-8 buffer remains immutable with subarray
    const withBom = new Uint8Array(before.length + 3);
    withBom.set([0xef, 0xbb, 0xbf], 0);
    withBom.set(before, 3);
    const bomSnapshot = withBom.slice();

    expect(decodeText(withBom.buffer)).toBe(expected);
    expect(withBom.every((value, index) => value === bomSnapshot[index])).toBe(true);
  });
});

describe("parseTxtDocument", () => {
  it("returns a single empty chapter for blank input", () => {
    const doc = parseTxtDocument(utf8("   \n\n  "), "Empty");
    expect(doc.chapters).toHaveLength(1);
    expect(doc.chapters[0].html).toBe("<p></p>");
    expect(doc.chapters[0].plainText).toBe("");
    expect(doc.toc).toEqual([{ id: "chapter-1", label: "Empty" }]);
  });

  it("wraps unstructured text in a single chapter", () => {
    const doc = parseTxtDocument(utf8("Just a story\n\nwith two paragraphs."), "Story");
    expect(doc.chapters).toHaveLength(1);
    expect(doc.chapters[0].title).toBe("Story");
    expect(doc.chapters[0].html).toBe("<p>Just a story</p><p>with two paragraphs.</p>");
  });

  it("splits on chapter headings when there are at least two", () => {
    const raw = "第一章 开始\n正文一\n\n第二章 结束\n正文二";
    const doc = parseTxtDocument(utf8(raw), "Book");
    expect(doc.chapters).toHaveLength(2);
    expect(doc.chapters[0].title).toBe("第一章 开始");
    expect(doc.chapters[1].title).toBe("第二章 结束");
    expect(doc.chapters[1].plainText).toBe("正文二");
    expect(doc.toc.map((item) => item.label)).toEqual(["第一章 开始", "第二章 结束"]);
  });

  it("does not split when only one heading is present", () => {
    const doc = parseTxtDocument(utf8("第一章 仅此一章\n正文"), "Solo");
    expect(doc.chapters).toHaveLength(1);
    expect(doc.chapters[0].title).toBe("Solo");
  });

  it("escapes HTML and converts single newlines to <br />", () => {
    const doc = parseTxtDocument(utf8("line<one>\nline&two"), "Esc");
    expect(doc.chapters[0].html).toBe("<p>line&lt;one&gt;<br />line&amp;two</p>");
  });

  it("recognizes English chapter headings", () => {
    const raw = "Chapter 1\nfirst\n\nChapter 2\nsecond";
    const doc = parseTxtDocument(utf8(raw), "EN");
    expect(doc.chapters).toHaveLength(2);
    expect(doc.chapters[0].title).toBe("Chapter 1");
  });
});
