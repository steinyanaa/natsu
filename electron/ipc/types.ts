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
  BookRecordBase,
  StoredBookRecord,
  ClientBookRecord,
  BackupBookRecord,
  LibraryBackupPayload
} from "../shared/schema.js";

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
  Collection,
  BookRecordBase,
  StoredBookRecord,
  ClientBookRecord,
  BackupBookRecord,
  LibraryBackupPayload
};

export type BookRecord = StoredBookRecord;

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
  kind: OnlineSource["kind"];
  searchUrl?: string;
  fetched: boolean;
  renderedJs?: boolean;
  itemCount: number;
  items: OnlineSourceTestItem[];
  message?: string;
}

export interface JsonSourceMappings {
  id?: string;
  title?: string;
  author?: string;
  language?: string;
  subjects?: string;
  coverUrl?: string;
  downloadUrl?: string;
  format?: string;
  sizeLabel?: string;
  size?: string;
  source?: string;
}

export interface JsonSourceConfig {
  adapter: "json";
  searchUrl: string;
  resultPath?: string;
  sourceName?: string;
  headers?: Record<string, string>;
  mappings?: JsonSourceMappings;
}

export interface HtmlSourceConfig {
  adapter: "html";
  searchUrl: string;
  baseUrl?: string;
  sourceName?: string;
  headers?: Record<string, string>;
  itemSelector?: string;
  titleSelector?: string;
  authorSelector?: string;
  coverSelector?: string;
  coverAttr?: string;
  downloadSelector?: string;
  downloadAttr?: string;
  downloadHeaders?: Record<string, string>;
  detailLinkSelector?: string;
  detailLinkAttr?: string;
  format?: BookFormat;
  // When the download URL has no extension (e.g. z-library /dl/abc), read
  // the file format from this attribute on the item element instead.
  formatAttr?: string;
  maxDetailPages?: number;
  delay?: number;
  renderJs?: boolean;
  waitForSelector?: string;
  autoScroll?: boolean;
  timeout?: number;
}

export interface ZLibStatus {
  loggedIn: boolean;
  email?: string;
  remaining?: number;
  dailyLimit?: number;
}

export interface ZlibCache {
  email?: string;
  remaining?: number;
  dailyLimit?: number;
  cachedAt: number;
}

export interface StoreShape {
  books: BookRecord[];
  preferences: ReaderPreferences;
  collections: Collection[];
  zlibCache?: ZlibCache;
}
