import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { IconButton } from "./IconButton";

describe("IconButton", () => {
  it("sets aria-label, default title, type=button, and hides icon children from AT", () => {
    const html = renderToStaticMarkup(
      <IconButton label="Copy selected text" className="icon-button">
        <svg data-testid="icon" />
      </IconButton>
    );

    expect(html).toContain('type="button"');
    expect(html).toContain('aria-label="Copy selected text"');
    expect(html).toContain('title="Copy selected text"');
    expect(html).toContain('aria-hidden="true"');
  });

  it("forwards optional pressed, expanded, controls, and custom title props", () => {
    const html = renderToStaticMarkup(
      <IconButton
        label="Contents"
        title="Toggle contents"
        pressed={false}
        expanded={true}
        controls="reader-toc-panel"
      >
        <span>icon</span>
      </IconButton>
    );

    expect(html).toContain('aria-label="Contents"');
    expect(html).toContain('title="Toggle contents"');
    expect(html).toContain('aria-pressed="false"');
    expect(html).toContain('aria-expanded="true"');
    expect(html).toContain('aria-controls="reader-toc-panel"');
  });

  it("supports icon-less swatch buttons without rendering empty decorative wrappers", () => {
    const html = renderToStaticMarkup(
      <IconButton label="Yellow highlight" className="selection-color-dot" />
    );

    expect(html).toContain('aria-label="Yellow highlight"');
    expect(html).not.toContain('aria-hidden="true"');
  });
});
