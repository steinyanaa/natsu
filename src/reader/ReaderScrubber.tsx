import type * as React from "react";
import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import type { ReaderProgress, TextChapter, TocItem } from "../types";
import { readerScrubberA11y, scrubberKeyNextIndex } from "./scrubberA11y";
import { clampScrubberTooltipLeft } from "./selectionMenuState";

interface ReaderScrubberProps {
  progress: ReaderProgress;
  chapters: TextChapter[];
  toc: TocItem[];
  onSeekChapter: (chapterId: string) => void;
  reduceMotion: boolean;
  brightness?: number;
  brightnessLabel?: string;
  onFocusCapture?: React.FocusEventHandler<HTMLDivElement>;
}

function flattenToc(items: TocItem[]): TocItem[] {
  const result: TocItem[] = [];
  for (const item of items) {
    result.push(item);
    if (item.children?.length) {
      result.push(...flattenToc(item.children));
    }
  }
  return result;
}

function getChapterLabel(chapter: TextChapter, flatToc: TocItem[]): string {
  const tocItem = flatToc.find((t) => t.id === chapter.id);
  return tocItem?.label || chapter.title || chapter.id;
}

function percentToChapterIndex(percent: number, count: number): number {
  if (count <= 0) return 0;
  const idx = Math.round(percent * (count - 1));
  return Math.max(0, Math.min(count - 1, idx));
}

function chapterIndexToPercent(index: number, count: number): number {
  if (count <= 1) return 0;
  return index / (count - 1);
}

