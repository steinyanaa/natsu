import type {
  BookFormat,
  ThemeName,
  ThemeMode,
  ThemeSource,
  LanguageCode,
  MotionMode,
  ReaderMode,
  ReaderFontFamily,
  ReaderImageMode,
  ComicFitMode,
  ComicLayout,
  ReadingDirection,
  ReaderPreloadIntensity,
  ReaderPageTurnDistance,
  ComicNightFilter,
  OnlineSourceKind,
  ThemeCustomColors,
  ReaderProgress,
  Bookmark,
  Highlight,
  WellnessPreferences,
  OnlineSource,
  ReaderPreferences,
  ReadingSession,
  Collection,
  ClientBookRecord
} from "../electron/shared/schema";

export type {
  BookFormat,
  ThemeName,
  ThemeMode,
  ThemeSource,
  LanguageCode,
  MotionMode,
  ReaderMode,
  ReaderFontFamily,
  ReaderImageMode,
  ComicFitMode,
  ComicLayout,
  ReadingDirection,
  ReaderPreloadIntensity,
  ReaderPageTurnDistance,
  ComicNightFilter,
  OnlineSourceKind,
  ThemeCustomColors,
  ReaderProgress,
  Bookmark,
  Highlight,
  WellnessPreferences,
  OnlineSource,
  ReaderPreferences,
  ReadingSession,
  Collection
};

export type BookRecord = ClientBookRecord;

export interface ZLibStatus {
  loggedIn: boolean;
  email?: string;
  remaining?: number;
  dailyLimit?: number;
}

export interface OnlineSourceTestItem {
  index: number;
  title?: string;
  author?: string;
  coverUrl?: string;
  detailUrl?: string;
  downloadUrl?: string;
  format?: BookFormat;
  sizeLabel?: string;
  ok: boolean;
  reason?: string;
}

export interface OnlineSourceTestReport {
  ok: boolean;
  sourceName: string;
  kind: OnlineSourceKind;
  searchUrl?: string;
  fetched: boolean;
  renderedJs?: boolean;
  itemCount: number;
  items: OnlineSourceTestItem[];
  message?: string;
}

export interface GoalStats {
  todayMinutes: number;
  dailyGoalMinutes: number;
  streak: number;
  goalReachedToday: boolean;
}

export interface TextChapter {
  id: string;
  title: string;
  html: string;
  plainText: string;
  frameHtml?: string;
  layout?: "reflow" | "fixed" | "vertical";
  viewport?: {
    width: number;
    height: number;
  };
  embeddedFonts?: string[];
}

export interface TocItem {
  id: string;
  label: string;
  href?: string;
  children?: TocItem[];
}

export interface ParsedTextDocument {
  kind: "text";
  title: string;
  author?: string;
  coverUrl?: string;
  objectUrls?: string[];
  chapters: TextChapter[];
  toc: TocItem[];
}

export interface OnlineBookResult {
  id: string;
  source: string;
  title: string;
  author?: string;
  language?: string;
  subjects: string[];
  coverUrl?: string;
  downloadUrl: string;
  format?: BookFormat;
  sizeLabel?: string;
  requestHeaders?: Record<string, string>;
  downloads?: number;
}

export interface BookSourcePreset {
  id: string;
  name: string;
  description: string;
  kind: OnlineSourceKind;
  value: string;
  requiresUserUrl: boolean;
}

export interface DailyReadingStat {
  date: string;   // "YYYY-MM-DD"
  minutes: number;
}

export interface ReaderApi {
  importBooks(): Promise<BookRecord[]>;
  searchOnlineBooks(query: string): Promise<OnlineBookResult[]>;
  testOnlineSource(query: string, source: OnlineSource): Promise<OnlineSourceTestReport>;
  importOnlineBook(book: OnlineBookResult): Promise<BookRecord | undefined>;
  openExternalAndAutoImport(book: OnlineBookResult): Promise<BookRecord | undefined>;
  openExternal(url: string): Promise<boolean>;
  listBooks(): Promise<BookRecord[]>;
  openBook(id: string): Promise<BookRecord | undefined>;
  saveProgress(id: string, progress: ReaderProgress): Promise<BookRecord | undefined>;
  saveBookmark(id: string, bookmark: Bookmark): Promise<BookRecord | undefined>;
  updateBookmark(
    bookId: string,
    bookmarkId: string,
    patch: Partial<Pick<Bookmark, "label" | "note" | "progress">>
  ): Promise<BookRecord | undefined>;
  removeBookmarks(bookId: string, bookmarkIds: string[]): Promise<BookRecord | undefined>;
  saveHighlight(bookId: string, highlight: Highlight): Promise<BookRecord | undefined>;
  updateHighlight(bookId: string, highlightId: string, patch: Partial<Pick<Highlight, "color" | "note">>): Promise<BookRecord | undefined>;
  removeHighlights(bookId: string, highlightIds: string[]): Promise<BookRecord | undefined>;
  removeBook(id: string): Promise<BookRecord[]>;
  removeBooks(ids: string[]): Promise<BookRecord[]>;
  importByPaths(paths: string[]): Promise<BookRecord[]>;
  getPathForFile(file: File): string;
  updateBookMeta(id: string, patch: { title?: string; author?: string }): Promise<BookRecord | undefined>;
  saveReadingSession(bookId: string, session: ReadingSession): Promise<BookRecord | undefined>;
  exportData(): Promise<boolean>;
  importData(): Promise<boolean>;
  listCollections(): Promise<Collection[]>;
  saveCollection(collection: Collection): Promise<Collection[]>;
  removeCollection(id: string): Promise<Collection[]>;
  updateBookTags(bookId: string, tags: string[]): Promise<BookRecord | undefined>;
  addBookToCollection(collectionId: string, bookId: string): Promise<Collection[]>;
  removeBookFromCollection(collectionId: string, bookId: string): Promise<Collection[]>;
  getGoalStats(): Promise<GoalStats>;
  getPreferences(): Promise<ReaderPreferences>;
  savePreferences(preferences: Partial<ReaderPreferences>): Promise<ReaderPreferences>;
  hasCover(bookId: string): Promise<boolean>;
  saveCover(bookId: string, bytes: Uint8Array): Promise<boolean>;
  saveFile(content: string, suggestedName: string): Promise<boolean>;
  fetchCoverForBook(bookId: string): Promise<boolean>;
  getSessionsByDate(): Promise<DailyReadingStat[]>;
  zlibStatus(): Promise<ZLibStatus>;
  zlibLogin(): Promise<ZLibStatus>;
  zlibLogout(): Promise<void>;
  zlibFetchAccount(): Promise<ZLibStatus>;
}
