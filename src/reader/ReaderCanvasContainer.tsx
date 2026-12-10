import type * as React from "react";
import { useMemo } from "react";
import { computeCanvasFilterPipeline, type ComicNightFilterMode } from "./canvasFilterPipeline";
import type { ResolvedColorScheme } from "./readerGlassTheme";

export function ReaderCanvasContainer({
  brightness,
  eveningWarmth,
  comicNightFilter,
  isPagedMedia,
  colorScheme,
  children
}: {
  brightness: number;
  eveningWarmth: boolean;
  comicNightFilter: ComicNightFilterMode;
  isPagedMedia: boolean;
  colorScheme: ResolvedColorScheme;
  children: React.ReactNode;
}) {
  const pipeline = useMemo(
    () =>
      computeCanvasFilterPipeline({
        brightness,
        eveningWarmth,
        comicNightFilter,
        isPagedMedia,
        colorScheme
      }),
    [brightness, comicNightFilter, colorScheme, eveningWarmth, isPagedMedia]
  );

  return (
    <div
      className="reader-canvas-container"
      data-canvas-night-filter={isPagedMedia && comicNightFilter !== "off" ? comicNightFilter : undefined}
      style={
        {
          "--reader-media-filter": pipeline.mediaFilter
        } as React.CSSProperties
      }
    >
      <div
        className="reader-canvas-content"
        style={pipeline.contentFilter !== "none" ? { filter: pipeline.contentFilter } : undefined}
      >
        {children}
      </div>
      {pipeline.warmthOpacity > 0 ? (
        <div
          className="reader-canvas-warmth"
          aria-hidden="true"
          style={{
            opacity: pipeline.warmthOpacity,
            mixBlendMode: pipeline.warmthBlendMode
          }}
        />
      ) : null}
    </div>
  );
}
