import type {
  BackupBookRecord,
  BookRecord,
  Collection,
  LibraryBackupPayload,
  ReaderPreferences,
  ReadingSession
} from "../ipc/types.js";
import { getAllSessions, mergeSessions, setAllSessions } from "./sessions.js";
import {
  defaultPreferences,
  getStore,
  migratePreferences,
  normalizePreferences
} from "./store.js";

export interface RawBackupPayload {
  version?: number;
  books?: Partial<BookRecord>[];
  preferences?: Partial<ReaderPreferences>;
  collections?: Partial<Collection>[];
}

function dedupeStrings(values: string[]): string[] {
  const seen = new Set<string>();
  const result: string[] = [];
  for (const value of values) {
    if (typeof value !== "string" || !value || seen.has(value)) continue;
    seen.add(value);
    result.push(value);
  }
  return result;
}

/**
 * Pure helper: merge incoming collections into existing collections by collection ID.
 * Existing collections not present in incoming are preserved. Matching IDs merge
 * metadata and union `bookIds` without duplicates.
 */
export function mergeCollections(
  existing: Collection[],
  incoming: Partial<Collection>[]
): Collection[] {
  const byId = new Map<string, Collection>();
  const order: string[] = [];

  for (const col of existing) {
    if (!col || typeof col.id !== "string" || !col.id) continue;
    byId.set(col.id, {
      ...col,
      bookIds: dedupeStrings(Array.isArray(col.bookIds) ? col.bookIds : [])
    });
    order.push(col.id);
  }

  for (const raw of incoming) {
    if (!raw || typeof raw.id !== "string" || !raw.id.trim()) continue;
    const id = raw.id.trim();
    const incomingBookIds = dedupeStrings(Array.isArray(raw.bookIds) ? raw.bookIds : []);
    const current = byId.get(id);

    if (current) {
      byId.set(id, {
        ...current,
        name: typeof raw.name === "string" && raw.name.trim() ? raw.name.trim() : current.name,
        color: raw.color !== undefined ? raw.color : current.color,
        createdAt: typeof raw.createdAt === "string" && raw.createdAt ? current.createdAt || raw.createdAt : current.createdAt,
        bookIds: dedupeStrings([...current.bookIds, ...incomingBookIds])
      });
    } else {
      const name = typeof raw.name === "string" && raw.name.trim() ? raw.name.trim() : id;
      byId.set(id, {
        id,
        name,
        bookIds: incomingBookIds,
        ...(raw.color !== undefined ? { color: raw.color } : {}),
        createdAt: typeof raw.createdAt === "string" && raw.createdAt ? raw.createdAt : new Date().toISOString()
      });
      order.push(id);
    }
  }

  return order.map((id) => byId.get(id)!);
}

/**
 * Build a version 1 backup payload from the current Electron store and sessions store.
 * Never includes local `filePath`, re-attaches `readingSessions` from `natsu-sessions.json`,
 * and includes `preferences` and `collections`.
 */
export function buildBackupPayload(): LibraryBackupPayload {
  const sessionsByBook = getAllSessions();
  const books: BackupBookRecord[] = getStore()
    .get("books", [])
    .map((book) => {
      const { filePath: _fp, ...rest } = book;
      return {
        ...rest,
        readingSessions: sessionsByBook.get(book.id) ?? []
      };
    });
  const preferences = getStore().get("preferences");
  const collections = getStore().get("collections", []);
  return {
    version: 1,
    books,
    preferences,
    collections
  };
}

/**
 * Merge a parsed backup payload into the current Electron store and sessions store.
 * Backward-compatible with version 1 backups that omit `collections`.
 */
export function importBackupPayload(parsed: RawBackupPayload | null | undefined): boolean {
  if (!parsed || !Array.isArray(parsed.books)) {
    return false;
  }

  const existing = getStore().get("books", []);
  const existingByHash = new Map(existing.map((b) => [b.hash, b]));
  let sessionsByBook: Map<string, ReadingSession[]> | undefined;
  let sessionsDirty = false;

  for (const imported of parsed.books) {
    if (!imported || !imported.hash || !imported.id) continue;
    const match = existingByHash.get(imported.hash);
    if (match) {
      const merged: BookRecord = {
        ...match,
        bookmarks: imported.bookmarks ?? match.bookmarks,
        highlights: imported.highlights ?? match.highlights,
        progress: imported.progress ?? match.progress,
        ...(imported.tags !== undefined ? { tags: imported.tags } : {}),
        ...(imported.preferences !== undefined ? { preferences: imported.preferences } : {})
      };
      existingByHash.set(match.hash, merged);

      if (imported.readingSessions && imported.readingSessions.length) {
        sessionsByBook ??= getAllSessions();
        const current = sessionsByBook.get(match.id) ?? [];
        const next = mergeSessions(current, imported.readingSessions);
        if (next.length !== current.length || next.some((s, i) => s !== current[i])) {
          sessionsByBook.set(match.id, next);
          sessionsDirty = true;
        }
      }
    }
  }

  if (sessionsDirty && sessionsByBook) {
    setAllSessions(sessionsByBook);
  }

  getStore().set("books", [...existingByHash.values()]);

  if (parsed.preferences) {
    const userPrefs = getStore().get("preferences");
    getStore().set(
      "preferences",
      normalizePreferences(
        migratePreferences({ ...defaultPreferences(), ...userPrefs, ...parsed.preferences })
      )
    );
  }

  if (Array.isArray(parsed.collections)) {
    const existingCollections = getStore().get("collections", []);
    getStore().set("collections", mergeCollections(existingCollections, parsed.collections));
  }

  return true;
}
