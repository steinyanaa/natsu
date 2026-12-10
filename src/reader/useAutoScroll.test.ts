import { describe, expect, it } from "vitest";
import {
  advanceScroll,
  applyAutoScrollStep,
  isAutoScrollInterruptEvent,
  resolveAutoScrollAxis,
  sanitizeAutoScrollSpeed,
  shouldInterruptAutoScroll
} from "./useAutoScroll";

describe("advanceScroll", () => {
  it("advances whole pixels for a large enough frame", () => {
    expect(advanceScroll(0, 60, 0.5)).toEqual({ whole: 30, remainder: 0 });
  });
  it("accumulates sub-pixel motion across frames", () => {
    const first = advanceScroll(0, 10, 0.05);
    expect(first.whole).toBe(0);
    expect(first.remainder).toBeCloseTo(0.5, 5);
    const second = advanceScroll(first.remainder, 10, 0.05);
    expect(second.whole).toBe(1);
    expect(second.remainder).toBeCloseTo(0, 5);
  });
  it("keeps the fractional remainder", () => {
    const result = advanceScroll(0.9, 30, 0.05);
    expect(result.whole).toBe(2);
    expect(result.remainder).toBeCloseTo(0.4, 5);
  });
});

describe("resolveAutoScrollAxis", () => {
  it("uses horizontal scrolling for paged text readers", () => {
    const scroller = {
      classList: {
        contains: (name: string) => name === "text-reader" || name === "paged"
      }
    } as unknown as HTMLElement;

    expect(resolveAutoScrollAxis(scroller)).toBe("x");
  });

  it("uses vertical scrolling for ordinary scrollers", () => {
    const scroller = {
      classList: {
        contains: () => false
      }
    } as unknown as HTMLElement;

    expect(resolveAutoScrollAxis(scroller)).toBe("y");
  });
});

describe("applyAutoScrollStep", () => {
  it("advances scrollLeft in horizontal mode", () => {
    const scroller = { scrollLeft: 10, scrollTop: 20 };

    expect(applyAutoScrollStep(scroller, 6, "x")).toBe(true);
    expect(scroller.scrollLeft).toBe(16);
    expect(scroller.scrollTop).toBe(20);
  });

  it("advances scrollTop in vertical mode", () => {
    const scroller = { scrollLeft: 10, scrollTop: 20 };

    expect(applyAutoScrollStep(scroller, 6, "y")).toBe(true);
    expect(scroller.scrollLeft).toBe(10);
    expect(scroller.scrollTop).toBe(26);
  });

  it("reports no movement when the browser clamps at the edge", () => {
    const scroller = {
      get scrollLeft() { return 10; },
      set scrollLeft(_value: number) { /* edge clamp */ },
      scrollTop: 0
    };

    expect(applyAutoScrollStep(scroller, 6, "x")).toBe(false);
  });
});

describe("isAutoScrollInterruptEvent", () => {
  it("stops on direct user navigation input", () => {
    expect(isAutoScrollInterruptEvent("wheel")).toBe(true);
    expect(isAutoScrollInterruptEvent("keydown")).toBe(true);
    expect(isAutoScrollInterruptEvent("pointerdown")).toBe(true);
    expect(isAutoScrollInterruptEvent("touchstart")).toBe(true);
  });

  it("ignores passive events that should not stop reading", () => {
    expect(isAutoScrollInterruptEvent("mousemove")).toBe(false);
    expect(isAutoScrollInterruptEvent("resize")).toBe(false);
  });
});

describe("sanitizeAutoScrollSpeed", () => {
  it("keeps auto-scroll speed within the readable preference range", () => {
    expect(sanitizeAutoScrollSpeed(4)).toBe(10);
    expect(sanitizeAutoScrollSpeed(40)).toBe(40);
    expect(sanitizeAutoScrollSpeed(260)).toBe(200);
  });

  it("falls back to a comfortable speed for invalid values", () => {
    expect(sanitizeAutoScrollSpeed(Number.NaN)).toBe(40);
    expect(sanitizeAutoScrollSpeed(Number.POSITIVE_INFINITY)).toBe(40);
  });
});

describe("shouldInterruptAutoScroll", () => {
  const createTarget = (matchesSelector?: string) =>
    ({
      closest: (selector: string) => (matchesSelector && selector === matchesSelector ? {} : null)
    }) as unknown as EventTarget;

  it("ignores Space and speed adjustment keys on keydown", () => {
    expect(shouldInterruptAutoScroll({ type: "keydown", key: " " })).toBe(false);
    expect(shouldInterruptAutoScroll({ type: "keydown", key: "," })).toBe(false);
    expect(shouldInterruptAutoScroll({ type: "keydown", key: "." })).toBe(false);
  });

  it("ignores keydown events targeting editable inputs", () => {
    const editableTarget = createTarget("input, textarea, select, [contenteditable='true']");
    expect(shouldInterruptAutoScroll({ type: "keydown", key: "ArrowDown", target: editableTarget })).toBe(false);
    expect(shouldInterruptAutoScroll({ type: "keydown", key: "Escape", target: editableTarget })).toBe(false);
  });

  it("interrupts on non-control keydown events", () => {
    const readerTarget = createTarget();
    expect(shouldInterruptAutoScroll({ type: "keydown", key: "ArrowDown", target: readerTarget })).toBe(true);
    expect(shouldInterruptAutoScroll({ type: "keydown", key: "Escape", target: readerTarget })).toBe(true);
  });

  it("ignores pointerdown and touchstart inside auto-scroll controls", () => {
    const controlTarget = createTarget("[data-auto-scroll-control='true']");
    const nestedTextTarget = { parentElement: controlTarget } as unknown as EventTarget;

    expect(shouldInterruptAutoScroll({ type: "pointerdown", target: controlTarget })).toBe(false);
    expect(shouldInterruptAutoScroll({ type: "touchstart", target: controlTarget })).toBe(false);
    expect(shouldInterruptAutoScroll({ type: "pointerdown", target: nestedTextTarget })).toBe(false);
    expect(shouldInterruptAutoScroll({ type: "touchstart", target: nestedTextTarget })).toBe(false);
  });

  it("interrupts on pointerdown, touchstart, and wheel on reader content", () => {
    const contentTarget = createTarget();
    expect(shouldInterruptAutoScroll({ type: "pointerdown", target: contentTarget })).toBe(true);
    expect(shouldInterruptAutoScroll({ type: "touchstart", target: contentTarget })).toBe(true);
    expect(shouldInterruptAutoScroll({ type: "wheel", target: contentTarget })).toBe(true);
  });

  it("returns false for non-interrupt event types", () => {
    expect(shouldInterruptAutoScroll({ type: "mousemove" })).toBe(false);
    expect(shouldInterruptAutoScroll({ type: "resize" })).toBe(false);
  });
});
