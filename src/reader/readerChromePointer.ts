export const READER_CHROME_POINTER_ZONE_PX = 104;
export const READER_CHROME_BOTTOM_ZONE_PX = 84;
export const READER_CHROME_REVEAL_THROTTLE_MS = 200;

export function shouldRevealChromeFromPointer(
  clientY: number,
  lastRevealAt: number,
  now: number,
  topZonePx = READER_CHROME_POINTER_ZONE_PX,
  throttleMs = READER_CHROME_REVEAL_THROTTLE_MS,
  viewportHeight?: number
): boolean {
  if (now - lastRevealAt < throttleMs) {
    return false;
  }
  if (clientY <= topZonePx) {
    return true;
  }
  if (viewportHeight !== undefined && viewportHeight > 0) {
    return clientY >= viewportHeight - READER_CHROME_BOTTOM_ZONE_PX;
  }
  return false;
}
