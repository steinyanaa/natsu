import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import { createTranslator } from "../i18n";
import type { BookRecord, Collection } from "../types";
import { BookShelf } from "./BookShelf";

const sampleBooks: BookRecord[] = [
  {
    id: "book-1",
    title: "The Summer Book",
    author: "Tove Jansson",
    format: "pdf",
    fileName: "the-summer-book.pdf",
    size: 5_138_022,
    importedAt: "2026-06-01T10:00:00.000Z",
    coverSeed: 95,
    hash: "hash-1",
    fileUrl: "book-file://book-1",
    bookmarks: [],
    highlights: [],
    progress: { kind: "page", current: 12, total: 80, percent: 0.15, updatedAt: "2026-06-10T10:00:00.000Z" }
  },
  {
    id: "book-2",
    title: "Ocean Waves Artbook",
    author: "Studio Ghibli",
    format: "epub",
    fileName: "ocean-waves.epub",
    size: 12_582_912,
    importedAt: "2026-06-04T10:00:00.000Z",
    coverSeed: 210,
    hash: "hash-2",
    fileUrl: "book-file://book-2",
    bookmarks: [],
    highlights: []
  }
];

const sampleCollections: Collection[] = [
  { id: "col-1", name: "夏日书单", bookIds: ["book-1"], createdAt: "2026-06-01T00:00:00.000Z" }
];

function renderShelf(overrides: Partial<Parameters<typeof BookShelf>[0]> = {}): string {
  return renderToStaticMarkup(
    <BookShelf
      books={sampleBooks}
      view="grid"
      coverUrls={new Map([["book-2", "https://example.test/cover.jpg"]])}
      t={createTranslator("zh-CN")}
      selectedIds={new Set(["book-1"])}
      collections={sampleCollections}
      onOpen={vi.fn()}
      onRemove={vi.fn()}
      onEdit={vi.fn()}
      onSelect={vi.fn()}
      onToggleCollection={vi.fn()}
      onRefetchCover={vi.fn(async () => {})}
      fetchingCoverIds={new Set()}
      onCoverNeeded={vi.fn()}
      {...overrides}
    />
  );
}

describe("BookShelf", () => {
  it("renders .book-actions as a direct sibling after .book-info inside each .book-tile", () => {
    const html = renderShelf({ view: "grid" });
    expect(html).toContain('<div class="book-info"><h2>The Summer Book</h2>');
    expect(html).toContain('</div><div class="book-actions">');
    // Ensure .book-actions is not nested inside .book-info
    const infoBlocks = [...html.matchAll(/<div class="book-info">([\s\S]*?)<\/div><div class="book-actions">/g)];
    expect(infoBlocks).toHaveLength(2);
    for (const block of infoBlocks) {
      expect(block[1]).not.toContain("book-actions");
    }
  });

  it("renders all four icon action buttons when collections exist and three when none exist", () => {
    const withCollections = renderShelf({ view: "grid", books: [sampleBooks[0]] });
    expect(withCollections.match(/class="[^"]*\bicon-button pressable\b"/g)?.length).toBe(4);

    const withoutCollections = renderShelf({ view: "grid", books: [sampleBooks[0]], collections: [] });
    expect(withoutCollections.match(/class="[^"]*\bicon-button pressable\b"/g)?.length).toBe(3);
  });

  it("renders selected toggle button on selected tiles and cover art image when coverUrl is provided", () => {
    const html = renderShelf({ view: "grid" });
    expect(html).toContain('class="book-tile selected"');
    expect(html).toContain('class="tile-select-toggle selected"');
    expect(html).toContain('aria-pressed="true"');
    expect(html).toContain('class="book-cover has-art"');
    expect(html).toContain('class="cover-art" src="https://example.test/cover.jpg"');
  });

  it("preserves list view class and structure", () => {
    const html = renderShelf({ view: "list" });
    expect(html).toContain('class="book-shelf list"');
    expect(html).toContain('</div><div class="book-actions">');
  });
});
