import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { SwitchButton } from "./SwitchButton";

describe("SwitchButton", () => {
  it("renders role=switch, aria-checked, and clean aria-label without duplicated state text", () => {
    const html = renderToStaticMarkup(
      <SwitchButton label="Project Gutenberg" checked={true} onChange={() => undefined} />
    );

    expect(html).toContain('type="button"');
    expect(html).toContain('role="switch"');
    expect(html).toContain('aria-checked="true"');
    expect(html).toContain('aria-label="Project Gutenberg"');
    expect(html).toContain('class="toggle-switch checked"');
    expect(html).toContain('<i class="toggle-thumb" aria-hidden="true"></i>');
    expect(html).not.toContain("已开启");
  });

  it("uses fallback label when label is blank and reflects unchecked state", () => {
    const html = renderToStaticMarkup(
      <SwitchButton label="   " fallbackLabel="Toggle source" checked={false} onChange={() => undefined} />
    );

    expect(html).toContain('aria-checked="false"');
    expect(html).toContain('aria-label="Toggle source"');
  });
});
