import { describe, expect, it } from "vitest";
import {
  classifyChapterLayout,
  resolveReaderMediaUrl,
  rewriteReaderCssUrls,
  sanitizeReaderHtmlSource,
  stripCssImports
} from "./epub";

describe("sanitizeReaderHtmlSource", () => {
  it("removes active and form controls while preserving surrounding readable text", () => {
    const html = `
      <html>
        <head>
          <meta http-equiv="refresh" content="0;url=https://example.com">
          <script>alert(1)</script>
        </head>
        <body>
          <p>before</p>
          <form><p>inside form</p><input value="x"><button>send</button></form>
          <embed src="movie.swf">
          <textarea>draft</textarea>
          <select><option>a</option></select>
          <p>after</p>
        </body>
      </html>
    `;

    const result = sanitizeReaderHtmlSource(html);

    expect(result).toContain("<p>before</p>");
    expect(result).toContain("<p>inside form</p>");
    expect(result).toContain("<p>after</p>");
    expect(result).not.toMatch(/<script|<meta[^>]+refresh|<input|<button|<embed|<textarea|<select/i);
  });

  it("removes css imports from inline style blocks", () => {
    const result = sanitizeReaderHtmlSource(`
      <style>
        @import url("https://example.com/remote.css");
        p { color: red; }
      </style>
      <p>body</p>
    `);

    expect(result).not.toContain("@import");
    expect(result).toContain("p { color: red; }");
  });

  it("removes active svg animation and foreignObject content", () => {
    const result = sanitizeReaderHtmlSource(`
      <svg>
        <text>safe label</text>
        <animate attributeName="x" from="0" to="1" />
        <set attributeName="visibility" to="hidden" />
        <foreignObject><iframe src="https://example.com"></iframe></foreignObject>
      </svg>
    `);

    expect(result).toContain("safe label");
    expect(result).not.toMatch(/<animate|<set|<foreignObject|<iframe/i);
  });
});

describe("stripCssImports", () => {
  it("drops quoted, url, and bare import statements", () => {
    const css = `
      @import "a.css";
      @import url('b.css') screen;
      @import c.css;
      body { margin: 0; }
    `;

    expect(stripCssImports(css)).toBe("\n      \n      \n      \n      body { margin: 0; }\n    ");
  });
});

describe("resolveReaderMediaUrl", () => {
  it("returns mapped internal media urls", () => {
    const resources = new Map([["OEBPS/images/cover.png", "blob:natsu-cover"]]);

    expect(resolveReaderMediaUrl("images/cover.png", "OEBPS/ch1.xhtml", resources)).toBe("blob:natsu-cover");
  });

  it("drops external, data, and missing internal media urls", () => {
    const resources = new Map<string, string>();

    expect(resolveReaderMediaUrl("https://example.com/a.png", "OEBPS/ch1.xhtml", resources)).toBeUndefined();
    expect(resolveReaderMediaUrl("data:image/png;base64,AAAA", "OEBPS/ch1.xhtml", resources)).toBeUndefined();
    expect(resolveReaderMediaUrl("images/missing.png", "OEBPS/ch1.xhtml", resources)).toBeUndefined();
  });
});

describe("rewriteReaderCssUrls", () => {
  it("rewrites mapped internal css urls", () => {
    const resources = new Map([["OEBPS/images/bg.png", "blob:natsu-bg"]]);

    expect(rewriteReaderCssUrls("body { background: url('images/bg.png'); }", "OEBPS/ch1.xhtml", resources))
      .toBe('body { background: url("blob:natsu-bg"); }');
  });

  it("drops external, data, and missing css urls", () => {
    const resources = new Map<string, string>();
    const css = `
      @font-face { src: url("https://example.com/font.woff2"); }
      .a { background: url(data:image/png;base64,AAAA); }
      .b { background: url("../missing.png"); }
      .c { color: red; }
    `;

    const result = rewriteReaderCssUrls(css, "OEBPS/text/ch1.xhtml", resources);

    expect(result).not.toContain("https://example.com");
    expect(result).not.toContain("data:image");
    expect(result).not.toContain("../missing.png");
    expect(result).toContain("url(\"\")");
    expect(result).toContain(".c { color: red; }");
  });
});

