import {
  BookOpen,
  FolderOpen,
  ImageIcon,
  Loader2,
  Pencil,
  Tag,
  Trash2
} from "lucide-react";
import type * as React from "react";
import { memo, useCallback, useEffect, useRef, useState } from "react";
import type { createTranslator } from "../i18n";
import type { BookRecord, Collection, ReaderProgress } from "../types";
import type { ShelfView } from "./useBookShelf";

function formatBytes(size: number): string {
  if (size < 1024 * 1024) {
    return `${Math.max(1, Math.round(size / 1024))} KB`;
  }
  return `${(size / 1024 / 1024).toFixed(1)} MB`;
}

function percentLabel(progress?: ReaderProgress): string {
  if (!progress) {
    return "0%";
  }
  return `${Math.max(0, Math.min(100, Math.round(progress.percent * 100)))}%`;
}

function BookCover({ book, coverUrl }: { book: BookRecord; coverUrl?: string }) {
  const hue = book.coverSeed % 360;

  return (
    <div
      className={`book-cover ${coverUrl ? "has-art" : "synthetic-cover"}`}
      style={
        {
          "--cover-hue": hue,
          "--cover-accent": `hsl(${(hue + 72) % 360} 88% 74%)`
        } as React.CSSProperties
      }
    >
      {coverUrl ? (
        <img className="cover-art" src={coverUrl} alt="" />
      ) : (
        <>
          <span>{book.format.toUpperCase()}</span>
          <strong>{book.title.slice(0, 16)}</strong>
          <i aria-hidden="true" />
        </>
      )}
    </div>
  );
}

interface BookTileProps {
  book: BookRecord;
  index: number;
  coverUrl?: string;
  isFetchingCover: boolean;
  isSelected: boolean;
  isTagMenuOpen: boolean;
  collections: Collection[];
  t: ReturnType<typeof createTranslator>;
  ensureObserver: () => IntersectionObserver | null;
  bookByEl: React.RefObject<WeakMap<Element, BookRecord>>;
  onOpen: (book: BookRecord, rect?: DOMRect) => void;
  onRemove: (book: BookRecord) => void;
  onEdit: (book: BookRecord) => void;
  onSelect: (id: string, ctrl: boolean) => void;
  onToggleCollection: (collectionId: string, bookId: string, add: boolean) => void;
  onRefetchCover: (book: BookRecord) => Promise<void>;
  onToggleTagMenu: (book: BookRecord) => void;
  onCloseTagMenu: () => void;
}

