import type * as React from "react";
import { createContext, useContext } from "react";
import { createPortal } from "react-dom";

export interface EdgeLuminanceSample {
  top?: number;
  bottom?: number;
}

export interface ReaderChromeContextValue {
  portalTarget: HTMLElement | null;
  topBackingBoost: number;
  bottomBackingBoost: number;
  reportEdgeLuminance: (sample: EdgeLuminanceSample) => void;
}

const defaultContext: ReaderChromeContextValue = {
  portalTarget: null,
  topBackingBoost: 0,
  bottomBackingBoost: 0,
  reportEdgeLuminance: () => {}
};

export const ReaderChromeContext = createContext<ReaderChromeContextValue>(defaultContext);

export function useReaderChromeContext(): ReaderChromeContextValue {
  return useContext(ReaderChromeContext);
}

/**
 * Mounts floating reader chrome (ComicScrubber, PageHud, media controls) into
 * the sibling `.reader-chrome-layer` above `ReaderCanvasContainer` so canvas
 * brightness and night filters never dim floating controls.
 */
export function ReaderChromePortal({ children }: { children: React.ReactNode }) {
  const { portalTarget } = useReaderChromeContext();
  if (!portalTarget) {
    return null;
  }
  return createPortal(children, portalTarget);
}
