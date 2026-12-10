import {
  BookOpen,
  Check,
  FolderOpen,
  ImageIcon,
  Loader2,
  Pencil,
  Tag,
  Trash2
} from "lucide-react";
import type * as React from "react";
import { memo, useCallback, useEffect, useRef, useState } from "react";
import { AdaptiveGlassCapsule } from "../components/AdaptiveGlassCapsule";
import { IconButton } from "../components/IconButton";
import { classifyCoverEdgeTone, sampleElementEdgeLuminance } from "../reader/edgeLuminance";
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

function BookCover({
  book,
  coverUrl,
  onEdgeTone
}: {
  book: BookRecord;
  coverUrl?: string;
  onEdgeTone?: (bookId: string, tone: "light" | "dark") => void;
}) {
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
        <img
          className="cover-art"
          src={coverUrl}
          alt=""
          onLoad={(e) => {
            if (!onEdgeTone) return;
            const lum = sampleElementEdgeLuminance(e.currentTarget, "top-right");
            onEdgeTone(book.id, classifyCoverEdgeTone(lum));
          }}
        />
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
  tagTriggerRefs: React.RefObject<Map<string, HTMLButtonElement>>;
  tagMenuRef: React.RefObject<HTMLDivElement | null>;
  onOpen: (book: BookRecord, rect?: DOMRect) => void;
  onRemove: (book: BookRecord) => void;
  onEdit: (book: BookRecord) => void;
  onSelect: (id: string, ctrl: boolean) => void;
  onToggleCollection: (collectionId: string, bookId: string, add: boolean) => void;
  onRefetchCover: (book: BookRecord) => Promise<void>;
  onToggleTagMenu: (book: BookRecord) => void;
  onCloseTagMenu: (bookId: string, restoreFocus: boolean) => void;
  onTagMenuKeyDown: (bookId: string, event: React.KeyboardEvent<HTMLDivElement>) => void;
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
  tagTriggerRefs,
  tagMenuRef,
  onOpen,
  onRemove,
  onEdit,
  onSelect,
  onToggleCollection,
  onRefetchCover,
  onToggleTagMenu,
  onCloseTagMenu,
  onTagMenuKeyDown
}: BookTileProps) {
  const coverButtonRef = useRef<HTMLButtonElement | null>(null);
  const bookRef = useRef(book);
  bookRef.current = book;
  const [edgeTone, setEdgeTone] = useState<"light" | "dark" | undefined>();

  const handleEdgeTone = useCallback((_bookId: string, tone: "light" | "dark") => {
    setEdgeTone((prev) => (prev === tone ? prev : tone));
  }, []);

  // Bright white cover edges use dark glass buttons; dark cover edges adapt via app appearance
  // with elevated backing boost so icons always maintain >= 4.5:1 contrast.
  const actionTone = edgeTone === "light" ? "dark" : "auto";
  const actionBoost = edgeTone === "light" ? 0.72 : 0.45;

  const registerTagTrigger = useCallback(
    (el: HTMLButtonElement | null) => {
      if (el) {
        tagTriggerRefs.current.set(book.id, el);
      } else {
        tagTriggerRefs.current.delete(book.id);
      }
    },
    [book.id, tagTriggerRefs]
  );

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

  const tagMenuId = `tag-menu-${book.id}`;
  const selectLabel = isSelected ? `取消选择 ${book.title}` : `选择 ${book.title}`;

  return (
    <article
      className={`book-tile${isSelected ? " selected" : ""}${isTagMenuOpen ? " menu-open" : ""}`}
      data-cover-edge={edgeTone}
      style={{ "--stagger": index } as React.CSSProperties}
      onClick={(e) => { if (e.ctrlKey || e.metaKey) { onSelect(book.id, true); e.preventDefault(); } }}
    >
      <button
        type="button"
        className={`tile-select-toggle${isSelected ? " selected" : ""}`}
        aria-pressed={isSelected}
        aria-label={selectLabel}
        title={selectLabel}
        onClick={(e) => {
          e.stopPropagation();
          onSelect(book.id, true);
        }}
      >
        {isSelected ? <Check size={14} strokeWidth={2.75} aria-hidden="true" /> : null}
      </button>
      <button
        type="button"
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
        <BookCover book={book} coverUrl={coverUrl} onEdgeTone={handleEdgeTone} />
      </button>
      <div className="book-info">
        <h2>{book.title}</h2>
        <p>
          <span className="format-chip">{book.format.toUpperCase()}</span>
          <span>{formatBytes(book.size)}</span>
          <span>{percentLabel(book.progress)}</span>
        </p>
      </div>
      <div className="book-actions">
        <button type="button" className="soft-button pressable compact-action" onClick={() => onOpen(book)}>
          <BookOpen size={16} />
          <span>{book.progress ? t("continueReading") : t("open")}</span>
        </button>
        <AdaptiveGlassCapsule
          as={IconButton}
          variant="icon-button"
          tone={actionTone}
          backingBoost={actionBoost}
          className="icon-button pressable"
          label={`${t("editMetadata")}: ${book.title}`}
          title={t("editMetadata")}
          onClick={() => onEdit(book)}
        >
          <Pencil size={17} />
        </AdaptiveGlassCapsule>
        <AdaptiveGlassCapsule
          as={IconButton}
          variant="icon-button"
          tone={actionTone}
          backingBoost={actionBoost}
          className="icon-button pressable"
          label={`${t("refetchCover")}: ${book.title}`}
          title={t("refetchCover")}
          disabled={isFetchingCover}
          onClick={() => onRefetchCover(book)}
        >
          {isFetchingCover
            ? <Loader2 size={17} className="spin" />
            : <ImageIcon size={17} />}
        </AdaptiveGlassCapsule>
        {collections.length > 0 && (
          <div
            className="tag-menu-anchor"
            onKeyDown={(e) => {
              if (isTagMenuOpen) {
                onTagMenuKeyDown(book.id, e);
              }
            }}
          >
            <AdaptiveGlassCapsule
              as={IconButton}
              ref={registerTagTrigger}
              variant="icon-button"
              tone={actionTone}
              backingBoost={actionBoost}
              className="icon-button pressable"
              label={`${t("addToCollection")}: ${book.title}`}
              title={t("addToCollection")}
              aria-haspopup="menu"
              expanded={isTagMenuOpen}
              controls={isTagMenuOpen ? tagMenuId : undefined}
              onClick={(e) => {
                e.stopPropagation();
                onToggleTagMenu(book);
              }}
            >
              <Tag size={17} />
            </AdaptiveGlassCapsule>
            {isTagMenuOpen && (
              <div
                ref={tagMenuRef}
                id={tagMenuId}
                className="tag-dropdown"
                role="menu"
                aria-label={t("collections")}
                onClick={(e) => e.stopPropagation()}
              >
                {collections.map((col) => {
                  const inCol = col.bookIds.includes(book.id);
                  return (
                    <button
                      key={col.id}
                      type="button"
                      role="menuitemcheckbox"
                      aria-checked={inCol}
                      className={`tag-dropdown-item${inCol ? " active" : ""}`}
                      onClick={() => {
                        onToggleCollection(col.id, book.id, !inCol);
                        onCloseTagMenu(book.id, true);
                      }}
                    >
                      <FolderOpen size={14} aria-hidden="true" />
                      <span>{col.name}</span>
                      {inCol && <span className="tag-check" aria-hidden="true">✓</span>}
                    </button>
                  );
                })}
              </div>
            )}
          </div>
        )}
        <AdaptiveGlassCapsule
          as={IconButton}
          variant="icon-button"
          tone={actionTone}
          backingBoost={actionBoost}
          className="icon-button pressable"
          label={`${t("remove")}: ${book.title}`}
          title={t("remove")}
          onClick={() => onRemove(book)}
        >
          <Trash2 size={17} />
        </AdaptiveGlassCapsule>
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
  const tagTriggerRefs = useRef(new Map<string, HTMLButtonElement>());
  const tagMenuRef = useRef<HTMLDivElement | null>(null);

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

  useEffect(() => {
    return () => {
      observerRef.current?.disconnect();
      observerRef.current = null;
    };
  }, []);

  // Focus first item when collection menu opens and close on outside click
  useEffect(() => {
    if (!tagMenuBook) {
      return;
    }

    const firstItem = tagMenuRef.current?.querySelector<HTMLButtonElement>("[role='menuitemcheckbox']");
    firstItem?.focus();

    const handlePointerDown = (event: MouseEvent) => {
      const target = event.target as Node | null;
      if (!target) return;
      const trigger = tagTriggerRefs.current.get(tagMenuBook.id);
      if (tagMenuRef.current?.contains(target) || trigger?.contains(target)) {
        return;
      }
      setTagMenuBook(null);
    };

    document.addEventListener("mousedown", handlePointerDown);
    return () => document.removeEventListener("mousedown", handlePointerDown);
  }, [tagMenuBook]);

  const closeTagMenu = useCallback((bookId: string, restoreFocus: boolean) => {
    setTagMenuBook(null);
    if (restoreFocus) {
      tagTriggerRefs.current.get(bookId)?.focus();
    }
  }, []);

  const handleTagMenuKeyDown = useCallback(
    (bookId: string, event: React.KeyboardEvent<HTMLDivElement>) => {
      if (event.key === "Escape") {
        event.preventDefault();
        event.stopPropagation();
        closeTagMenu(bookId, true);
        return;
      }

      const items = Array.from(
        tagMenuRef.current?.querySelectorAll<HTMLButtonElement>("[role='menuitemcheckbox']") ?? []
      );
      if (!items.length) {
        return;
      }

      const currentIdx = items.indexOf(document.activeElement as HTMLButtonElement);
      if (event.key === "ArrowDown") {
        event.preventDefault();
        items[(currentIdx + 1) % items.length]?.focus();
      } else if (event.key === "ArrowUp") {
        event.preventDefault();
        items[(currentIdx - 1 + items.length) % items.length]?.focus();
      } else if (event.key === "Home") {
        event.preventDefault();
        items[0]?.focus();
      } else if (event.key === "End") {
        event.preventDefault();
        items[items.length - 1]?.focus();
      }
    },
    [closeTagMenu]
  );

  const hasSelection = selectedIds.size > 0;

  return (
    <section
      className={`book-shelf ${view}`}
      data-has-selection={hasSelection ? "true" : undefined}
    >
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
          tagTriggerRefs={tagTriggerRefs}
          tagMenuRef={tagMenuRef}
          onOpen={onOpen}
          onRemove={onRemove}
          onEdit={onEdit}
          onSelect={onSelect}
          onToggleCollection={onToggleCollection}
          onRefetchCover={onRefetchCover}
          onToggleTagMenu={handleToggleTagMenu}
          onCloseTagMenu={closeTagMenu}
          onTagMenuKeyDown={handleTagMenuKeyDown}
        />
      ))}
    </section>
  );
}
