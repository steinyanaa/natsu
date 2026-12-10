export interface SearchableChapter {
  id: string;
  title?: string;
  plainText?: string;
}

export interface IndexedSearchChapter {
  id: string;
  title: string;
  normalizedText: string;
  lowerText: string;
}

export interface SearchResult {
  chapterId: string;
  chapterTitle: string;
  chapterIndex: number;
  snippet: string;
  matchOffset: number;
  matchLength: number;
}

export interface SearchChapterOptions {
  maxResults?: number;
  maxPerChapter?: number;
  contextChars?: number;
}

export function indexSearchChapters(chapters: SearchableChapter[]): IndexedSearchChapter[] {
  const indexed: IndexedSearchChapter[] = new Array(chapters.length);
  for (let chapterIndex = 0; chapterIndex < chapters.length; chapterIndex++) {
    const chapter = chapters[chapterIndex];
    const normalizedText = (chapter.plainText || "").normalize("NFKC");
    indexed[chapterIndex] = {
      id: chapter.id,
      title: chapter.title || `第 ${chapterIndex + 1} 章`,
      normalizedText,
      lowerText: normalizedText.toLowerCase()
    };
  }
  return indexed;
}

export function searchIndexedChapters(
  indexedChapters: IndexedSearchChapter[],
  query: string,
  options: SearchChapterOptions = {}
): SearchResult[] {
  const normalizedQuery = query.normalize("NFKC").trim().toLowerCase();
  if (!normalizedQuery) {
    return [];
  }

  const maxResults = options.maxResults ?? 60;
  const maxPerChapter = options.maxPerChapter ?? 3;
  const contextChars = options.contextChars ?? 60;
  const found: SearchResult[] = [];

  for (let chapterIndex = 0; chapterIndex < indexedChapters.length; chapterIndex++) {
    const chapter = indexedChapters[chapterIndex];
    const text = chapter.normalizedText;
    const searchText = chapter.lowerText;
    let pos = 0;
    let count = 0;

    while (count < maxPerChapter && found.length < maxResults) {
      const idx = searchText.indexOf(normalizedQuery, pos);
      if (idx < 0) {
        break;
      }

      const start = Math.max(0, idx - contextChars);
      const end = Math.min(text.length, idx + normalizedQuery.length + contextChars);
      found.push({
        chapterId: chapter.id,
        chapterTitle: chapter.title,
        chapterIndex,
        snippet: text.slice(start, end),
        matchOffset: idx - start,
        matchLength: normalizedQuery.length
      });

      pos = idx + normalizedQuery.length;
      count++;
    }

    if (found.length >= maxResults) {
      break;
    }
  }

  return found;
}

export function searchChapters(
  chapters: SearchableChapter[],
  query: string,
  options: SearchChapterOptions = {}
): SearchResult[] {
  const normalizedQuery = query.normalize("NFKC").trim().toLowerCase();
  if (!normalizedQuery) {
    return [];
  }

  const maxResults = options.maxResults ?? 60;
  const maxPerChapter = options.maxPerChapter ?? 3;
  const contextChars = options.contextChars ?? 60;
  const found: SearchResult[] = [];

  for (let chapterIndex = 0; chapterIndex < chapters.length; chapterIndex++) {
    const chapter = chapters[chapterIndex];
    const text = (chapter.plainText || "").normalize("NFKC");
    const searchText = text.toLowerCase();
    let pos = 0;
    let count = 0;

    while (count < maxPerChapter && found.length < maxResults) {
      const idx = searchText.indexOf(normalizedQuery, pos);
      if (idx < 0) {
        break;
      }

      const start = Math.max(0, idx - contextChars);
      const end = Math.min(text.length, idx + normalizedQuery.length + contextChars);
      found.push({
        chapterId: chapter.id,
        chapterTitle: chapter.title || `第 ${chapterIndex + 1} 章`,
        chapterIndex,
        snippet: text.slice(start, end),
        matchOffset: idx - start,
        matchLength: normalizedQuery.length
      });

      pos = idx + normalizedQuery.length;
      count++;
    }

    if (found.length >= maxResults) {
      break;
    }
  }

  return found;
}

export function createSearchWorkerCode(): string {
  return `
    const indexSearchChapters = ${indexSearchChapters.toString()};
    const searchIndexedChapters = ${searchIndexedChapters.toString()};
    let indexedChapters = [];
    self.onmessage = function(e) {
      const data = e.data;
      if (!data) {
        return;
      }
      if (data.type === "index") {
        indexedChapters = indexSearchChapters(Array.isArray(data.chapters) ? data.chapters : []);
        return;
      }
      if (data.type === "query") {
        const results = searchIndexedChapters(indexedChapters, data.query, data.options);
        self.postMessage({ id: data.id, results });
      }
    };
  `;
}