describe("classifyChapterLayout", () => {
  it("keeps reflowable prose chapters with an inline svg in reflow layout", () => {
    const bodyHtml = `
      <h1>Chapter 1</h1>
      <div class="divider">
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 12" width="120" height="12">
          <line x1="0" y1="6" x2="120" y2="6" stroke="currentColor" />
        </svg>
      </div>
      <p>The morning train arrived right on schedule.</p>
    `;

    expect(classifyChapterLayout({ bodyHtml })).toBe("reflow");
  });

  it("keeps chapters with multiple inline svgs in reflow layout", () => {
    const bodyHtml = `
      <p>First diagram:</p>
      <svg viewBox="0 0 100 50"><rect width="100" height="50" /></svg>
      <p>Second diagram:</p>
      <svg viewBox="0 0 100 50"><circle cx="50" cy="25" r="20" /></svg>
    `;

    expect(classifyChapterLayout({ bodyHtml })).toBe("reflow");
    expect(
      classifyChapterLayout({
        bodyHtml: `
          <svg viewBox="0 0 100 50"><rect width="100" height="50" /></svg>
          <svg viewBox="0 0 100 50"><circle cx="50" cy="25" r="20" /></svg>
        `
      })
    ).toBe("reflow");
  });

  it("keeps chapters with an inline svg and outside img in reflow layout", () => {
    const bodyHtml = `
      <svg viewBox="0 0 120 12"><line x1="0" y1="6" x2="120" y2="6" /></svg>
      <img src="blob:illustration" alt="" />
    `;

    expect(classifyChapterLayout({ bodyHtml })).toBe("reflow");
  });

  it("keeps vertical-writing chapters with inline svgs in vertical layout", () => {
    const bodyHtml = `
      <svg viewBox="0 0 40 40"><circle cx="20" cy="20" r="16" /></svg>
      <p>縦書きの本文テキスト</p>
    `;

    expect(classifyChapterLayout({ bodyHtml, htmlClass: "vrtl" })).toBe("vertical");
    expect(classifyChapterLayout({ bodyHtml, bodyStyle: "writing-mode: vertical-rl;" })).toBe("vertical");
  });

  it("classifies full-page svg covers without outside prose as fixed", () => {
    const bodyHtml = `
      <!-- Calibre SVG cover -->
      <style>body { margin: 0; }</style>
      <div class="cover-wrap">
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 1800" width="100%" height="100%">
          <image width="1200" height="1800" href="blob:cover" />
        </svg>
      </div>
    `;

    expect(classifyChapterLayout({ bodyHtml })).toBe("fixed");
  });

  it("classifies self-closing full-page svg wrappers as fixed", () => {
    const bodyHtml = `
      <!-- Self-closing SVG page -->
      <div class="page"><svg viewBox="0 0 800 1200" /></div>
    `;

    expect(classifyChapterLayout({ bodyHtml })).toBe("fixed");
  });

  it("classifies explicit viewport, spine pre-paginated, and package pre-paginated chapters as fixed", () => {
    const proseHtml = "<p>Fixed-layout page text</p>";

    expect(classifyChapterLayout({ bodyHtml: proseHtml, viewport: { width: 800, height: 1200 } })).toBe("fixed");
    expect(
      classifyChapterLayout({
        bodyHtml: proseHtml,
        spineProperties: "page-spread-right rendition:layout-pre-paginated"
      })
    ).toBe("fixed");
    expect(classifyChapterLayout({ bodyHtml: proseHtml, packageLayout: "pre-paginated" })).toBe("fixed");
  });

  it("honors spine-level rendition:layout-reflowable overrides over fixed indicators", () => {
    const fullPageSvg = `<svg viewBox="0 0 1200 1800"><image href="blob:cover" /></svg>`;

    expect(
      classifyChapterLayout({
        bodyHtml: fullPageSvg,
        viewport: { width: 800, height: 1200 },
        packageLayout: "pre-paginated",
        spineProperties: "rendition:layout-reflowable"
      })
    ).toBe("reflow");

    expect(
      classifyChapterLayout({
        bodyHtml: "<p>縦書き本文</p>",
        htmlClass: "vrtl",
        packageLayout: "pre-paginated",
        spineProperties: "rendition:layout-reflowable"
      })
    ).toBe("vertical");
  });
});
