import { ArrowLeft, Bookmark, BookmarkCheck, Keyboard, MoreVertical, PanelLeft, Pause, Play, SlidersHorizontal, Volume2 } from "lucide-react";
import { Suspense, lazy, useCallback, useEffect, useMemo, useRef, useState, type MouseEvent } from "react";
import { AdaptiveGlassCapsule } from "../components/AdaptiveGlassCapsule";
import { LiveStatus } from "../components/LiveStatus";
import { IconButton } from "../components/IconButton";
import { SegmentedControl } from "../components/SegmentedControl";
import { TextInputDialog } from "../components/TextInputDialog";
import { ToastRegion, useToast } from "../components/ToastRegion";
import { createTranslator } from "../i18n";
import { BookmarkManager } from "./BookmarkManager";
import { KeymapHint } from "./KeymapHint";
import { NotesPanel } from "./NotesPanel";
import { ReaderCanvasContainer } from "./ReaderCanvasContainer";
import { ReaderChromeContext, type EdgeLuminanceSample } from "./ReaderChromeContext";
import { ReaderScrubber } from "./ReaderScrubber";
import { ReaderStage } from "./ReaderStage";
import { ReaderErrorBoundary } from "./ReaderErrorBoundary";
import { SearchPanel } from "./SearchPanel";
import { TTSBar } from "./TTSBar";
import { TocTree } from "./TocTree";
import { computeGlassBackingBoost } from "./edgeLuminance";
import { resolveReaderColorScheme, type ResolvedColorScheme } from "./readerGlassTheme";
import { useReaderChrome } from "./useReaderChrome";
import { useSwipeGesture } from "./useSwipeGesture";
import type { AnchorJumpRequest, JumpRequest } from "./types";
import { editableEventTarget, interactiveEventTarget, nowProgress, percentLabel } from "./utils";
import { LoadingState } from "./ReaderState";
import type { BookRecord, Bookmark as BookmarkRecord, GoalStats, Highlight, ParsedTextDocument, ReaderPreferences, ReaderProgress, TocItem } from "../types";
import { useAutoScroll } from "./useAutoScroll";
import { useReadingSession } from "../wellness/useReadingSession";
import { DailySummaryCard } from "../wellness/DailySummaryCard";
import { ExportSheet } from "../export/ExportSheet";
import { exportMarkdown, exportAnkiTsv } from "../export/annotationExporter";
import { readerNotesExportFileName } from "../export/exportFilename";
import { captureRemovedBookmarks } from "./bookmarkUndo";
import { consumeJumpRequest } from "./comicJump";
import { shouldRevealChromeOnFocus } from "./readerChromeA11y";
import { resolveReaderKeyAction } from "./readerKeyboardNavigation";
import {
  flushPendingProgress,
  flushProgressBeforeBack,
  shouldPersistProgress,
  shouldUpdateProgressState
} from "./readerProgressPersistence";
import { shouldPersistReadingSession } from "./readingSessionPersistence";
import { formatChapterEta } from "./chapterEta";
import { shouldRevealChromeFromPointer } from "./readerChromePointer";
import { resolveTurnDistance } from "./pageTurnDistance";

type ReaderPanelTab = "contents" | "bookmarks" | "notes";
const loadSettingsPanel = () => import("../settings/SettingsPanel");
const SettingsPanel = lazy(() =>
  loadSettingsPanel().then((module) => ({ default: module.SettingsPanel }))
);

