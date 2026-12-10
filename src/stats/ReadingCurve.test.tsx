import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi, afterEach } from "vitest";
import { ReadingCurve } from "./ReadingCurve";

afterEach(() => {
  vi.useRealTimers();
});

describe("ReadingCurve markup", () => {
  it("renders only polygon and non-scaling polyline inside SVG and HTML date labels below", () => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date(2026, 11, 9, 12, 0, 0));

    const html = renderToStaticMarkup(
      <ReadingCurve
        data={[
          { date: "2026-12-08", minutes: 20 },
          { date: "2026-12-09", minutes: 45 },
        ]}
      />
    );

    const svgMatch = html.match(/<svg[\s\S]*?<\/svg>/);
    expect(svgMatch).not.toBeNull();
    const svgMarkup = svgMatch![0];

    expect(svgMarkup).toContain('preserveAspectRatio="none"');
    expect(svgMarkup).toContain("<polygon");
    expect(svgMarkup).toContain("<polyline");
    expect(svgMarkup).toContain('vector-effect="non-scaling-stroke"');
    expect(svgMarkup).not.toContain("<text");

    const axisMatch = html.match(/<div class="reading-curve-axis"[\s\S]*?<\/div>/);
    expect(axisMatch).not.toBeNull();
    const axisMarkup = axisMatch![0];

    const labelMatches = [...axisMarkup.matchAll(/<span class="([^"]+)">([^<]+)<\/span>/g)];
    expect(labelMatches).toHaveLength(7);
    expect(labelMatches[0][1]).toContain("reading-curve-label-start");
    expect(labelMatches[0][2]).toBe("11-10");
    expect(labelMatches[6][1]).toContain("reading-curve-label-end");
    expect(labelMatches[6][2]).toBe("12-09");
  });
});
