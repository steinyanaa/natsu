export interface RailScrollMetrics {
  scrollTop: number;
  clientHeight: number;
  scrollHeight: number;
}

export interface RailScrollFadeState {
  fadeTop: boolean;
  fadeBottom: boolean;
}

const SCROLL_EDGE_TOLERANCE_PX = 2;

export function computeRailScrollFade(metrics: RailScrollMetrics): RailScrollFadeState {
  const { scrollTop, clientHeight, scrollHeight } = metrics;
  if (scrollHeight <= clientHeight + SCROLL_EDGE_TOLERANCE_PX) {
    return { fadeTop: false, fadeBottom: false };
  }

  return {
    fadeTop: scrollTop > SCROLL_EDGE_TOLERANCE_PX,
    fadeBottom: scrollTop + clientHeight < scrollHeight - SCROLL_EDGE_TOLERANCE_PX
  };
}