export function ReaderScreen({
  book,
  preferences,
  t,
  onBack,
  onBookUpdated,
  onPreferencesChange
}: {
  book: BookRecord;
  preferences: ReaderPreferences;
  t: ReturnType<typeof createTranslator>;
  onBack: () => void;
  onBookUpdated: (book: BookRecord) => void;
  onPreferencesChange: (preferences: Partial<ReaderPreferences>) => void;
}) {
  const [progress, setProgress] = useState<ReaderProgress>(
    book.progress ??
      nowProgress({
        kind: book.format === "pdf" || ["cbz", "zip", "cbr", "rar"].includes(book.format) ? "page" : "text",
        current: 0,
        percent: 0
      })
  );
  const [tocOpen, setTocOpen] = useState(false);
  const [panelTab, setPanelTab] = useState<ReaderPanelTab>("contents");
  const [settingsMounted, setSettingsMounted] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [toc, setToc] = useState<TocItem[]>([]);
  const [selectedBookmarks, setSelectedBookmarks] = useState<Set<string>>(new Set());
  const { toast, showToast, dismissToast, pauseToast, resumeToast } = useToast();
  const [jumpRequest, setJumpRequest] = useState<JumpRequest>();
  const [anchorJumpRequest, setAnchorJumpRequest] = useState<AnchorJumpRequest>();
  const [chapterEta, setChapterEta] = useState("");
  const [searchOpen, setSearchOpen] = useState(false);
  const [chapters, setChapters] = useState<ParsedTextDocument["chapters"]>([]);
  const [ttsOpen, setTtsOpen] = useState(false);
  const [ttsText, setTtsText] = useState("");
  const [sessionMinutes, setSessionMinutes] = useState(0);
  const [keymapOpen, setKeymapOpen] = useState(false);
  const [showSummary, setShowSummary] = useState(false);
  const [goalStats, setGoalStats] = useState<GoalStats | null>(null);
  const [exportOpen, setExportOpen] = useState(false);
  const [bookmarkRenameTarget, setBookmarkRenameTarget] = useState<BookmarkRecord | undefined>();
  const [chromePortalTarget, setChromePortalTarget] = useState<HTMLDivElement | null>(null);
  const [edgeLuminance, setEdgeLuminance] = useState<EdgeLuminanceSample>({});
  const [systemPrefersDark, setSystemPrefersDark] = useState<boolean>(() =>
    typeof window !== "undefined" && typeof window.matchMedia === "function"
      ? window.matchMedia("(prefers-color-scheme: dark)").matches
      : false
  );
  const [eveningActive, setEveningActive] = useState<boolean>(() =>
    typeof document !== "undefined" && document.documentElement.dataset.evening === "true"
  );
  const [overflowOpen, setOverflowOpen] = useState(false);
  const shellRef = useRef<HTMLElement | null>(null);
  const overflowRef = useRef<HTMLDivElement | null>(null);
  const sessionStartRef = useRef(Date.now());
  const saveTimer = useRef<number | undefined>(undefined);
  const latestProgressRef = useRef(progress);
  const lastSavedPercentRef = useRef(book.progress?.percent ?? progress.percent);
  const lastRevealRef = useRef<number>(0);
  const readerPanelOpen = tocOpen || settingsOpen || overflowOpen;
  const supportsReadingFocus = ["epub", "txt", "mobi", "azw3"].includes(book.format);
  const isPagedMedia = book.format === "pdf" || ["cbz", "zip", "cbr", "rar"].includes(book.format);

  useEffect(() => {
    if (typeof window === "undefined" || typeof window.matchMedia !== "function") return;
    const mq = window.matchMedia("(prefers-color-scheme: dark)");
    const onChange = () => setSystemPrefersDark(mq.matches);
    onChange();
    mq.addEventListener("change", onChange);
    return () => mq.removeEventListener("change", onChange);
  }, []);

  useEffect(() => {
    if (typeof document === "undefined") return;
    const syncEvening = () => {
      setEveningActive(document.documentElement.dataset.evening === "true");
    };
    syncEvening();
    const observer = new MutationObserver(syncEvening);
    observer.observe(document.documentElement, { attributes: true, attributeFilter: ["data-evening"] });
    return () => observer.disconnect();
  }, [preferences.wellness]);

  const appColorScheme: ResolvedColorScheme =
    preferences.themeMode === "dark"
      ? "dark"
      : preferences.themeMode === "light"
      ? "light"
      : systemPrefersDark
      ? "dark"
      : "light";
  const resolvedColorScheme = resolveReaderColorScheme(preferences.readerColorPreset, appColorScheme);

  const reportEdgeLuminance = useCallback((sample: EdgeLuminanceSample) => {
    setEdgeLuminance((prev) =>
      prev.top === sample.top && prev.bottom === sample.bottom ? prev : sample
    );
  }, []);

  const topBackingBoost = useMemo(
    () => computeGlassBackingBoost(edgeLuminance.top, resolvedColorScheme),
    [edgeLuminance.top, resolvedColorScheme]
  );
  const bottomBackingBoost = useMemo(
    () => computeGlassBackingBoost(edgeLuminance.bottom, resolvedColorScheme),
    [edgeLuminance.bottom, resolvedColorScheme]
  );

  const chromeContextValue = useMemo(
    () => ({
      portalTarget: chromePortalTarget,
      topBackingBoost,
      bottomBackingBoost,
      reportEdgeLuminance
    }),
    [bottomBackingBoost, chromePortalTarget, reportEdgeLuminance, topBackingBoost]
  );

  const { controlsVisible, cursorHidden, revealChrome, hideChrome } = useReaderChrome(readerPanelOpen, preferences.readerChromeDelayMs);

  const { pomodoroAlert, dismissPomodoroAlert } = useReadingSession(preferences.wellness);

  useEffect(() => {
    if (!overflowOpen) {
      return;
    }
    const handlePointerDown = (event: PointerEvent) => {
      if (overflowRef.current && !overflowRef.current.contains(event.target as Node)) {
        setOverflowOpen(false);
      }
    };
    window.addEventListener("pointerdown", handlePointerDown);
    return () => window.removeEventListener("pointerdown", handlePointerDown);
  }, [overflowOpen]);

  const openTts = useCallback(() => {
    const currentChapter = chapters.find((ch) => ch.id === progress.chapterId) ?? chapters[0];
    const text = currentChapter?.plainText ?? "";
    if (text.trim()) {
      setTtsText(text);
      setTtsOpen(true);
    }
  }, [chapters, progress.chapterId]);

  useEffect(() => {
    void window.readerApi.getGoalStats().then(setGoalStats);
  }, []);

  const handleBack = useCallback(async () => {
    const flushOptions = {
      bookId: book.id,
      latestProgress: latestProgressRef.current,
      lastSavedPercent: lastSavedPercentRef.current,
      clearPendingTimer: () => {
        window.clearTimeout(saveTimer.current);
        saveTimer.current = undefined;
      },
      markSavedPercent: (percent: number) => {
        lastSavedPercentRef.current = percent;
      },
      saveProgress: (id: string, next: ReaderProgress) => window.readerApi.saveProgress(id, next)
    };

    const elapsedMins = (Date.now() - sessionStartRef.current) / 60_000;
    const today = new Date().toDateString();
    const lastShown = localStorage.getItem("lastSummaryDate");

    if (
      (preferences.wellness?.showDailySummary ?? true) &&
      elapsedMins >= 5 &&
      lastShown !== today
    ) {
      try {
        await flushPendingProgress(flushOptions);
      } catch {
        // Do not block summary display if saving progress fails.
      }
      localStorage.setItem("lastSummaryDate", today);
      setShowSummary(true);
      return;
    }

    await flushProgressBeforeBack(flushOptions, onBack);
  }, [book.id, onBack, preferences.wellness]);

  const toggleSettings = useCallback(() => {
    if (settingsOpen) {
      setSettingsOpen(false);
      return;
    }

    setSettingsMounted(true);
    void loadSettingsPanel().then(() => {
      requestAnimationFrame(() => setSettingsOpen(true));
    });
  }, [settingsOpen]);

  const saveProgress = useCallback(
    (nextProgress: ReaderProgress) => {
      latestProgressRef.current = nextProgress;
      setProgress((current) => {
        if (!shouldUpdateProgressState(current, nextProgress)) {
          return current;
        }
        return nextProgress;
      });
      window.clearTimeout(saveTimer.current);
      saveTimer.current = window.setTimeout(async () => {
        const pending = latestProgressRef.current;
        if (!shouldPersistProgress(lastSavedPercentRef.current, pending)) {
          return;
        }
        lastSavedPercentRef.current = pending.percent;
        await window.readerApi.saveProgress(book.id, pending);
      }, 520);
    },
    [book.id]
  );

  useEffect(() => {
    latestProgressRef.current = progress;
  }, [progress]);

  useEffect(() => {
    const start = new Date().toISOString();
    const bookId = book.id;
    return () => {
      window.clearTimeout(saveTimer.current);
      const pending = latestProgressRef.current;
      if (shouldPersistProgress(lastSavedPercentRef.current, pending)) {
        void window.readerApi.saveProgress(bookId, pending);
      }
      // 保存本次阅读 session（至少读了 30 秒）
      const end = new Date().toISOString();
      const elapsedMs = Date.now() - sessionStartRef.current;
      if (shouldPersistReadingSession(elapsedMs)) {
        void window.readerApi.saveReadingSession(bookId, {
          bookId,
          start,
          end,
          charsRead: 0
        });
      }
    };
  }, [book.id]);
  const addBookmark = useCallback(async () => {
    const bookmark: BookmarkRecord = {
      id: crypto.randomUUID(),
      label: `${t("progress")} ${percentLabel(progress)}`,
      progress,
      createdAt: new Date().toISOString()
    };

    const updated = await window.readerApi.saveBookmark(book.id, bookmark);
    if (updated) {
      onBookUpdated(updated);
      setPanelTab("bookmarks");
      setTocOpen(true);
      showToast({ message: t("bookmarkAdded") });
    }
  }, [book.id, onBookUpdated, progress, showToast, t]);

  const jumpToBookmark = useCallback((bookmark: BookmarkRecord) => {
    setJumpRequest({ progress: bookmark.progress, token: Date.now() });
    setProgress(bookmark.progress);
    setTocOpen(false);
  }, []);

  const handleJumpHandled = useCallback((token: number) => {
    setJumpRequest((current) => consumeJumpRequest(current, token));
  }, []);

  const jumpToToc = useCallback((targetId: string) => {
    setAnchorJumpRequest({ targetId, token: Date.now() });
    setTocOpen(false);
  }, []);

  const handleScrubberSeek = useCallback((chapterId: string) => {
    setAnchorJumpRequest({ targetId: chapterId, token: Date.now() });
  }, []);

  const renameBookmark = useCallback(
    (bookmark: BookmarkRecord) => {
      setBookmarkRenameTarget(bookmark);
    },
    []
  );

  const saveBookmarkRename = useCallback(
    async (value: string) => {
      const bookmark = bookmarkRenameTarget;
      if (!bookmark) {
        return;
      }

      const label = value.trim();
      if (!label) {
        setBookmarkRenameTarget(undefined);
        return;
      }

      const updated = await window.readerApi.updateBookmark(book.id, bookmark.id, { label });
      if (updated) {
        onBookUpdated(updated);
      }
      setBookmarkRenameTarget(undefined);
    },
    [book.id, bookmarkRenameTarget, onBookUpdated]
  );

  const removeBookmarks = useCallback(
    async (bookmarkIds: string[]) => {
      if (!bookmarkIds.length) {
        return;
      }

      const removed = captureRemovedBookmarks(book.bookmarks, bookmarkIds);
      const updated = await window.readerApi.removeBookmarks(book.id, bookmarkIds);
      if (updated) {
        onBookUpdated(updated);
        setSelectedBookmarks(new Set());
        if (removed.length) {
          showToast({
            message: `已删除 ${removed.length} 个书签`,
            actionLabel: "撤销",
            onAction: () => {
              void (async () => {
                let next = updated;
                for (const bookmark of removed) {
                  const restored = await window.readerApi.saveBookmark(book.id, bookmark);
                  if (restored) {
                    next = restored;
                  }
                }
                onBookUpdated(next);
              })();
            }
          });
        }
      }
    },
    [book.bookmarks, book.id, onBookUpdated, showToast]
  );

  const saveHighlight = useCallback(async (highlight: Highlight) => {
    const updated = await window.readerApi.saveHighlight(book.id, highlight);
    if (updated) onBookUpdated(updated);
  }, [book.id, onBookUpdated]);

  const removeHighlights = useCallback(async (ids: string[]) => {
    const updated = await window.readerApi.removeHighlights(book.id, ids);
    if (updated) onBookUpdated(updated);
  }, [book.id, onBookUpdated]);

  // 阅读统计：每分钟 tick 更新已读时长
  useEffect(() => {
    const id = window.setInterval(() => {
      setSessionMinutes(Math.floor((Date.now() - sessionStartRef.current) / 60000));
    }, 60000);
    return () => window.clearInterval(id);
  }, []);

  const handleChapterInfo = useCallback((charCount: number, chapterPercent: number) => {
    setChapterEta(formatChapterEta(charCount, chapterPercent));
  }, []);

  const findReaderScroller = useCallback((): HTMLElement | undefined => {
    return (
      document.querySelector<HTMLElement>(".text-reader") ??
      document.querySelector<HTMLElement>(".pdf-pages") ??
      document.querySelector<HTMLElement>(".comic-pages") ??
      undefined
    );
  }, []);

  const {
    running: autoScrollRunning,
    toggle: toggleAutoScroll,
    stop: stopAutoScroll
  } = useAutoScroll(findReaderScroller, preferences.autoScrollSpeed ?? 40);
  const pageTurnHandlerRef = useRef<((direction: 1 | -1) => void) | null>(null);

  const registerPageTurn = useCallback((handler: ((direction: 1 | -1) => void) | null) => {
    pageTurnHandlerRef.current = handler;
  }, []);

  useEffect(() => {
    stopAutoScroll();
  }, [book.id, stopAutoScroll]);

  const scrollReaderByKey = useCallback(
    (direction: 1 | -1, repeated: boolean) => {
      const scroller = findReaderScroller();
      if (!scroller) {
        return;
      }

      const isHorizontalPaged = scroller.classList.contains("text-reader") && scroller.classList.contains("paged");
      const isMangaSnapDisabled = scroller.classList.contains("manga-no-snap");
      const isComicSnap = scroller.classList.contains("comic-pages") && scroller.classList.contains("comic-snap");
      const distance =
        isComicSnap || isMangaSnapDisabled
          ? resolveTurnDistance({
              axis: "y",
              viewportWidth: scroller.clientWidth,
              viewportHeight: scroller.clientHeight,
              preference: preferences.pageTurnDistance,
              context: "manga-snap"
            })
          : repeated
          ? 58
          : 108;
      const options: ScrollToOptions = {
        behavior:
          isMangaSnapDisabled || repeated || preferences.reduceMotion || preferences.motion === "reduced"
            ? "auto"
            : "smooth"
      };

      if (isHorizontalPaged) {
        options.left = direction * distance;
      } else {
        options.top = direction * distance;
      }

      scroller.scrollBy(options);

      if (direction > 0) {
        hideChrome();
      } else {
        revealChrome();
      }
    },
    [findReaderScroller, hideChrome, preferences.motion, preferences.pageTurnDistance, preferences.reduceMotion, revealChrome]
  );

  const handleStageClick = useCallback(
    (e: MouseEvent<HTMLElement>) => {
      // Ignore clicks inside floating chrome, TOC panel, settings panel, or bottom overlay stack
      if (
        (e.target as HTMLElement).closest(
          ".reader-toolbar, .reader-bottom-rail, .toc-panel, .settings-panel, .comic-scrubber, .reader-scrubber, .media-controls, .reader-toast, .keymap-hint, .pomodoro-alert, .reader-bottom-stack"
        )
      ) {
        return;
      }
      // If a panel is open, any click just reveals chrome (hides nothing)
      if (readerPanelOpen) {
        revealChrome();
        return;
      }
      // Ignore if user was drag-selecting text
      if ((window.getSelection()?.toString().length ?? 0) > 0) {
        return;
      }
      const x = e.clientX;
      const w = e.currentTarget.clientWidth;
      const zone = x / w;

      if ((preferences.tapToTurn ?? true) && zone < 0.25) {
        scrollReaderByKey(-1, false);
      } else if ((preferences.tapToTurn ?? true) && zone > 0.75) {
        scrollReaderByKey(1, false);
      } else {
        if (controlsVisible) {
          hideChrome();
        } else {
          revealChrome();
        }
      }
    },
    [controlsVisible, hideChrome, preferences.tapToTurn, readerPanelOpen, revealChrome, scrollReaderByKey]
  );

  const handleToolbarFocus = useCallback(() => {
    if (shouldRevealChromeOnFocus(controlsVisible, readerPanelOpen)) {
      revealChrome();
    }
  }, [controlsVisible, readerPanelOpen, revealChrome]);

  useEffect(() => {
    let lastTarget: HTMLElement | undefined;
    let lastTop = 0;
    let lastLeft = 0;

    const handleReaderScroll = (event: Event) => {
      const target = event.target;
      if (!(target instanceof HTMLElement)) {
        return;
      }

      const isReaderScroller =
        target.classList.contains("text-reader") ||
        target.classList.contains("pdf-pages") ||
        target.classList.contains("comic-pages");

      if (!isReaderScroller) {
        return;
      }

      if (target !== lastTarget) {
        lastTarget = target;
        lastTop = target.scrollTop;
        lastLeft = target.scrollLeft;
        return;
      }

      const isHorizontalPaged = target.classList.contains("text-reader") && target.classList.contains("paged");
      const current = isHorizontalPaged ? target.scrollLeft : target.scrollTop;
      const previous = isHorizontalPaged ? lastLeft : lastTop;
      const delta = current - previous;

      lastTop = target.scrollTop;
      lastLeft = target.scrollLeft;

      if (delta > 10) {
        hideChrome();
      } else if (delta < -14) {
        revealChrome();
      }
    };

    window.addEventListener("scroll", handleReaderScroll, true);

    return () => window.removeEventListener("scroll", handleReaderScroll, true);
  }, [hideChrome, revealChrome]);

  const handleKeyDown = useCallback((event: KeyboardEvent) => {
    if (event.defaultPrevented || editableEventTarget(event.target)) {
      return;
    }

    // Ctrl/Cmd+F — 打开全书搜索
    if ((event.ctrlKey || event.metaKey) && event.key === "f") {
      event.preventDefault();
      setSearchOpen(true);
      return;
    }

    if (event.key === "Escape") {
      setTocOpen(false);
      setSettingsOpen(false);
      setSearchOpen(false);
      setKeymapOpen(false);
      setOverflowOpen(false);
      return;
    }

    if (event.altKey || event.ctrlKey || event.metaKey) {
      return;
    }

    if (interactiveEventTarget(event.target)) {
      return;
    }

    const singleKeyEnabled = preferences.singleKeyShortcuts ?? true;

    if (singleKeyEnabled) {
      if (event.key === " ") {
        event.preventDefault();
        toggleAutoScroll();
        return;
      }
      if (event.key === ",") {
        event.preventDefault();
        onPreferencesChange({ autoScrollSpeed: Math.max(10, (preferences.autoScrollSpeed ?? 40) - 10) });
        return;
      }
      if (event.key === ".") {
        event.preventDefault();
        onPreferencesChange({ autoScrollSpeed: Math.min(200, (preferences.autoScrollSpeed ?? 40) + 10) });
        return;
      }
      if (event.key === "?" || (event.shiftKey && event.key === "/")) {
        event.preventDefault();
        setKeymapOpen((v) => !v);
        revealChrome();
        return;
      }
      if (event.key === "i" || event.key === "I") {
        event.preventDefault();
        onPreferencesChange({ immersive: !preferences.immersive });
        return;
      }
      if (event.key === "[") {
        event.preventDefault();
        onPreferencesChange({ brightness: Math.max(0.4, +(preferences.brightness - 0.05).toFixed(2)) });
        revealChrome();
        return;
      }
      if (event.key === "]") {
        event.preventDefault();
        onPreferencesChange({ brightness: Math.min(1, +(preferences.brightness + 0.05).toFixed(2)) });
        revealChrome();
        return;
      }
    }

    const scroller = findReaderScroller();
    const isPagedText = Boolean(
      scroller && scroller.classList.contains("text-reader") && scroller.classList.contains("paged")
    );
    const keyAction = resolveReaderKeyAction(event.key, preferences.readingDirection, { isPagedText });
    if (keyAction) {
      event.preventDefault();
      if (keyAction.kind === "page" && pageTurnHandlerRef.current) {
        pageTurnHandlerRef.current(keyAction.direction);
      } else {
        scrollReaderByKey(keyAction.direction, event.repeat);
      }
      return;
    }

    revealChrome();
  }, [findReaderScroller, onPreferencesChange, preferences.autoScrollSpeed, preferences.brightness, preferences.immersive, preferences.readingDirection, preferences.singleKeyShortcuts, revealChrome, scrollReaderByKey, toggleAutoScroll]);

  useEffect(() => {
    window.addEventListener("keydown", handleKeyDown);

    return () => window.removeEventListener("keydown", handleKeyDown);
  }, [handleKeyDown]);

  const swipeRtl = preferences.readingDirection === "rtl";
  useSwipeGesture(shellRef, {
    enabled: (preferences.tapToTurn ?? true) && !readerPanelOpen,
    onSwipeLeft: () => scrollReaderByKey(swipeRtl ? -1 : 1, false),
    onSwipeRight: () => scrollReaderByKey(swipeRtl ? 1 : -1, false)
  });

  return (
    <ReaderChromeContext.Provider value={chromeContextValue}>
      <main
        ref={shellRef}
        className={`reader-shell ${controlsVisible || readerPanelOpen ? "controls-visible" : "controls-hidden"}${cursorHidden ? " cursor-hidden" : ""}${preferences.immersive ? " immersive" : ""}`}
        data-color-preset={preferences.readerColorPreset === "default" ? undefined : preferences.readerColorPreset}
        data-color-scheme={resolvedColorScheme}
        data-page-margin={preferences.pageMargin === "normal" ? undefined : preferences.pageMargin}
        style={{ colorScheme: resolvedColorScheme }}
        onPointerMove={(event) => {
          const now = Date.now();
          if (
            shouldRevealChromeFromPointer(
              event.clientY,
              lastRevealRef.current,
              now,
              undefined,
              undefined,
              shellRef.current?.clientHeight
            )
          ) {
            lastRevealRef.current = now;
            revealChrome();
          }
        }}
        onClick={handleStageClick}
      >
        <section className={`reader-workspace ${tocOpen ? "toc-open" : ""}${readerPanelOpen ? " reader-panel-open" : ""}`}>
          <aside id="reader-toc-panel" className="toc-panel" aria-hidden={!tocOpen}>
            <SegmentedControl
              value={panelTab}
              ariaLabel={`${t("contents")} / ${t("bookmarks")} / ${t("notes")}`}
              options={[
                ["contents", t("contents")],
                ["bookmarks", t("bookmarks")],
                ["notes", "笔记"]
              ]}
              onChange={(value) => setPanelTab(value as ReaderPanelTab)}
            />
            {panelTab === "contents" ? (
              <div className="toc-section">
                <h2>{t("contents")}</h2>
                {toc.length ? (
                  <TocTree items={toc.slice(0, 120)} onJump={jumpToToc} />
                ) : (
                  <p>{t("noBookmarks")}</p>
                )}
              </div>
            ) : panelTab === "notes" ? (
              <div className="toc-section">
                <h2>笔记</h2>
                <button className="soft-button pressable" style={{ alignSelf: "flex-start", marginBottom: 8 }} onClick={() => setExportOpen(true)}>
                  导出笔记
                </button>
                <NotesPanel
                  highlights={book.highlights ?? []}
                  t={t}
                  onRemove={removeHighlights}
                />
              </div>
            ) : (
              <BookmarkManager
                book={book}
                selected={selectedBookmarks}
                t={t}
                onSelectChange={setSelectedBookmarks}
                onJump={jumpToBookmark}
                onRename={renameBookmark}
                onRemove={removeBookmarks}
              />
            )}
          </aside>

          <ReaderCanvasContainer
            brightness={preferences.brightness}
            eveningWarmth={eveningActive}
            comicNightFilter={preferences.comicNightFilter ?? "off"}
            isPagedMedia={isPagedMedia}
            colorScheme={resolvedColorScheme}
          >
            <ReaderErrorBoundary resetKey={`${book.id}:${book.fileUrl}`} t={t} onBack={onBack}>
              <ReaderStage
                book={book}
                preferences={preferences}
                t={t}
                jumpRequest={jumpRequest}
                onJumpHandled={handleJumpHandled}
                anchorJumpRequest={anchorJumpRequest}
                onProgress={saveProgress}
                onToc={setToc}
                onChapterInfo={handleChapterInfo}
                onChapters={setChapters}
                highlights={book.highlights}
                onHighlightSave={saveHighlight}
                onHighlightRemove={removeHighlights}
                onRegisterPageTurn={registerPageTurn}
                onRevealChrome={revealChrome}
              />
            </ReaderErrorBoundary>
          </ReaderCanvasContainer>
        </section>

        <div className="reader-chrome-layer" data-color-scheme={resolvedColorScheme}>
          <AdaptiveGlassCapsule
            as="header"
            variant="toolbar"
            backingBoost={topBackingBoost}
            className="reader-toolbar"
            aria-label="阅读工具栏"
            inert={Boolean(preferences.immersive)}
            onFocusCapture={handleToolbarFocus}
          >
            <button className="soft-button pressable reader-back-btn" onClick={() => void handleBack()}>
              <ArrowLeft size={18} />
              <span>{t("back")}</span>
            </button>
            <IconButton
              className="icon-button pressable"
              onClick={() => setTocOpen((value) => !value)}
              label={t("contents")}
              expanded={tocOpen}
              controls="reader-toc-panel"
            >
              <PanelLeft size={18} />
            </IconButton>
            <div className="reader-title">
              <span className="format-chip">{book.format.toUpperCase()}</span>
              <strong>{book.title}</strong>
            </div>
            <div className="reader-progress" aria-label={t("progress")}>
              <i style={{ scale: `${Math.max(0.03, progress.percent)} 1` }} />
              <span>{percentLabel(progress)}</span>
            </div>
            {chapters.length > 1 && progress.chapterId ? (() => {
              const idx = chapters.findIndex((ch) => ch.id === progress.chapterId);
              return idx >= 0 ? (
                <span className="reader-chapter-pos" title={t("chapterOf")}>
                  {idx + 1} / {chapters.length}
                </span>
              ) : null;
            })() : null}
            {chapterEta ? <span className="reader-chapter-eta">{chapterEta}</span> : null}
            {sessionMinutes >= 1 && (
              <span className="reader-session-time">已读 {sessionMinutes} 分</span>
            )}
            <div className="reader-toolbar-secondary">
              <IconButton
                className="icon-button pressable"
                onClick={openTts}
                label={t("readAloud")}
                expanded={ttsOpen}
              >
                <Volume2 size={18} />
              </IconButton>
              <IconButton
                className="icon-button pressable"
                data-auto-scroll-control="true"
                onClick={toggleAutoScroll}
                label={autoScrollRunning ? t("pauseAutoScroll") : t("autoScroll")}
                title={autoScrollRunning ? `${t("pauseAutoScroll")} (Space)` : `${t("autoScroll")} (Space)`}
                pressed={autoScrollRunning}
              >
                {autoScrollRunning ? <Pause size={18} /> : <Play size={18} />}
              </IconButton>
              <IconButton
                className={`icon-button pressable${preferences.readingFocus ? " active" : ""}`}
                onClick={() => onPreferencesChange({ readingFocus: !preferences.readingFocus })}
                label={t("readingFocus")}
                pressed={preferences.readingFocus}
                disabled={!supportsReadingFocus}
              >
                <span className="reader-focus-icon">◎</span>
              </IconButton>
              <IconButton
                className="icon-button pressable"
                onClick={() => setKeymapOpen((v) => !v)}
                label={t("keyboardShortcuts")}
                title={`${t("keyboardShortcuts")} (?)`}
                expanded={keymapOpen}
              >
                <span style={{ fontWeight: 900, fontSize: 14, lineHeight: 1 }}>?</span>
              </IconButton>
            </div>
            <IconButton className="icon-button pressable bookmark-pop" onClick={addBookmark} label={t("addBookmark")}>
              {book.bookmarks.length ? <BookmarkCheck size={18} /> : <Bookmark size={18} />}
            </IconButton>
            <IconButton
              className="icon-button pressable"
              onPointerEnter={() => void loadSettingsPanel()}
              onFocus={() => void loadSettingsPanel()}
              onClick={() => {
                setOverflowOpen(false);
                toggleSettings();
              }}
              label={t("settings")}
              expanded={settingsOpen}
              controls={settingsMounted ? "settings-panel" : undefined}
            >
              <SlidersHorizontal size={18} />
            </IconButton>
            <div className="reader-toolbar-overflow" ref={overflowRef}>
              <button
                type="button"
                className={`soft-button pressable toolbar-overflow-btn${overflowOpen ? " active" : ""}`}
                aria-haspopup="menu"
                aria-expanded={overflowOpen}
                aria-label={t("moreActions")}
                title={t("moreActions")}
                onClick={() => setOverflowOpen((open) => !open)}
              >
                <MoreVertical size={18} />
                <span className="toolbar-overflow-label">{t("moreActions")}</span>
              </button>
              {overflowOpen ? (
                <AdaptiveGlassCapsule variant="popover" className="toolbar-overflow-menu" role="menu" aria-label={t("moreActions")}>
                  <button
                    type="button"
                    className="toolbar-overflow-item"
                    role="menuitem"
                    onClick={() => {
                      setOverflowOpen(false);
                      openTts();
                    }}
                  >
                    <Volume2 size={16} />
                    <span>{t("readAloud")}</span>
                  </button>
                  <button
                    type="button"
                    className={`toolbar-overflow-item${autoScrollRunning ? " active" : ""}`}
                    data-auto-scroll-control="true"
                    role="menuitem"
                    onClick={() => {
                      setOverflowOpen(false);
                      toggleAutoScroll();
                    }}
                  >
                    {autoScrollRunning ? <Pause size={16} /> : <Play size={16} />}
                    <span>{autoScrollRunning ? t("pauseAutoScroll") : t("autoScroll")}</span>
                  </button>
                  <button
                    type="button"
                    className={`toolbar-overflow-item${preferences.readingFocus ? " active" : ""}`}
                    role="menuitem"
                    disabled={!supportsReadingFocus}
                    onClick={() => {
                      setOverflowOpen(false);
                      onPreferencesChange({ readingFocus: !preferences.readingFocus });
                    }}
                  >
                    <span className="reader-focus-icon toolbar-overflow-focus-icon" aria-hidden="true">◎</span>
                    <span>{t("readingFocus")}</span>
                  </button>
                  <div className="toolbar-overflow-divider" role="separator" />
                  <button
                    type="button"
                    className="toolbar-overflow-item"
                    role="menuitem"
                    onClick={() => {
                      setOverflowOpen(false);
                      setKeymapOpen((v) => !v);
                    }}
                  >
                    <Keyboard size={16} />
                    <span>{t("keyboardShortcuts")}</span>
                  </button>
                </AdaptiveGlassCapsule>
              ) : null}
            </div>
          </AdaptiveGlassCapsule>

          {keymapOpen && (
            <KeymapHint
              onClose={() => setKeymapOpen(false)}
              singleKeyShortcuts={preferences.singleKeyShortcuts ?? true}
              onToggleSingleKeyShortcuts={(singleKeyShortcuts) => onPreferencesChange({ singleKeyShortcuts })}
            />
          )}

          <div ref={setChromePortalTarget} className="reader-chrome-portal-slot" />

          <div className="reader-bottom-stack">
            <LiveStatus as="div" variant="alert" className="pomodoro-alert">
              {pomodoroAlert ? (
                <>
                  <span>已阅读 {preferences.wellness?.pomodoroMinutes ?? 25} 分钟，去休息一下吧 ☕</span>
                  <IconButton className="icon-button pressable" onClick={dismissPomodoroAlert} label={t("close")}>
                    ×
                  </IconButton>
                </>
              ) : null}
            </LiveStatus>

            <ToastRegion
              toast={toast}
              onDismiss={dismissToast}
              onPause={pauseToast}
              onResume={resumeToast}
            />

            {ttsOpen && (
              <TTSBar
                text={ttsText}
                t={t}
                onClose={() => setTtsOpen(false)}
              />
            )}
          </div>

          {chapters.length > 1 && progress.kind !== "page" && (
            <ReaderScrubber
              progress={progress}
              chapters={chapters}
              toc={toc}
              onSeekChapter={handleScrubberSeek}
              reduceMotion={preferences.reduceMotion || preferences.motion === "reduced"}
              onFocusCapture={handleToolbarFocus}
            />
          )}

          <SearchPanel
            chapters={chapters}
            open={searchOpen}
            onClose={() => setSearchOpen(false)}
            onJump={(chapterId) => {
              setAnchorJumpRequest({ targetId: chapterId, token: Date.now() });
            }}
          />

          {settingsMounted ? (
            <Suspense fallback={<LoadingState label={t("loading")} />}>
              <SettingsPanel
                open={settingsOpen}
                preferences={preferences}
                t={t}
                onClose={() => setSettingsOpen(false)}
                onChange={onPreferencesChange}
              />
            </Suspense>
          ) : null}

          {showSummary && (
            <DailySummaryCard
              book={book}
              sessionMinutes={sessionMinutes}
              goalStats={goalStats}
              onClose={() => { setShowSummary(false); onBack(); }}
            />
          )}

          {exportOpen && (
            <ExportSheet
              bookTitle={book.title}
              onExport={async (format) => {
                const content = format === "markdown"
                  ? exportMarkdown(book)
                  : exportAnkiTsv(book);
                const fileName = readerNotesExportFileName(book.title, format);
                try {
                  await window.readerApi.saveFile(content, fileName);
                } catch {
                  // save dialog cancelled or write error — just close the sheet
                }
                setExportOpen(false);
              }}
              onClose={() => setExportOpen(false)}
            />
          )}

          {bookmarkRenameTarget ? (
            <TextInputDialog
              title={t("rename")}
              initialValue={bookmarkRenameTarget.label}
              confirmLabel={t("saveChanges")}
              cancelLabel={t("cancel")}
              onConfirm={saveBookmarkRename}
              onCancel={() => setBookmarkRenameTarget(undefined)}
            />
          ) : null}
        </div>
      </main>
    </ReaderChromeContext.Provider>
  );
}

