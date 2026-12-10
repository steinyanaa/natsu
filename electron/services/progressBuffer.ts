import type { BookRecord, ReaderProgress } from "../ipc/types.js";

export const PROGRESS_FLUSH_DELAY_MS = 5000;

interface ProgressBooksStore {
  get(key: "books", defaultValue: BookRecord[]): BookRecord[];
  set(key: "books", value: BookRecord[]): void;
}

type StoreAccessor = () => ProgressBooksStore;

let storeAccessor: StoreAccessor | null = null;

// P0-4: debounce progress writes to avoid full-library JSON rewrite on every page turn
const pendingProgressUpdates = new Map<string, ReaderProgress>();
let progressFlushTimer: ReturnType<typeof setTimeout> | null = null;

function clearFlushTimer(): void {
  if (progressFlushTimer !== null) {
    clearTimeout(progressFlushTimer);
    progressFlushTimer = null;
  }
}

export function registerProgressStore(accessor: StoreAccessor): void {
  storeAccessor = accessor;
}

export function getPendingProgress(id: string): ReaderProgress | undefined {
  return pendingProgressUpdates.get(id);
}

export function consumePendingProgress(id: string): ReaderProgress | undefined {
  const pending = pendingProgressUpdates.get(id);
  if (pending !== undefined) {
    pendingProgressUpdates.delete(id);
    if (pendingProgressUpdates.size === 0) {
      clearFlushTimer();
    }
  }
  return pending;
}

export function clearPendingProgress(id: string): void {
  pendingProgressUpdates.delete(id);
  if (pendingProgressUpdates.size === 0) {
    clearFlushTimer();
  }
}

export function flushProgressUpdates(): void {
  clearFlushTimer();
  if (pendingProgressUpdates.size === 0) return;
  if (!storeAccessor) {
    throw new Error("Store not initialized. Call initStore() in app.whenReady() first.");
  }

  const store = storeAccessor();
  const books = store.get("books", []);
  const updates = new Map(pendingProgressUpdates);
  pendingProgressUpdates.clear();

  let changed = false;
  const updated = books.map((book) => {
    const nextProgress = updates.get(book.id);
    if (nextProgress === undefined) {
      return book;
    }
    changed = true;
    return { ...book, progress: nextProgress };
  });

  if (changed) {
    store.set("books", updated);
  }
}

export function queueProgressUpdate(id: string, progress: ReaderProgress): void {
  pendingProgressUpdates.set(id, progress);
  clearFlushTimer();
  progressFlushTimer = setTimeout(flushProgressUpdates, PROGRESS_FLUSH_DELAY_MS);
}
