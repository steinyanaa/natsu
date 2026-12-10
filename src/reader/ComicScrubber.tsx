import type * as React from "react";
import { useCallback, useRef, useState } from "react";
import { AdaptiveGlassCapsule } from "../components/AdaptiveGlassCapsule";
import { useReaderChromeContext } from "./ReaderChromeContext";
import { comicScrubberA11y, scrubberKeyNextIndex } from "./scrubberA11y";
import { clampScrubberTooltipLeft } from "./selectionMenuState";

const COMIC_PREVIEW_WIDTH = 124;

/**
 * Page seek bar for comic/image readers (which have no chapter scrubber).
 * Drag to jump to any page; hovering or dragging shows a downscaled preview of
 * the page under the cursor, fetched lazily via `requestThumb`.
 */
export function ComicScrubber({
  pageCount,
  currentPage,
  rtl,
  onSeek,
  requestThumb,
  backingBoost,
  pageLabel,
  onFocusCapture
}: {
  /** Total pages. */
  pageCount: number;
  /** Current 0-based page. */
  currentPage: number;
  rtl: boolean;
  onSeek: (pageIndex: number) => void;
  requestThumb?: (index: number) => string | undefined;
  backingBoost?: number;
  pageLabel?: string;
  onFocusCapture?: React.FocusEventHandler<HTMLDivElement>;
}) {
  const { bottomBackingBoost } = useReaderChromeContext();
  const effectiveBoost = backingBoost ?? bottomBackingBoost;
  const trackRef = useRef<HTMLDivElement>(null);
  const [hover, setHover] = useState<{ x: number; page: number } | undefined>();
  const draggingRef = useRef(false);

  const pageFromClientX = useCallback(
    (clientX: number): { page: number; x: number } => {
      const track = trackRef.current;
      if (!track || pageCount <= 0) return { page: 0, x: 0 };
      const rect = track.getBoundingClientRect();
      let ratio = (clientX - rect.left) / rect.width;
      ratio = Math.max(0, Math.min(1, ratio));
      const seekRatio = rtl ? 1 - ratio : ratio;
      const page = Math.max(0, Math.min(pageCount - 1, Math.round(seekRatio * (pageCount - 1))));
      return { page, x: ratio };
    },
    [pageCount, rtl]
  );

  const handleMove = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      const { page, x } = pageFromClientX(e.clientX);
      setHover({ x, page });
      if (draggingRef.current) onSeek(page);
    },
    [onSeek, pageFromClientX]
  );

  const handleDown = useCallback(
    (e: React.PointerEvent<HTMLDivElement>) => {
      e.currentTarget.setPointerCapture(e.pointerId);
      draggingRef.current = true;
      const { page, x } = pageFromClientX(e.clientX);
      setHover({ x, page });
      onSeek(page);
    },
    [onSeek, pageFromClientX]
  );

  const endDrag = useCallback(() => {
    draggingRef.current = false;
  }, []);

  const handleKeyDown = useCallback(
    (e: React.KeyboardEvent<HTMLDivElement>) => {
      const nextPage = scrubberKeyNextIndex(currentPage, pageCount, e.key, { rtl });
      if (nextPage === null) return;
      e.preventDefault();
      e.stopPropagation();
      onSeek(nextPage);
    },
    [currentPage, onSeek, pageCount, rtl]
  );

  if (pageCount <= 1) return null;

  const fillRatio = pageCount > 1 ? currentPage / (pageCount - 1) : 0;
  const fillPercent = (rtl ? 1 - fillRatio : fillRatio) * 100;
  const thumbUrl = hover && requestThumb ? requestThumb(hover.page) : undefined;
  const trackWidth = trackRef.current?.clientWidth ?? 0;
  const previewWidth = requestThumb ? COMIC_PREVIEW_WIDTH : 88;
  const clampedHoverPercent = hover ? Math.max(6, Math.min(94, hover.x * 100)) : 50;
  const previewLeftStyle = hover
    ? trackWidth > 0
      ? `${clampScrubberTooltipLeft(hover.x, trackWidth, previewWidth)}px`
      : `${clampedHoverPercent}%`
    : undefined;
  const sliderA11y = comicScrubberA11y(currentPage, pageCount, rtl);

  return (
    <div className="comic-scrubber" onFocusCapture={onFocusCapture}>
      <AdaptiveGlassCapsule
        variant="scrubber"
        backingBoost={effectiveBoost}
        className="comic-scrubber-capsule"
      >
        <div
          ref={trackRef}
          className="comic-scrubber-track"
          {...sliderA11y}
          onKeyDown={handleKeyDown}
          onPointerDown={handleDown}
          onPointerMove={handleMove}
          onPointerUp={endDrag}
          onPointerCancel={endDrag}
          onPointerLeave={() => !draggingRef.current && setHover(undefined)}
        >
          <div className="comic-scrubber-fill" style={{ width: `${fillPercent}%` }} aria-hidden="true" />
          <div className="comic-scrubber-handle" style={{ left: `${fillPercent}%` }} aria-hidden="true" />
          {hover && (
            <div className="comic-scrubber-preview" style={{ left: previewLeftStyle }} aria-hidden="true">
              <AdaptiveGlassCapsule variant="popover" className="comic-scrubber-preview-card">
                {requestThumb && (
                  <div className="comic-scrubber-thumb">
                    {thumbUrl ? <img src={thumbUrl} alt="" /> : <div className="comic-scrubber-thumb-pending" />}
                  </div>
                )}
                <span className="comic-scrubber-pagenum">
                  {pageLabel ? `${pageLabel} ${hover.page + 1}` : `${hover.page + 1} / ${pageCount}`}
                </span>
              </AdaptiveGlassCapsule>
            </div>
          )}
        </div>
        <span className="comic-scrubber-count">
          {currentPage + 1} / {pageCount}
        </span>
      </AdaptiveGlassCapsule>
    </div>
  );
}
