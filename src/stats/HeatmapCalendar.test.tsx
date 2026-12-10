import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi, afterEach } from "vitest";
import { createTranslator } from "../i18n";
import { HeatmapCalendar } from "./HeatmapCalendar";

afterEach(() => {
  vi.useRealTimers();
});

describe("HeatmapCalendar markup", () => {
  it("renders a fluid SVG with viewBox 0 0 728 116 and min-width 520px", () => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date(2026, 11, 9, 12, 0, 0));
    const t = createTranslator("zh-CN");

    const html = renderToStaticMarkup(
      <HeatmapCalendar
        data={[{ date: "2026-12-09", minutes: 35 }]}
        t={t}
        language="zh-CN"
      />
    );

    expect(html).toContain('viewBox="0 0 728 116"');
    expect(html).toContain('width="100%"');
    expect(html).toContain('height="auto"');
    expect(html).toContain("min-width:520px");
    expect(html).toContain('class="heatmap-svg"');

    const titles = html.match(/<title>[^<]+<\/title>/g) ?? [];
    expect(titles).toHaveLength(364);
    expect(html).toContain(">12月</text>");
  });
});