export function ReaderScrubber({
  progress,
  chapters,
  toc,
  onSeekChapter,
  reduceMotion,
  brightness = 1,
  brightnessLabel = "Brightness",
  onFocusCapture
}: ReaderScrubberProps) {
  const trackRef = useRef<HTMLDivElement>(null);
  const tooltipRef = useRef<HTMLDivElement>(null);
  const [dragging, setDragging] = useState(false);
  const [dragPercent, setDragPercent] = useState(0);
  const [hoverDotIndex, setHoverDotIndex] = useState<number | undefined>();
  const [tooltip, setTooltip] = useState<{ label: string; x: number } | undefined>();
  const [tooltipWidth, setTooltipWidth] = useState(0);
  const dragStartPercentRef = useRef(0);
  const isDraggingRef = useRef(false);

  const flatToc = flattenToc(toc);

  // Current progress percent (0-1)
  const currentPercent = Math.max(0, Math.min(1, progress.percent));

  // Displayed percent: during drag, show drag position; otherwise real progress
  const displayPercent = dragging ? dragPercent : currentPercent;

  const getTrackPercent = useCallback((clientX: number): number => {
    const track = trackRef.current;
    if (!track) return 0;
    const rect = track.getBoundingClientRect();
    const raw = (clientX - rect.left) / rect.width;
    return Math.max(0, Math.min(1, raw));
  }, []);

  const handlePointerDown = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      e.preventDefault();
      e.currentTarget.setPointerCapture(e.pointerId);
      const pct = getTrackPercent(e.clientX);
      isDraggingRef.current = true;
      dragStartPercentRef.current = currentPercent;
      setDragging(true);
      setDragPercent(pct);

      const chIdx = percentToChapterIndex(pct, chapters.length);
      const label = getChapterLabel(chapters[chIdx], flatToc);
      const track = trackRef.current;
      if (track) {
        const rect = track.getBoundingClientRect();
        const xPos = (e.clientX - rect.left) / rect.width;
        setTooltip({ label: `${label} · ${Math.round(pct * 100)}%`, x: xPos });
      }
    },
    [chapters, currentPercent, flatToc, getTrackPercent]
  );

  const handlePointerMove = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const pct = getTrackPercent(e.clientX);
      if (!isDraggingRef.current) {
        const nearestIdx = percentToChapterIndex(pct, chapters.length);
        const dotPct = chapterIndexToPercent(nearestIdx, chapters.length);
        setHoverDotIndex(Math.abs(pct - dotPct) <= 0.04 ? nearestIdx : undefined);
        return;
      }
      setDragPercent(pct);

      const chIdx = percentToChapterIndex(pct, chapters.length);
      const label = getChapterLabel(chapters[chIdx], flatToc);
      const track = trackRef.current;
      if (track) {
        const rect = track.getBoundingClientRect();
        const xPos = (e.clientX - rect.left) / rect.width;
        setTooltip({ label: `${label} · ${Math.round(pct * 100)}%`, x: xPos });
      }
    },
    [chapters, flatToc, getTrackPercent]
  );

  const handlePointerUp = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      if (!isDraggingRef.current) return;
      isDraggingRef.current = false;
      setDragging(false);
      setTooltip(undefined);

      const pct = getTrackPercent(e.clientX);
      const chIdx = percentToChapterIndex(pct, chapters.length);
      if (chapters[chIdx]) {
        onSeekChapter(chapters[chIdx].id);
      }
    },
    [chapters, getTrackPercent, onSeekChapter]
  );

  // ESC cancels drag
  useEffect(() => {
    const handleKeyUp = (e: KeyboardEvent) => {
      if (e.key === "Escape" && isDraggingRef.current) {
        isDraggingRef.current = false;
        setDragging(false);
        setTooltip(undefined);
        setDragPercent(dragStartPercentRef.current);
      }
    };
    window.addEventListener("keyup", handleKeyUp);
    return () => window.removeEventListener("keyup", handleKeyUp);
  }, []);

  // Keyboard navigation when the track is focused
  const handleKeyDown = useCallback(
    (e: React.KeyboardEvent<HTMLDivElement>) => {
      const currentChIdx = chapters.findIndex((ch) => ch.id === progress.chapterId);
      const baseIdx = currentChIdx >= 0 ? currentChIdx : percentToChapterIndex(currentPercent, chapters.length);

      const nextIdx = scrubberKeyNextIndex(baseIdx, chapters.length, e.key);
      if (nextIdx === null) {
        return;
      }

      e.preventDefault();
      e.stopPropagation();
      if (chapters[nextIdx]) {
        onSeekChapter(chapters[nextIdx].id);
      }
    },
    [chapters, currentPercent, onSeekChapter, progress.chapterId]
  );

  const activeTooltip = tooltip
    ? { label: tooltip.label, ratio: tooltip.x }
    : hoverDotIndex !== undefined && !dragging && chapters[hoverDotIndex]
      ? {
          label: getChapterLabel(chapters[hoverDotIndex], flatToc),
          ratio: chapterIndexToPercent(hoverDotIndex, chapters.length)
        }
      : undefined;

  useLayoutEffect(() => {
    const el = tooltipRef.current;
    if (!el || !activeTooltip) {
      return;
    }
    const nextWidth = el.offsetWidth;
    if (nextWidth > 0 && nextWidth !== tooltipWidth) {
      setTooltipWidth(nextWidth);
    }
  }, [activeTooltip?.label, tooltipWidth]);

  // Do not render for single-chapter books or page-based readers
  if (chapters.length <= 1 || progress.kind === "page") {
    return null;
  }

  const fillPercent = displayPercent * 100;
  const trackWidth = trackRef.current?.clientWidth ?? 0;
  const tooltipLeftStyle = activeTooltip
    ? trackWidth > 0
      ? `${clampScrubberTooltipLeft(
          activeTooltip.ratio,
          trackWidth,
          tooltipWidth || Math.min(trackWidth, Math.max(80, activeTooltip.label.length * 10 + 24))
        )}px`
      : `${Math.max(0, Math.min(1, activeTooltip.ratio)) * 100}%`
    : undefined;
  const currentChIdx = chapters.findIndex((ch) => ch.id === progress.chapterId);
  const activeChIdx = currentChIdx >= 0 ? currentChIdx : percentToChapterIndex(currentPercent, chapters.length);
  const activeChLabel = chapters[activeChIdx] ? getChapterLabel(chapters[activeChIdx], flatToc) : undefined;
  const sliderA11y = readerScrubberA11y(activeChIdx, chapters.length, currentPercent, activeChLabel);
  const brightnessPercent = Math.round(Math.max(0.4, Math.min(1, brightness)) * 100);

  return (
    <footer className="reader-scrubber reader-bottom-rail" onFocusCapture={onFocusCapture}>
      <div className="reader-bottom-rail-track-wrap">
        <div
          ref={trackRef}
          className="reader-scrubber-track"
          {...sliderA11y}
          onKeyDown={handleKeyDown}
          onPointerDown={handlePointerDown}
          onPointerMove={handlePointerMove}
          onPointerUp={handlePointerUp}
          onPointerLeave={() => {
            if (!isDraggingRef.current) {
              setHoverDotIndex(undefined);
            }
          }}
          onPointerCancel={() => {
            isDraggingRef.current = false;
            setDragging(false);
            setTooltip(undefined);
          }}
        >
          {/* Filled portion */}
          <div
            className="reader-scrubber-fill"
            aria-hidden="true"
            style={{
              width: `${fillPercent}%`,
              transition: dragging || reduceMotion ? "none" : undefined
            }}
          />

          {/* Chapter dots (decorative only; seeking handled on slider track coordinates) */}
          {chapters.map((chapter, i) => {
            const dotPercent = chapterIndexToPercent(i, chapters.length) * 100;
            const isNear =
              hoverDotIndex === undefined
                ? false
                : Math.abs(hoverDotIndex - i) <= 0;
            return (
              <div
                key={chapter.id}
                className={`reader-scrubber-chapter-dot${isNear ? " near-dot" : ""}`}
                style={{ left: `${dotPercent}%` }}
                aria-hidden="true"
              />
            );
          })}

          {/* Drag handle */}
          <div
            className={`reader-scrubber-handle${dragging ? " dragging" : ""}`}
            aria-hidden="true"
            style={{
              left: `${fillPercent}%`,
              transition: dragging || reduceMotion ? "none" : undefined
            }}
          />

          {/* Tooltip — shown during drag or dot hover */}
          {activeTooltip && (
            <div
              ref={tooltipRef}
              className="reader-scrubber-tooltip"
              aria-hidden="true"
              style={{ left: tooltipLeftStyle }}
            >
              {activeTooltip.label}
            </div>
          )}
        </div>
      </div>
      <div className="reader-bottom-rail-status">
        <span className="reader-bottom-rail-brightness">
          {brightnessLabel} {brightnessPercent}%
        </span>
        <span className="reader-bottom-rail-divider" aria-hidden="true" />
        <span className="reader-bottom-rail-counter">
          {activeChIdx + 1} / {chapters.length}
        </span>
      </div>
    </footer>
  );
}
