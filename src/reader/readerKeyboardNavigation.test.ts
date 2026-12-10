import { describe, expect, it } from "vitest";
import {
  readerKeyboardPageDirection,
  readerKeyboardScrollDirection,
  resolveReaderKeyAction
} from "./readerKeyboardNavigation";

describe("readerKeyboardScrollDirection", () => {
  it("keeps vertical keys independent from reading direction", () => {
    expect(readerKeyboardScrollDirection("ArrowDown", "rtl")).toBe(1);
    expect(readerKeyboardScrollDirection("ArrowUp", "rtl")).toBe(-1);
  });

  it("uses visual left-to-right arrow semantics in ltr mode", () => {
    expect(readerKeyboardScrollDirection("ArrowRight", "ltr")).toBe(1);
    expect(readerKeyboardScrollDirection("ArrowLeft", "ltr")).toBe(-1);
  });

  it("mirrors horizontal arrow navigation in rtl mode", () => {
    expect(readerKeyboardScrollDirection("ArrowRight", "rtl")).toBe(-1);
    expect(readerKeyboardScrollDirection("ArrowLeft", "rtl")).toBe(1);
  });

  it("ignores non-navigation keys", () => {
    expect(readerKeyboardScrollDirection("Enter", "ltr")).toBeUndefined();
    expect(readerKeyboardScrollDirection(" ", "ltr")).toBeUndefined();
    expect(readerKeyboardScrollDirection(" ", "rtl")).toBeUndefined();
  });
});

describe("readerKeyboardPageDirection", () => {
  it("maps PageDown to 1 and PageUp to -1 in both LTR and RTL modes", () => {
    expect(readerKeyboardPageDirection("PageDown", "ltr")).toBe(1);
    expect(readerKeyboardPageDirection("PageUp", "ltr")).toBe(-1);
    expect(readerKeyboardPageDirection("PageDown", "rtl")).toBe(1);
    expect(readerKeyboardPageDirection("PageUp", "rtl")).toBe(-1);
  });

  it("maps horizontal arrows according to reading direction", () => {
    expect(readerKeyboardPageDirection("ArrowRight", "ltr")).toBe(1);
    expect(readerKeyboardPageDirection("ArrowLeft", "ltr")).toBe(-1);
    expect(readerKeyboardPageDirection("ArrowRight", "rtl")).toBe(-1);
    expect(readerKeyboardPageDirection("ArrowLeft", "rtl")).toBe(1);
  });

  it("does not map Space or vertical arrows to page turns", () => {
    expect(readerKeyboardPageDirection(" ", "ltr")).toBeUndefined();
    expect(readerKeyboardPageDirection(" ", "rtl")).toBeUndefined();
    expect(readerKeyboardPageDirection("ArrowDown", "ltr")).toBeUndefined();
    expect(readerKeyboardPageDirection("ArrowUp", "rtl")).toBeUndefined();
  });
});

describe("resolveReaderKeyAction", () => {
  it("does not map Space to a scroll or page-turn action", () => {
    expect(resolveReaderKeyAction(" ", "ltr", { isPagedText: false })).toBeUndefined();
    expect(resolveReaderKeyAction(" ", "ltr", { isPagedText: true })).toBeUndefined();
    expect(resolveReaderKeyAction(" ", "rtl", { isPagedText: false })).toBeUndefined();
    expect(resolveReaderKeyAction(" ", "rtl", { isPagedText: true })).toBeUndefined();
  });

  it("maps PageDown to 1 and PageUp to -1 in LTR and RTL modes", () => {
    expect(resolveReaderKeyAction("PageDown", "ltr", { isPagedText: false })).toEqual({ kind: "page", direction: 1 });
    expect(resolveReaderKeyAction("PageUp", "ltr", { isPagedText: false })).toEqual({ kind: "page", direction: -1 });
    expect(resolveReaderKeyAction("PageDown", "rtl", { isPagedText: true })).toEqual({ kind: "page", direction: 1 });
    expect(resolveReaderKeyAction("PageUp", "rtl", { isPagedText: true })).toEqual({ kind: "page", direction: -1 });
  });

  it("routes horizontal arrows in RTL mode without duplicate or opposing actions", () => {
    expect(resolveReaderKeyAction("ArrowRight", "rtl", { isPagedText: false })).toEqual({
      kind: "scroll",
      direction: -1,
      axis: "horizontal"
    });
    expect(resolveReaderKeyAction("ArrowLeft", "rtl", { isPagedText: false })).toEqual({
      kind: "scroll",
      direction: 1,
      axis: "horizontal"
    });
    expect(resolveReaderKeyAction("ArrowRight", "rtl", { isPagedText: true })).toEqual({
      kind: "page",
      direction: -1
    });
    expect(resolveReaderKeyAction("ArrowLeft", "rtl", { isPagedText: true })).toEqual({
      kind: "page",
      direction: 1
    });
  });

  it("routes horizontal arrows in LTR mode and keeps vertical arrows scrolling", () => {
    expect(resolveReaderKeyAction("ArrowRight", "ltr", { isPagedText: true })).toEqual({
      kind: "page",
      direction: 1
    });
    expect(resolveReaderKeyAction("ArrowLeft", "ltr", { isPagedText: true })).toEqual({
      kind: "page",
      direction: -1
    });
    expect(resolveReaderKeyAction("ArrowDown", "rtl", { isPagedText: true })).toEqual({
      kind: "scroll",
      direction: 1,
      axis: "vertical"
    });
    expect(resolveReaderKeyAction("ArrowUp", "ltr", { isPagedText: true })).toEqual({
      kind: "scroll",
      direction: -1,
      axis: "vertical"
    });
  });
});