export const BookTile = memo(function BookTile({
  book,
  index,
  coverUrl,
  isFetchingCover,
  isSelected,
  isTagMenuOpen,
  collections,
  t,
  ensureObserver,
  bookByEl,
  onOpen,
  onRemove,
  onEdit,
  onSelect,
  onToggleCollection,
  onRefetchCover,
  onToggleTagMenu,
  onCloseTagMenu
}: BookTileProps) {
  const coverButtonRef = useRef<HTMLButtonElement | null>(null);
  const bookRef = useRef(book);
  bookRef.current = book;

  useEffect(() => {
    const el = coverButtonRef.current;
    if (el) {
      bookByEl.current.set(el, book);
    }
  }, [book, bookByEl]);

  useEffect(() => {
    const el = coverButtonRef.current;
    if (!el) return;
    const observer = ensureObserver();
    if (!observer) return;
    bookByEl.current.set(el, bookRef.current);
    observer.observe(el);
    return () => {
      observer.unobserve(el);
    };
  }, [ensureObserver, bookByEl]);

  return (
    <article
      className={`book-tile${isSelected ? " selected" : ""}`}
      style={{ "--stagger": index } as React.CSSProperties}
      onClick={(e) => { if (e.ctrlKey || e.metaKey) { onSelect(book.id, true); e.preventDefault(); } }}
    >
      <button
        ref={coverButtonRef}
        className="cover-button"
        onClick={(e) => {
          if (!(e.ctrlKey || e.metaKey)) {
            const rect = (e.currentTarget as HTMLButtonElement).getBoundingClientRect();
            onOpen(book, rect);
          }
        }}
        title={book.title}
      >
        <BookCover book={book} coverUrl={coverUrl} />
        {isSelected && <div className="tile-selected-badge" aria-label="已选中" />}
      </button>
      <div className="book-info">
        <div>
          <h2>{book.title}</h2>
          <p>
            <span className="format-chip">{book.format.toUpperCase()}</span>
            <span>{formatBytes(book.size)}</span>
            <span>{percentLabel(book.progress)}</span>
          </p>
        </div>
        <div className="book-actions">
          <button className="soft-button pressable compact-action" onClick={() => onOpen(book)}>
            <BookOpen size={16} />
            <span>{book.progress ? t("continueReading") : t("open")}</span>
          </button>
          <button className="icon-button pressable" title={t("editMetadata")} onClick={() => onEdit(book)}>
            <Pencil size={17} />
          </button>
          <button
            className="icon-button pressable"
            title="重新抓取封面"
            disabled={isFetchingCover}
            onClick={() => onRefetchCover(book)}
          >
            {isFetchingCover
              ? <Loader2 size={17} className="spin" />
              : <ImageIcon size={17} />}
          </button>
          {collections.length > 0 && (
            <div className="tag-menu-anchor">
              <button
                className="icon-button pressable"
                title={t("addToCollection")}
                onClick={(e) => {
                  e.stopPropagation();
                  onToggleTagMenu(book);
                }}
              >
                <Tag size={17} />
              </button>
              {isTagMenuOpen && (
                <div className="tag-dropdown" onClick={(e) => e.stopPropagation()}>
                  {collections.map((col) => {
                    const inCol = col.bookIds.includes(book.id);
                    return (
                      <button
                        key={col.id}
                        className={`tag-dropdown-item${inCol ? " active" : ""}`}
                        onClick={() => {
                          onToggleCollection(col.id, book.id, !inCol);
                          onCloseTagMenu();
                        }}
                      >
                        <FolderOpen size={14} />
                        <span>{col.name}</span>
                        {inCol && <span className="tag-check">✓</span>}
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          )}
          <button className="icon-button pressable" title={t("remove")} onClick={() => onRemove(book)}>
            <Trash2 size={17} />
          </button>
        </div>
      </div>
    </article>
  );
});

export function BookShelf({
  books,
  view,
  coverUrls,
  t,
  selectedIds,
  collections,
  onOpen,
  onRemove,
  onEdit,
  onSelect,
  onToggleCollection,
  onRefetchCover,
  fetchingCoverIds,
  onCoverNeeded
}: {
  books: BookRecord[];
  view: ShelfView;
  coverUrls: Map<string, string>;
  t: ReturnType<typeof createTranslator>;
  selectedIds: Set<string>;
  collections: Collection[];
  onOpen: (book: BookRecord, rect?: DOMRect) => void;
  onRemove: (book: BookRecord) => void;
  onEdit: (book: BookRecord) => void;
  onSelect: (id: string, ctrl: boolean) => void;
  onToggleCollection: (collectionId: string, bookId: string, add: boolean) => void;
  onRefetchCover: (book: BookRecord) => Promise<void>;
  fetchingCoverIds: Set<string>;
  onCoverNeeded: (book: BookRecord) => void;
}) {
  const [tagMenuBook, setTagMenuBook] = useState<BookRecord | null>(null);

  const observerRef = useRef<IntersectionObserver | null>(null);
  const onCoverNeededRef = useRef(onCoverNeeded);
  onCoverNeededRef.current = onCoverNeeded;
  const bookByEl = useRef(new WeakMap<Element, BookRecord>());

  // Create the observer on demand from the tile effect. StrictMode (dev) mounts
  // → unmounts → remounts, disconnecting and nulling the observer in between.
  // Lazily (re)creating it here guarantees a live observer exists whenever a
  // tile mounts, in both dev StrictMode and production.
  const ensureObserver = useCallback((): IntersectionObserver | null => {
    if (!observerRef.current && typeof IntersectionObserver !== "undefined") {
      observerRef.current = new IntersectionObserver(
        (entries) => {
          for (const entry of entries) {
            if (!entry.isIntersecting) continue;
            const book = bookByEl.current.get(entry.target);
            if (book) onCoverNeededRef.current(book);
          }
        },
        { rootMargin: "300px 0px" }
      );
    }
    return observerRef.current;
  }, []);

  const handleToggleTagMenu = useCallback((book: BookRecord) => {
    setTagMenuBook((prev) => (prev?.id === book.id ? null : book));
  }, []);

  const handleCloseTagMenu = useCallback(() => {
    setTagMenuBook(null);
  }, []);

  useEffect(() => {
    return () => {
      observerRef.current?.disconnect();
      observerRef.current = null;
    };
  }, []);

  return (
    <section className={`book-shelf ${view}`}>
      {books.map((book, index) => (
        <BookTile
          key={book.id}
          book={book}
          index={index}
          coverUrl={coverUrls.get(book.id)}
          isFetchingCover={fetchingCoverIds.has(book.id)}
          isSelected={selectedIds.has(book.id)}
          isTagMenuOpen={tagMenuBook?.id === book.id}
          collections={collections}
          t={t}
          ensureObserver={ensureObserver}
          bookByEl={bookByEl}
          onOpen={onOpen}
          onRemove={onRemove}
          onEdit={onEdit}
          onSelect={onSelect}
          onToggleCollection={onToggleCollection}
          onRefetchCover={onRefetchCover}
          onToggleTagMenu={handleToggleTagMenu}
          onCloseTagMenu={handleCloseTagMenu}
        />
      ))}
    </section>
  );
}
