import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { createTranslator } from "../i18n";
import { AccessibleChart } from "./AccessibleChart";
import { HeatmapCalendar, HeatmapLegend, HeatmapTable } from "./HeatmapCalendar";
import { ReadingCurve, ReadingCurveTable } from "./ReadingCurve";
import {
  buildHeatmapData,
  buildReadingCurveData,
  formatHeatmapSummary,
  formatHeatmapTooltip,
  formatReadingCurveSummary,
  getHeatmapTier,
  getMonthTranslationKey,
  resolveChartViewMode
} from "./statsChartUtils";

const FIXED_TODAY = new Date(2026, 11, 9); // 2026-12-09

const SAMPLE_DAILY_STATS = [
  { date: "2026-12-09", minutes: 25 },
  { date: "2026-12-08", minutes: 65 },
  { date: "2026-12-06", minutes: 12 },
  { date: "2026-11-28", minutes: 35 }
];

describe("statsChartUtils", () => {
  it("classifies heatmap activity tiers cleanly", () => {
    expect(getHeatmapTier(0)).toBe(0);
    expect(getHeatmapTier(1)).toBe(1);
    expect(getHeatmapTier(15)).toBe(1);
    expect(getHeatmapTier(16)).toBe(2);
    expect(getHeatmapTier(45)).toBe(2);
    expect(getHeatmapTier(46)).toBe(3);
  });

  it("resolves chart and table view modes safely", () => {
    expect(resolveChartViewMode("chart")).toBe("chart");
    expect(resolveChartViewMode("table")).toBe("table");
    expect(resolveChartViewMode("unknown")).toBe("chart");
  });

  it("computes heatmap summary metrics and active rows", () => {
    const t = createTranslator("en-US");
    const model = buildHeatmapData(SAMPLE_DAILY_STATS, t, FIXED_TODAY);

    expect(model.cells).toHaveLength(364);
    expect(model.activeDays).toBe(4);
    expect(model.totalMinutes).toBe(137);
    expect(model.activeRows).toEqual([
      { date: "2026-12-09", minutes: 25, tier: 2 },
      { date: "2026-12-08", minutes: 65, tier: 3 },
      { date: "2026-12-06", minutes: 12, tier: 1 },
      { date: "2026-11-28", minutes: 35, tier: 2 }
    ]);
    expect(model.monthLabels.some((m) => m.label === "Dec")).toBe(true);
  });

  it("computes 30-day reading curve model with rounded Y-axis ticks", () => {
    const model = buildReadingCurveData(SAMPLE_DAILY_STATS, FIXED_TODAY);

    expect(model.days).toHaveLength(30);
    expect(model.days[0].date).toBe("2026-11-10");
    expect(model.days[29].date).toBe("2026-12-09");
    expect(model.totalMinutes).toBe(137);
    expect(model.peakMinutes).toBe(65);
    expect(model.maxVal).toBe(70);
    expect(model.midVal).toBe(35);
  });

  it("generates localized summaries, tooltips, and labels across zh, ja, and en", () => {
    expect(formatHeatmapSummary(12, 185, "zh-CN")).toBe("过去一年活跃 12 天，共 185 分钟");
    expect(formatHeatmapSummary(12, 185, "ja-JP")).toBe("過去1年間で活動 12 日、合計 185 分");
    expect(formatHeatmapSummary(12, 185, "en-US")).toBe("Active 12 days in the past year, 185 min total");
    expect(formatHeatmapSummary(1, 20, "en-US")).toBe("Active 1 day in the past year, 20 min total");

    expect(formatReadingCurveSummary(85, 65, "zh-CN")).toBe("近 30 天共 85 分钟，单日最高 65 分钟");
    expect(formatReadingCurveSummary(85, 65, "ja-JP")).toBe("過去30日間で合計 85 分、1日最大 65 分");
    expect(formatReadingCurveSummary(85, 65, "en-US")).toBe("85 min over the last 30 days, peak 65 min/day");

    expect(formatHeatmapTooltip("2026-12-09", 25, "zh-CN")).toBe("2026-12-09 · 读了 25 分钟");
    expect(formatHeatmapTooltip("2026-12-09", 25, "ja-JP")).toBe("2026-12-09 · 25 分読書");
    expect(formatHeatmapTooltip("2026-12-09", 25, "en-US")).toBe("2026-12-09 · 25 min read");

    for (const [lang, expectedChart, expectedTable, expectedJan] of [
      ["zh-CN", "图表", "表格", "1月"],
      ["ja-JP", "グラフ", "表", "1月"],
      ["en-US", "Chart", "Table", "Jan"]
    ] as const) {
      const t = createTranslator(lang);
      expect(t("chartView")).toBe(expectedChart);
      expect(t("tableView")).toBe(expectedTable);
      expect(t(getMonthTranslationKey(0))).toBe(expectedJan);
      expect(t("heatmapTier0")).not.toBe("heatmapTier0");
      expect(t("heatmapTier3")).not.toBe("heatmapTier3");
      expect(t("dateColumn")).not.toBe("dateColumn");
      expect(t("minutesColumn")).not.toBe("minutesColumn");
      expect(t("activityLevelColumn")).not.toBe("activityLevelColumn");
    }
  });
});

