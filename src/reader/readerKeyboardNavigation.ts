import type { ReadingDirection } from "../types";

export type ReaderKeyAction =
  | { kind: "page"; direction: 1 | -1 }
  | { kind: "scroll"; direction: 1 | -1; axis: "horizontal" | "vertical" };

export function readerKeyboardScrollDirection(
  key: string,
  readingDirection: ReadingDirection
): 1 | -1 | undefined {
  if (key === "ArrowDown") {
    return 1;
  }

  if (key === "ArrowUp") {
    return -1;
  }

  if (key === "ArrowRight") {
    return readingDirection === "rtl" ? -1 : 1;
  }

  if (key === "ArrowLeft") {
    return readingDirection === "rtl" ? 1 : -1;
  }

  return undefined;
}

export function readerKeyboardPageDirection(
  key: string,
  readingDirection: ReadingDirection
): 1 | -1 | undefined {
  if (key === "PageDown") {
    return 1;
  }

  if (key === "PageUp") {
    return -1;
  }

  if (key === "ArrowRight") {
    return readingDirection === "rtl" ? -1 : 1;
  }

  if (key === "ArrowLeft") {
    return readingDirection === "rtl" ? 1 : -1;
  }

  return undefined;
}

export function resolveReaderKeyAction(
  key: string,
  readingDirection: ReadingDirection,
  options?: { isPagedText?: boolean }
): ReaderKeyAction | undefined {
  if (key === "PageDown") {
    return { kind: "page", direction: 1 };
  }

  if (key === "PageUp") {
    return { kind: "page", direction: -1 };
  }

  if (key === "ArrowRight" || key === "ArrowLeft") {
    const direction: 1 | -1 =
      key === "ArrowRight"
        ? readingDirection === "rtl"
          ? -1
          : 1
        : readingDirection === "rtl"
          ? 1
          : -1;

    if (options?.isPagedText) {
      return { kind: "page", direction };
    }

    return { kind: "scroll", direction, axis: "horizontal" };
  }

  if (key === "ArrowDown") {
    return { kind: "scroll", direction: 1, axis: "vertical" };
  }

  if (key === "ArrowUp") {
    return { kind: "scroll", direction: -1, axis: "vertical" };
  }

  return undefined;
}
