import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { SearchInput } from "./SearchInput";

describe("SearchInput", () => {
  it("renders a search input with aria-label and decorative search icon", () => {
    const html = renderToStaticMarkup(
      <SearchInput value="natsu" onChange={() => undefined} label="Search title or format" />
    );

    expect(html).toContain('type="search"');
    expect(html).toContain('aria-label="Search title or format"');
    expect(html).toContain('placeholder="Search title or format"');
    expect(html).toContain('aria-hidden="true"');
  });
});