describe("AccessibleChart & visualizations markup", () => {
  it("renders chart mode with heading, linked summary aria-describedby, and SegmentedControl", () => {
    const t = createTranslator("en-US");
    const model = buildHeatmapData(SAMPLE_DAILY_STATS, t, FIXED_TODAY);
    const summary = formatHeatmapSummary(model.activeDays, model.totalMinutes, "en-US");

    const html = renderToStaticMarkup(
      <AccessibleChart
        title={t("heatmapTitle")}
        summary={summary}
        chartLabel={t("chartView")}
        tableLabel={t("tableView")}
        switcherAriaLabel={`${t("heatmapTitle")} ${t("chartViewSwitcher")}`}
        mode="chart"
        renderChart={(summaryId) => (
          <>
            <HeatmapCalendar
              data={SAMPLE_DAILY_STATS}
              model={model}
              t={t}
              language="en-US"
              describedById={summaryId}
            />
            <HeatmapLegend t={t} />
          </>
        )}
        renderTable={() => <HeatmapTable model={model} t={t} />}
      />
    );

    expect(html).toContain("<h2");
    expect(html).toContain(summary);
    expect(html).toContain('role="radiogroup"');
    expect(html).toContain('role="img"');
    expect(html).toContain("aria-describedby=");
    expect(html).toContain("heatmap-legend");
    expect(html).toContain("0 min");
    expect(html).toContain("46+ min");
    expect(html).not.toContain("<table");
  });

  it("switches to table mode with semantic HTML table and all 30 ReadingCurve rows", () => {
    const t = createTranslator("en-US");
    const curveModel = buildReadingCurveData(SAMPLE_DAILY_STATS, FIXED_TODAY);
    const summary = formatReadingCurveSummary(
      curveModel.totalMinutes,
      curveModel.peakMinutes,
      "en-US"
    );

    const chartHtml = renderToStaticMarkup(
      <AccessibleChart
        title={t("readingTrend")}
        summary={summary}
        chartLabel={t("chartView")}
        tableLabel={t("tableView")}
        switcherAriaLabel={`${t("readingTrend")} ${t("chartViewSwitcher")}`}
        headingLevel="h3"
        mode="chart"
        renderChart={(summaryId) => (
          <ReadingCurve
            data={SAMPLE_DAILY_STATS}
            model={curveModel}
            t={t}
            language="en-US"
            describedById={summaryId}
          />
        )}
        renderTable={() => <ReadingCurveTable model={curveModel} t={t} />}
      />
    );

    expect(chartHtml).toContain("<h3");
    expect(chartHtml).not.toContain("preserveAspectRatio");
    expect(chartHtml).toContain("70m");
    expect(chartHtml).toContain("35m");
    expect(chartHtml).toContain("0m");
    expect(chartHtml).toContain("11-10");
    expect(chartHtml).toContain("12-09");

    const tableHtml = renderToStaticMarkup(
      <AccessibleChart
        title={t("readingTrend")}
        summary={summary}
        chartLabel={t("chartView")}
        tableLabel={t("tableView")}
        switcherAriaLabel={`${t("readingTrend")} ${t("chartViewSwitcher")}`}
        mode="table"
        renderChart={(summaryId) => (
          <ReadingCurve
            data={SAMPLE_DAILY_STATS}
            model={curveModel}
            t={t}
            language="en-US"
            describedById={summaryId}
          />
        )}
        renderTable={() => <ReadingCurveTable model={curveModel} t={t} />}
      />
    );

    expect(tableHtml).toContain("<table");
    expect(tableHtml).toContain('<th scope="col">Date</th>');
    expect(tableHtml).toContain('<th scope="col">Minutes</th>');
    const rowMatches = tableHtml.match(/<tbody>([\s\S]*?)<\/tbody>/)?.[1].match(/<tr>/g) ?? [];
    expect(rowMatches).toHaveLength(30);
  });
});
