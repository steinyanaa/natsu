import { describe, expect, it, vi } from "vitest";
import { modalDialogAttributes } from "./ModalDialog";
import {
  getNextFocusTrapElement,
  isElementFocusable,
  restoreFocusToElement,
  type FocusableElementLike
} from "./useDialogFocus";

function createFocusableMock(overrides: Partial<FocusableElementLike> = {}) {
  const focus = vi.fn<() => void>();
  return {
    focus,
    isConnected: true,
    disabled: false,
    hidden: false,
    tabIndex: 0,
    getAttribute: () => null,
    hasAttribute: () => false,
    closest: () => null,
    ...overrides
  };
}

describe("modalDialogAttributes", () => {
  it("defaults to role=dialog with aria-modal and aria-labelledby", () => {
    expect(modalDialogAttributes({ ariaLabelledBy: "dialog-title" })).toEqual({
      role: "dialog",
      "aria-modal": true,
      "aria-labelledby": "dialog-title"
    });
  });

  it("supports role=alertdialog with aria-describedby for destructive confirmations", () => {
    expect(
      modalDialogAttributes({
        role: "alertdialog",
        ariaLabelledBy: "confirm-title",
        ariaDescribedBy: "confirm-body"
      })
    ).toEqual({
      role: "alertdialog",
      "aria-modal": true,
      "aria-labelledby": "confirm-title",
      "aria-describedby": "confirm-body"
    });
  });

  it("supports aria-label when no visible heading id is provided", () => {
    expect(modalDialogAttributes({ ariaLabel: "Command palette" })).toEqual({
      role: "dialog",
      "aria-modal": true,
      "aria-label": "Command palette"
    });
  });
});

describe("isElementFocusable", () => {
  it("accepts connected, enabled, visible elements", () => {
    expect(isElementFocusable(createFocusableMock())).toBe(true);
  });

  it("rejects disabled, hidden, disconnected, inert, or aria-hidden elements", () => {
    expect(isElementFocusable(createFocusableMock({ disabled: true }))).toBe(false);
    expect(isElementFocusable(createFocusableMock({ hidden: true }))).toBe(false);
    expect(isElementFocusable(createFocusableMock({ isConnected: false }))).toBe(false);
    expect(isElementFocusable(createFocusableMock({ tabIndex: -1 }))).toBe(false);
    expect(isElementFocusable(createFocusableMock({ getAttribute: () => "true" }))).toBe(false);
    expect(isElementFocusable(createFocusableMock({ hasAttribute: (name) => name === "inert" }))).toBe(false);
    expect(isElementFocusable(createFocusableMock({ closest: () => ({}) }))).toBe(false);
  });
});

describe("getNextFocusTrapElement", () => {
  it("wraps forward Tab from the last focusable element to the first", () => {
    const first = createFocusableMock();
    const middle = createFocusableMock();
    const last = createFocusableMock();

    expect(getNextFocusTrapElement([first, middle, last], last, false)).toBe(first);
    expect(getNextFocusTrapElement([first, middle, last], middle, false)).toBeNull();
    expect(getNextFocusTrapElement([first, middle, last], null, false)).toBe(first);
  });

  it("wraps backward Shift+Tab from the first focusable element to the last", () => {
    const first = createFocusableMock();
    const middle = createFocusableMock();
    const last = createFocusableMock();

    expect(getNextFocusTrapElement([first, middle, last], first, true)).toBe(last);
    expect(getNextFocusTrapElement([first, middle, last], middle, true)).toBeNull();
    expect(getNextFocusTrapElement([first, middle, last], null, true)).toBe(last);
  });

  it("returns null when there are no focusable elements", () => {
    expect(getNextFocusTrapElement([], null, false)).toBeNull();
    expect(getNextFocusTrapElement([], null, true)).toBeNull();
  });
});

describe("restoreFocusToElement", () => {
  it("restores focus to the triggering element when it is still connected", () => {
    const trigger = createFocusableMock();
    const fallback = createFocusableMock();

    expect(restoreFocusToElement(trigger, fallback)).toBe(true);
    expect(trigger.focus).toHaveBeenCalledTimes(1);
    expect(fallback.focus).not.toHaveBeenCalled();
  });

  it("falls back to a valid landmark when the trigger element was unmounted", () => {
    const detachedTrigger = createFocusableMock({ isConnected: false });
    const landmarkFallback = createFocusableMock({ tabIndex: -1 });

    expect(restoreFocusToElement(detachedTrigger, landmarkFallback)).toBe(true);
    expect(detachedTrigger.focus).not.toHaveBeenCalled();
    expect(landmarkFallback.focus).toHaveBeenCalledTimes(1);
  });
});
