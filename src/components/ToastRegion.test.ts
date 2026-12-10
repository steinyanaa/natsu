import * as React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";
import {
  ToastRegion,
  createToastTimerController,
  isToastPersistent,
  toastRegionA11y
} from "./ToastRegion";

describe("toastRegionA11y", () => {
  it("extends readerToastA11y with a default dismiss label", () => {
    expect(toastRegionA11y()).toEqual({
      role: "status",
      ariaLive: "polite",
      ariaAtomic: true,
      actionAriaLabel: undefined,
      dismissAriaLabel: "关闭通知"
    });
  });

  it("preserves actionAriaLabel and supports custom dismiss labels", () => {
    expect(toastRegionA11y("撤销", "Dismiss")).toEqual({
      role: "status",
      ariaLive: "polite",
      ariaAtomic: true,
      actionAriaLabel: "执行通知操作：撤销",
      dismissAriaLabel: "Dismiss"
    });
  });
});

describe("isToastPersistent", () => {
  it("keeps actionable toasts persistent until acted upon or dismissed", () => {
    expect(isToastPersistent({ onAction: () => undefined })).toBe(true);
    expect(isToastPersistent({ persistent: true })).toBe(true);
    expect(isToastPersistent({})).toBe(false);
  });
});

describe("createToastTimerController", () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  it("auto-dismisses passive toasts after the configured duration", () => {
    vi.useFakeTimers();
    const onExpire = vi.fn();
    const controller = createToastTimerController();

    controller.start(1600, onExpire);
    vi.advanceTimersByTime(1599);
    expect(onExpire).not.toHaveBeenCalled();

    vi.advanceTimersByTime(1);
    expect(onExpire).toHaveBeenCalledTimes(1);
  });

  it("pauses on hover/focus and resumes with remaining time", () => {
    vi.useFakeTimers();
    const onExpire = vi.fn();
    const controller = createToastTimerController();

    controller.start(1600, onExpire);
    vi.advanceTimersByTime(600);
    controller.pause();

    expect(controller.isPaused()).toBe(true);
    expect(controller.getRemainingMs()).toBe(1000);

    vi.advanceTimersByTime(5000);
    expect(onExpire).not.toHaveBeenCalled();

    controller.resume();
    expect(controller.isPaused()).toBe(false);
    vi.advanceTimersByTime(999);
    expect(onExpire).not.toHaveBeenCalled();

    vi.advanceTimersByTime(1);
    expect(onExpire).toHaveBeenCalledTimes(1);
  });

  it("clears pending timers on replacement or dismissal", () => {
    vi.useFakeTimers();
    const firstExpire = vi.fn();
    const secondExpire = vi.fn();
    const controller = createToastTimerController();

    controller.start(1600, firstExpire);
    vi.advanceTimersByTime(400);
    controller.start(2000, secondExpire);

    vi.advanceTimersByTime(1500);
    expect(firstExpire).not.toHaveBeenCalled();
    expect(secondExpire).not.toHaveBeenCalled();

    controller.clear();
    vi.advanceTimersByTime(5000);
    expect(secondExpire).not.toHaveBeenCalled();
  });
});

describe("ToastRegion markup", () => {
  it("keeps the polite live region persistently mounted even when no toast is active", () => {
    const html = renderToStaticMarkup(
      React.createElement(ToastRegion, {
        toast: undefined,
        onDismiss: () => undefined
      })
    );

    expect(html).toContain('class="reader-toast-region"');
    expect(html).toContain('role="status"');
    expect(html).toContain('aria-live="polite"');
    expect(html).toContain('aria-atomic="true"');
    expect(html).not.toContain('class="reader-toast"');
  });

  it("renders actionable toast with Undo action button and accessible close button", () => {
    const html = renderToStaticMarkup(
      React.createElement(ToastRegion, {
        toast: {
          id: 1,
          message: "已删除 1 个书签",
          actionLabel: "撤销",
          onAction: () => undefined
        },
        onDismiss: () => undefined
      })
    );

    expect(html).toContain('class="reader-toast actionable"');
    expect(html).toContain("已删除 1 个书签");
    expect(html).toContain('aria-label="执行通知操作：撤销"');
    expect(html).toContain('class="reader-toast-close"');
    expect(html).toContain('aria-label="关闭通知"');
  });
});
