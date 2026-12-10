export type BookFormat =
  | "epub"
  | "txt"
  | "mobi"
  | "azw3"
  | "pdf"
  | "cbz"
  | "zip"
  | "cbr"
  | "rar";

export type ThemeName = "ramune" | "seaside" | "natsumatsuri" | "google-night";
export type ThemeMode = "system" | "light" | "dark";
export type ThemeSource = "preset" | "seed" | "custom";
export type LanguageCode = "zh-CN" | "ja-JP" | "en-US";
export type MotionMode = "full" | "gentle" | "reduced";
export type ReaderMode = "scroll" | "paged";
export type ReaderFontFamily =
  | "serif-cn"
  | "anthropic-sans"
  | "sans"
  | "kai"
  | "jp-serif"
  | "serif-en"
  | "custom";
export type ReaderImageMode = "manual" | "fit-screen";
export type ComicFitMode = "width" | "height" | "page" | "original" | "manual";
export type ComicLayout = "single" | "double" | "webtoon";
export type ReadingDirection = "ltr" | "rtl";
export type ReaderPreloadIntensity = "low" | "balanced" | "high";
export type ReaderPageTurnDistance = "compact" | "normal" | "full";
export type ComicNightFilter = "off" | "sepia" | "dim" | "invert";
export type OnlineSourceKind = "gutenberg" | "url" | "json" | "html" | "rss";

export interface ThemeCustomColors {
  primary: string;
  secondary: string;
  tertiary: string;
  surface: string;
}

export interface ReaderProgress {
  kind: "text" | "page" | "epub";
  current: number;
  total?: number;
  percent: number;
  label?: string;
  cfi?: string;
  chapterId?: string;
  chapterOffset?: number;
  pageIndex?: number;
  pageOffset?: number;
  updatedAt: string;
}

export interface Bookmark {
  id: string;
  label: string;
  progress: ReaderProgress;
  createdAt: string;
  note?: string;
}

export interface Highlight {
  id: string;
  chapterId: string;
  selectedText: string;
  contextBefore: string;
  contextAfter: string;
  color: "yellow" | "green" | "blue" | "pink";
  note?: string;
  createdAt: string;
}

export interface WellnessPreferences {
  pomodoroEnabled: boolean;
  pomodoroMinutes: number;
  eveningModeEnabled: boolean;
  eveningModeStart: string;
  eveningModeEnd: string;
  showDailySummary: boolean;
}

export interface OnlineSource {
  id: string;
  name: string;
  enabled: boolean;
  kind: OnlineSourceKind;
  value: string;
}

export interface ReaderPreferences {
  theme: ThemeName;
  themeMode: ThemeMode;
  themeSource: ThemeSource;
  themeSeedColor: string;
  customColors: ThemeCustomColors;
  language: LanguageCode;
  motion: MotionMode;
  readerMode: ReaderMode;
  fontSize: number;
  lineHeight: number;
  columnWidth: number;
  fontFamily: ReaderFontFamily;
  customFontStack: string;
  imageScale: number;
  imageMode: ReaderImageMode;
  autoAlign: boolean;
  reduceMotion: boolean;
  onlineSources: OnlineSource[];
  pageTurnStyle: "slide" | "fade" | "none" | "curl";
  spread: "auto" | "single" | "double";
  tapToTurn: boolean;
  readerColorPreset: "default" | "paper" | "quiet" | "gray" | "night";
  brightness: number;
  pageMargin: "narrow" | "normal" | "wide";
  justify: boolean;
  hyphenate: boolean;
  dropCap: boolean;
  readingFocus: boolean;
  comicFit: ComicFitMode;
  comicLayout: ComicLayout;
  readingDirection: ReadingDirection;
  comicCoverSolo: boolean;
  mangaSnapToPage: boolean;
  preloadIntensity?: ReaderPreloadIntensity;
  pageTurnDistance?: ReaderPageTurnDistance;
  readerChromeDelayMs?: number;
  /** Night-reading filter for comic/PDF pages. Undefined = off. */
  comicNightFilter?: ComicNightFilter;
  immersive: boolean;
  singleKeyShortcuts: boolean;
  preferencesVersion: number;
  dailyGoalMinutes: number;
  dictionaryEnabled: boolean;
  autoScrollSpeed: number;
  coverTheme: boolean;
  wellness: WellnessPreferences;
}

export interface ReadingSession {
  bookId: string;
  start: string;
  end: string;
  charsRead: number;
}

export interface Collection {
  id: string;
  name: string;
  bookIds: string[];
  color?: string;
  createdAt: string;
}

export interface BookRecordBase {
  id: string;
  hash: string;
  title: string;
  author?: string;
  format: BookFormat;
  fileName: string;
  size: number;
  importedAt: string;
  lastOpenedAt?: string;
  progress?: ReaderProgress;
  bookmarks: Bookmark[];
  highlights: Highlight[];
  preferences?: Partial<ReaderPreferences>;
  coverSeed: number;
  readingSessions?: ReadingSession[];
  tags?: string[];
}

export interface StoredBookRecord extends BookRecordBase {
  filePath: string;
}

export interface ClientBookRecord extends BookRecordBase {
  fileUrl: string;
}

export type BackupBookRecord = BookRecordBase;

export interface LibraryBackupPayload {
  version: number;
  books: BackupBookRecord[];
  preferences?: Partial<ReaderPreferences>;
  collections?: Collection[];
}
