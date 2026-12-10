import { useEffect, useRef } from "react";
import { sampleElementEdgeLuminance } from "./edgeLuminance";

const MIN_SAMPLE_INTERVAL_MS = 100; // <= 10 Hz throttle
const SETTLE_DELAY_MS = 120;

/**
 * Samples top and bottom edge luminance of visible comic/PDF pages inside
 * `scrollerRef` on a throttled async schedule (at most 10 Hz during scroll
 * plus a final sample on scroll settle).
 */
export function useEdgeLuminance(
  scrollerRef: React.RefObject<HTMLElement | null>,
  enabled: boolean,
  onSample: (sample: { top?: number; bottom?: number }) => void,
  retriggerKey?: string | number
) {
  const onSampleRef = useRef(onSample);
  onSampleRef.current = onSample;

  useEffect(() => {
    if (!enabled) {
      onSampleRef.current({ top: undefined, bottom: undefined });
      return;
    }

    const scroller = scrollerRef.current;
    if (!scroller) return;

    let lastSampleAt = 0;
    let rafId: number | undefined;
    let settleTimer: number | undefined;
    let throttleTimer: number | undefined;

    const runSample = () => {
      lastSampleAt = performance.now();
      const scrollerRect = scroller.getBoundingClientRect();
      if (scrollerRect.height <= 0) return;

      const media = scroller.querySelectorAll<HTMLImageElement | HTMLCanvasElement>("img, canvas");
      let topLum: number | undefined;
      let bottomLum: number | undefined;

      const topBandY = scrollerRect.top + 48;
      const bottomBandY = scrollerRect.bottom - 56;

      for (const el of media) {
        const rect = el.getBoundingClientRect();
        if (rect.height <= 0 || rect.width <= 0) continue;

        if (topLum === undefined && rect.top <= topBandY && rect.bottom >= scrollerRect.top) {
          topLum = sampleElementEdgeLuminance(el, "top");
        }
        if (bottomLum === undefined && rect.top <= scrollerRect.bottom && rect.bottom >= bottomBandY) {
          bottomLum = sampleElementEdgeLuminance(el, "bottom");
        }
        if (topLum !== undefined && bottomLum !== undefined) {
          break;
        }
      }

      onSampleRef.current({ top: topLum, bottom: bottomLum });
    };

    const scheduleSample = () => {
      const now = performance.now();
      const elapsed = now - lastSampleAt;

      const triggerAsync = () => {
        if (rafId !== undefined) window.cancelAnimationFrame(rafId);
        rafId = window.requestAnimationFrame(() => {
          rafId = undefined;
          runSample();
        });
      };

      if (elapsed >= MIN_SAMPLE_INTERVAL_MS) {
        triggerAsync();
      } else if (throttleTimer === undefined) {
        throttleTimer = window.setTimeout(() => {
          throttleTimer = undefined;
          triggerAsync();
        }, MIN_SAMPLE_INTERVAL_MS - elapsed);
      }

      window.clearTimeout(settleTimer);
      settleTimer = window.setTimeout(() => {
        triggerAsync();
      }, SETTLE_DELAY_MS);
    };

    // Initial sample after paint
    scheduleSample();

    scroller.addEventListener("scroll", scheduleSample, { passive: true });
    window.addEventListener("resize", scheduleSample, { passive: true });

    return () => {
      scroller.removeEventListener("scroll", scheduleSample);
      window.removeEventListener("resize", scheduleSample);
      if (rafId !== undefined) window.cancelAnimationFrame(rafId);
      window.clearTimeout(settleTimer);
      window.clearTimeout(throttleTimer);
    };
  }, [enabled, retriggerKey, scrollerRef]);
}
