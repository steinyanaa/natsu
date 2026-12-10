import { describe, expect, it } from "vitest";
import {
  createSearchWorkerCode,
  indexSearchChapters,
  searchChapters,
  searchIndexedChapters,
  type SearchResult
} from "./searchChapters";

describe("searchChapters", () => {
  const chapters = [
    { id: "c1", title: "第一章", plainText: "Hello 夏天，hello reader。Hello again." },
    { id: "c2", title: "", plainText: "Ｆｏｏ and foo and FOO." }
  ];

  it("finds normalized case-insensitive matches with snippets", () => {
    const [result] = searchChapters(chapters, "HELLO", { contextChars: 6 });

    expect(result).toMatchObject({
      chapterId: "c1",
      chapterTitle: "第一章",
      chapterIndex: 0,
      matchOffset: 0,
      matchLength: 5
    });
    expect(result.snippet).toContain("Hello");
  });

  it("normalizes full-width text and falls back to numbered chapter titles", () => {
    const [result] = searchChapters(chapters, "foo", { contextChars: 4 });

    expect(result.chapterId).toBe("c2");
    expect(result.chapterTitle).toBe("第 2 章");
  });

  it("caps matches per chapter and returns nothing for blank queries", () => {
    expect(searchChapters(chapters, "hello", { maxPerChapter: 2 })).toHaveLength(2);
    expect(searchChapters(chapters, "   ")).toEqual([]);
  });
});

describe("indexSearchChapters and searchIndexedChapters", () => {
  const chapters = [
    { id: "c1", title: "第一章", plainText: "Hello 夏天，hello reader。Hello again. Hello fourth." },
    { id: "c2", title: "", plainText: "Ｆｏｏ and foo and FOO. Also hello there!" },
    { id: "c3", plainText: undefined }
  ];

  it("pre-normalizes chapter text, computes lowercase text, and applies fallback titles", () => {
    const indexed = indexSearchChapters(chapters);

    expect(indexed).toEqual([
      {
        id: "c1",
        title: "第一章",
        normalizedText: "Hello 夏天,hello reader。Hello again. Hello fourth.",
        lowerText: "hello 夏天,hello reader。hello again. hello fourth."
      },
      {
        id: "c2",
        title: "第 2 章",
        normalizedText: "Foo and foo and FOO. Also hello there!",
        lowerText: "foo and foo and foo. also hello there!"
      },
      {
        id: "c3",
        title: "第 3 章",
        normalizedText: "",
        lowerText: ""
      }
    ]);
  });

  it("matches searchChapters output identically across NFKC, case folding, blank queries, and options", () => {
    const indexed = indexSearchChapters(chapters);
    const cases: Array<[string, Parameters<typeof searchChapters>[2]]> = [
      ["HELLO", { contextChars: 6 }],
      ["ＦＯＯ", { contextChars: 4 }],
      ["hello", { maxPerChapter: 2 }],
      ["hello", { maxPerChapter: 10, maxResults: 3 }],
      ["foo", { contextChars: 0, maxResults: 2 }],
      ["   ", {}],
      ["nonexistent", { contextChars: 12 }]
    ];

    for (const [query, options] of cases) {
      expect(searchIndexedChapters(indexed, query, options)).toEqual(
        searchChapters(chapters, query, options)
      );
    }
  });
});

describe("createSearchWorkerCode", () => {
  function instantiateWorker() {
    const posted: Array<{ id: number; results: SearchResult[] }> = [];
    const mockSelf: {
      onmessage: ((e: { data: unknown }) => void) | null;
      postMessage: (msg: { id: number; results: SearchResult[] }) => void;
    } = {
      onmessage: null,
      postMessage(msg) {
        posted.push(msg);
      }
    };

    const runWorker = new Function("self", createSearchWorkerCode());
    runWorker(mockSelf);

    return {
      send(data: unknown) {
        mockSelf.onmessage?.({ data });
      },
      posted
    };
  }

  it("returns empty results if queried before indexing or with empty chapters", () => {
    const worker = instantiateWorker();

    worker.send({ type: "query", id: 1, query: "hello" });
    expect(worker.posted).toEqual([{ id: 1, results: [] }]);

    worker.send({ type: "index", chapters: [] });
    worker.send({ type: "query", id: 2, query: "hello" });
    expect(worker.posted).toEqual([
      { id: 1, results: [] },
      { id: 2, results: [] }
    ]);
  });

  it("indexes once and serves multiple queries with exact searchChapters parity", () => {
    const worker = instantiateWorker();
    const bookA = [
      { id: "c1", title: "第一章", plainText: "Hello 夏天，hello reader。Hello again." },
      { id: "c2", title: "", plainText: "Ｆｏｏ and foo and FOO." }
    ];

    worker.send({ type: "index", chapters: bookA });
    expect(worker.posted).toHaveLength(0);

    worker.send({ type: "query", id: 1, query: "HELLO", options: { contextChars: 6 } });
    worker.send({ type: "query", id: 2, query: "foo", options: { maxPerChapter: 2 } });

    expect(worker.posted).toEqual([
      { id: 1, results: searchChapters(bookA, "HELLO", { contextChars: 6 }) },
      { id: 2, results: searchChapters(bookA, "foo", { maxPerChapter: 2 }) }
    ]);
  });

  it("replaces indexed chapters when receiving a new index message", () => {
    const worker = instantiateWorker();
    const bookA = [{ id: "a1", title: "Book A", plainText: "alpha beta" }];
    const bookB = [{ id: "b1", title: "Book B", plainText: "gamma delta" }];

    worker.send({ type: "index", chapters: bookA });
    worker.send({ type: "query", id: 1, query: "alpha" });
    expect(worker.posted[0]).toEqual({ id: 1, results: searchChapters(bookA, "alpha") });

    worker.send({ type: "index", chapters: bookB });
    worker.send({ type: "query", id: 2, query: "alpha" });
    worker.send({ type: "query", id: 3, query: "gamma" });

    expect(worker.posted[1]).toEqual({ id: 2, results: [] });
    expect(worker.posted[2]).toEqual({ id: 3, results: searchChapters(bookB, "gamma") });
  });
});
