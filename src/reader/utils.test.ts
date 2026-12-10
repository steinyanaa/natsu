import { describe, expect, it } from "vitest";
import {
  editableEventTarget,
  interactiveEventTarget,
  nowProgress,
  percentLabel,
  readerFontStack
} from "./utils";
import type { ReaderPreferences, ReaderProgress } from "../types";

function prefs(patch: Partial<ReaderPreferences>): ReaderPreferences {
  return patch as ReaderPreferences;
}

describe("readerFontStack", () => {
  it("returns the preset stack for a known font family", () => {
    expect(readerFontStack(prefs({ fontFamily: "sans", customFontStack: "" }))).toContain("Segoe UI");
  });

  it("prepends a custom stack and falls back to the serif-cn stack", () => {
    const stack = readerFontStack(prefs({ fontFamily: "custom", customFontStack: "MyFont" }));
    expect(stack.startsWith("MyFont, ")).toBe(true);
    expect(stack).toContain("Noto Serif SC");
  });

  it("ignores a blank custom stack and falls back to serif-cn", () => {
    const stack = readerFontStack(prefs({ fontFamily: "custom", customFontStack: "   " }));
    expect(stack).toContain("Noto Serif SC");
    expect(stack.startsWith(",")).toBe(false);
  });
});

describe("nowProgress", () => {
  it("stamps an ISO updatedAt and preserves percent", () => {
    const result = nowProgress({ percent: 42 } as Parameters<typeof nowProgress>[0]);
    expect(result.percent).toBe(42);
    expect(() => new Date(result.updatedAt).toISOString()).not.toThrow();
    expect(result.updatedAt).toBe(new Date(result.updatedAt).toISOString());
  });

  it("coerces a non-finite percent to 0", () => {
    const result = nowProgress({ percent: Number.NaN } as Parameters<typeof nowProgress>[0]);
    expect(result.percent).toBe(0);
  });
});

describe("percentLabel", () => {
  const progress = (percent: number): ReaderProgress => ({ percent } as ReaderProgress);

  it("returns 0% when progress is missing", () => {
    expect(percentLabel(undefined)).toBe("0%");
  });

  it("rounds a fractional percent", () => {
    expect(percentLabel(progress(0.734))).toBe("73%");
  });

  it("clamps out-of-range values to 0–100", () => {
    expect(percentLabel(progress(-0.5))).toBe("0%");
    expect(percentLabel(progress(1.5))).toBe("100%");
  });
});

function mockTarget(matchedSelectors: string[]): EventTarget {
  return {
    closest(selector: string) {
      const parts = selector.split(",").map((part) => part.trim());
      return parts.some((part) => matchedSelectors.includes(part)) ? ({} as Element) : null;
    }
  } as unknown as EventTarget;
}

describe("editableEventTarget & interactiveEventTarget", () => {
  it("returns false for null or non-element targets", () => {
    expect(editableEventTarget(null)).toBe(false);
    expect(interactiveEventTarget(null)).toBe(false);
    expect(interactiveEventTarget({} as EventTarget)).toBe(false);
  });

  it("matches editable inputs in both helpers", () => {
    for (const sel of ["input", "textarea", "select", "[contenteditable='true']"]) {
      const target = mockTarget([sel]);
      expect(editableEventTarget(target)).toBe(true);
      expect(interactiveEventTarget(target)).toBe(true);
    }
  });

  it("matches interactive controls in interactiveEventTarget but not editableEventTarget", () => {
    for (const sel of [
      "button",
      "a[href]",
      "[role='button']",
      "[role='radio']",
      "[role='slider']",
      "[role='menuitem']",
      "[role='menuitemcheckbox']",
      "[role='checkbox']",
      "[role='switch']"
    ]) {
      const target = mockTarget([sel]);
      expect(editableEventTarget(target)).toBe(false);
      expect(interactiveEventTarget(target)).toBe(true);
    }
  });

  it("returns false for plain non-interactive content", () => {
    const target = mockTarget(["div", "p", "article"]);
    expect(editableEventTarget(target)).toBe(false);
    expect(interactiveEventTarget(target)).toBe(false);
  });
});
