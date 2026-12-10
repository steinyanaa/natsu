export function readerContainsSelectionNode(scroller: HTMLElement | null, node: Node | null): boolean {
  return Boolean(scroller && node && (node === scroller || scroller.contains(node)));
}

export function shouldShowDictionaryAction(dictionaryEnabled: boolean, selectedText?: string): boolean {
  return dictionaryEnabled && Boolean(selectedText?.trim());
}

export function clampSelectionMenuPosition(
  rect: Pick<DOMRect, "left" | "top" | "width">,
  viewport: { width: number },
  menuWidth = 200,
  menuOffset = 56
): { x: number; y: number } {
  return {
    x: Math.max(8, Math.min(rect.left + rect.width / 2 - menuWidth / 2, viewport.width - menuWidth - 8)),
    y: Math.max(8, rect.top - menuOffset)
  };
}

export interface AnchorRect {
  left: number;
  top: number;
  bottom: number;
  width: number;
}

export interface DictionaryPopoverPosition {
  x: number;
  y: number;
  placement: "above" | "below";
}

export function clampDictionaryPopoverPosition(
  anchor: AnchorRect,
  viewport: { width: number; height: number },
  options: { width?: number; height?: number; margin?: number; gap?: number } = {}
): DictionaryPopoverPosition {
  const width = options.width ?? 320;
  const height = options.height ?? 180;
  const margin = options.margin ?? 8;
  const gap = options.gap ?? 10;

  const maxX = Math.max(margin, viewport.width - width - margin);
  const idealX = anchor.left + anchor.width / 2 - width / 2;
  const x = Math.max(margin, Math.min(idealX, maxX));

  const maxY = Math.max(margin, viewport.height - height - margin);
  const aboveY = anchor.top - gap - height;
  if (aboveY >= margin) {
    return { x, y: Math.min(aboveY, maxY), placement: "above" };
  }

  const belowY = anchor.bottom + gap;
  return {
    x,
    y: Math.max(margin, Math.min(belowY, maxY)),
    placement: "below"
  };
}

export function clampScrubberTooltipLeft(
  ratio: number,
  trackWidth: number,
  tooltipWidth: number,
  padding = 0
): number {
  const clampedRatio = Math.max(0, Math.min(1, ratio));
  if (trackWidth <= 0) {
    return 0;
  }
  const half = Math.max(0, tooltipWidth / 2 + padding);
  if (half * 2 >= trackWidth) {
    return trackWidth / 2;
  }
  const raw = clampedRatio * trackWidth;
  return Math.max(half, Math.min(raw, trackWidth - half));
}
