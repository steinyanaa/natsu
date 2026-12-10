import * as React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { LiveStatus, liveStatusA11y } from "./LiveStatus";
import { LoadingStrip } from "../reader/ReaderState";

describe("liveStatusA11y", () => {
  it("returns polite status attributes by default", () => {
    expect(liveStatusA11y()).toEqual({
      role: "status",
      "aria-live": "polite",
      "aria-atomic": true
    });
  });

  it("returns assertive alert attributes for variant=\"alert\"", () => {
    expect(liveStatusA11y("alert")).toEqual({
      role: "alert",
      "aria-live": "assertive",
      "aria-atomic": true
    });
  });
});

describe("LiveStatus component", () => {
  it("renders polite status region with content and custom tag", () => {
    const html = renderToStaticMarkup(
      React.createElement(
        LiveStatus,
        { as: "span", variant: "status", className: "library-count" },
        "3 / 12"
      )
    );

    expect(html).toBe(
      '<span role="status" aria-live="polite" aria-atomic="true" class="library-count">3 / 12</span>'
    );
  });

  it("renders assertive alert region for errors", () => {
    const html = renderToStaticMarkup(
      React.createElement(
        LiveStatus,
        { as: "p", variant: "alert", className: "online-error" },
        "Network failed"
      )
    );

    expect(html).toBe(
      '<p role="alert" aria-live="assertive" aria-atomic="true" class="online-error">Network failed</p>'
    );
  });

  it("remains persistently mounted with sr-only class when empty", () => {
    const html = renderToStaticMarkup(
      React.createElement(
        LiveStatus,
        { as: "div", variant: "alert", className: "pomodoro-alert" },
        null
      )
    );

    expect(html).toBe(
      '<div role="alert" aria-live="assertive" aria-atomic="true" class="sr-only"></div>'
    );
  });
});

describe("LoadingStrip ARIA attributes", () => {
  it("announces loading state politely with role=\"status\" and hides decorative spans", () => {
    const html = renderToStaticMarkup(
      React.createElement(LoadingStrip, { label: "加载中" })
    );

    expect(html).toContain('role="status"');
    expect(html).toContain('aria-live="polite"');
    expect(html).toContain('aria-atomic="true"');
    expect(html).toContain('aria-label="加载中"');
    expect(html).toContain('aria-hidden="true"');
  });
});
