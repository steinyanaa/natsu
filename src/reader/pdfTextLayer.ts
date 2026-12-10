import type { PdfPageRenderState } from "./pdfRenderState";

export interface PdfTextItemLike {
  str?: unknown;
}

export interface PdfCanvasA11yProps {
  "aria-hidden"?: true;
  role?: "img";
  "aria-label"?: string;
}

/**
 * Returns true when PDF.js text content contains at least one non-whitespace
 * text item. Scanned/image-only pages either have zero items or only empty /
 * whitespace strings and marked-content markers.
 */
export function hasSelectablePdfText(items: ReadonlyArray<unknown> | null | undefined): boolean {
  if (!items || items.length === 0) {
    return false;
  }

  for (const item of items) {
    if (
      typeof item === "object" &&
      item !== null &&
      "str" in item &&
      typeof (item as PdfTextItemLike).str === "string" &&
      ((item as PdfTextItemLike).str as string).trim().length > 0
    ) {
      return true;
    }
  }

  return false;
}

/**
 * Computes ARIA attributes for a rendered PDF `<canvas>`:
 * - When the page has a populated text layer, hide `<canvas>` from assistive
 *   technology (`aria-hidden="true"`) so screen readers read DOM text spans
 *   without duplicate graphic announcements.
 * - When the page finished rendering with no selectable text (scanned/image-only
 *   or text-extraction fallback), expose `<canvas>` with `role="img"` and a
 *   localized label.
 * - While loading or when page rendering failed, hide `<canvas>` so the error
 *   note or placeholder is announced instead of a false image-only label.
 */
export function getPdfCanvasA11yProps({
  hasText,
  pageLabel,
  imageOnlyLabel,
  renderStatus = "ready"
}: {
  hasText: boolean;
  pageLabel: string;
  imageOnlyLabel: string;
  renderStatus?: PdfPageRenderState["status"];
}): PdfCanvasA11yProps {
  if (hasText || renderStatus !== "ready") {
    return { "aria-hidden": true };
  }

  const trimmedPageLabel = pageLabel.trim();
  const trimmedImageOnlyLabel = imageOnlyLabel.trim();
  const label = trimmedPageLabel
    ? `${trimmedPageLabel} — ${trimmedImageOnlyLabel}`
    : trimmedImageOnlyLabel;

  return {
    role: "img",
    "aria-label": label
  };
}
