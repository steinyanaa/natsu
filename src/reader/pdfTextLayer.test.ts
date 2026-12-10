import { describe, expect, it } from "vitest";
import { getPdfCanvasA11yProps, hasSelectablePdfText } from "./pdfTextLayer";

describe("hasSelectablePdfText", () => {
  it("returns true when at least one text item has non-whitespace characters", () => {
    expect(hasSelectablePdfText([{ str: "Chapter 1" }])).toBe(true);
    expect(hasSelectablePdfText([{ str: "   " }, { type: "beginMarkedContent" }, { str: " 夏日 " }])).toBe(true);
  });

  it("returns false for empty or whitespace-only text items", () => {
    expect(hasSelectablePdfText([])).toBe(false);
    expect(hasSelectablePdfText(undefined)).toBe(false);
    expect(hasSelectablePdfText([{ str: "" }, { str: "   \t\n  " }])).toBe(false);
    expect(hasSelectablePdfText([{}])).toBe(false);
  });
});

describe("getPdfCanvasA11yProps", () => {
  it("hides canvas from assistive technology when selectable text layer is present", () => {
    expect(
      getPdfCanvasA11yProps({
        hasText: true,
        pageLabel: "Page 2",
        imageOnlyLabel: "Image-only page without selectable text",
        renderStatus: "ready"
      })
    ).toEqual({
      "aria-hidden": true
    });
  });

  it("exposes canvas as a labeled image for scanned/image-only pages", () => {
    expect(
      getPdfCanvasA11yProps({
        hasText: false,
        pageLabel: "Page 3",
        imageOnlyLabel: "Image-only page without selectable text",
        renderStatus: "ready"
      })
    ).toEqual({
      role: "img",
      "aria-label": "Page 3 — Image-only page without selectable text"
    });
  });

  it("hides canvas while rendering or on render error so error UI is announced instead", () => {
    expect(
      getPdfCanvasA11yProps({
        hasText: false,
        pageLabel: "Page 4",
        imageOnlyLabel: "Image-only page without selectable text",
        renderStatus: "rendering"
      })
    ).toEqual({ "aria-hidden": true });

    expect(
      getPdfCanvasA11yProps({
        hasText: false,
        pageLabel: "Page 4",
        imageOnlyLabel: "Image-only page without selectable text",
        renderStatus: "error"
      })
    ).toEqual({ "aria-hidden": true });
  });
});
