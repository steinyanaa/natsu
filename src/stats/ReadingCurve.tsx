import { useId, useMemo } from "react";
import type { createTranslator } from "../i18n";
import type { DailyReadingStat, LanguageCode } from "../types";
import {
  buildReadingCurveData,
  formatHeatmapTooltip,
  type ReadingCurveDataModel
} from "./statsChartUtils";

interface ReadingCurveProps {
  data: DailyReadingStat[];
  t: ReturnType<typeof createTranslator>;
  language: LanguageCode;
  describedById?: string;
  model?: ReadingCurveDataModel;
}

const VIEW_WIDTH = 840;
const VIEW_HEIGHT = 112;
const PAD_LEFT = 8;
const PAD_RIGHT = 8;
const PAD_TOP = 8;
const PAD_BOTTOM = 8;

function xFor(i: number, n: number, chartWidth: number): number {
  return PAD_LEFT + (i / Math.max(1, n - 1)) * chartWidth;
}

function yFor(minutes: number, maxVal: number, chartHeight: number): number {
  return PAD_TOP + chartHeight - (minutes / Math.max(1, maxVal)) * chartHeight;
}

export function ReadingCurve({
  data,
  t,
  language,
  describedById,
  model
}: ReadingCurveProps) {
  const uid = useId();
  const areaGradientId = `${uid}-curve-area`;

  const resolvedModel = useMemo(
    () => model ?? buildReadingCurveData(data),
    [data, model]
  );

  const { points, polygonPoints, activePoints, gridY } = useMemo(() => {
    const { days, maxVal } = resolvedModel;
    const chartWidth = VIEW_WIDTH - PAD_LEFT - PAD_RIGHT;
    const chartHeight = VIEW_HEIGHT - PAD_TOP - PAD_BOTTOM;
    const n = days.length;

    const coords = days.map((d, i) => ({
      x: xFor(i, n, chartWidth),
      y: yFor(d.minutes, maxVal, chartHeight),
      date: d.date,
      minutes: d.minutes
    }));

    const builtPoints = coords.map((c) => `${c.x},${c.y}`).join(" ");
    const baselineY = PAD_TOP + chartHeight;
    const firstX = xFor(0, n, chartWidth);
    const lastX = xFor(n - 1, n, chartWidth);
    const builtPolygon = `${firstX},${baselineY} ${builtPoints} ${lastX},${baselineY}`;

    return {
      points: builtPoints,
      polygonPoints: builtPolygon,
      activePoints: coords.filter((c) => c.minutes > 0),
      gridY: {
        top: PAD_TOP,
        mid: PAD_TOP + chartHeight / 2,
        bottom: baselineY
      }
    };
  }, [resolvedModel]);

  return (
    <div className="reading-curve-card">
      <div className="reading-curve-plot-row">
        <div className="reading-curve-yaxis" aria-hidden="true">
          <span>{resolvedModel.maxVal}m</span>
          <span>{resolvedModel.midVal}m</span>
          <span>0m</span>
        </div>
        <div className="reading-curve-svg-wrap">
          <svg
            className="reading-curve-svg"
            viewBox={`0 0 ${VIEW_WIDTH} ${VIEW_HEIGHT}`}
            role="img"
            aria-label={t("readingCurveAriaLabel")}
            aria-describedby={describedById}
          >
            <defs>
              <linearGradient id={areaGradientId} x1="0" x2="0" y1="0" y2="1">
                <stop
                  offset="0%"
                  stopColor="var(--heatmap-ink-strong, var(--md-sys-color-primary, #1565c0))"
                  stopOpacity="0.22"
                />
                <stop
                  offset="100%"
                  stopColor="var(--heatmap-ink-strong, var(--md-sys-color-primary, #1565c0))"
                  stopOpacity="0.01"
                />
              </linearGradient>
            </defs>

            {/* Horizontal gridlines */}
            <line
              x1={PAD_LEFT}
              x2={VIEW_WIDTH - PAD_RIGHT}
              y1={gridY.top}
              y2={gridY.top}
              className="reading-curve-gridline"
              strokeDasharray="3 3"
            />
            <line
              x1={PAD_LEFT}
              x2={VIEW_WIDTH - PAD_RIGHT}
              y1={gridY.mid}
              y2={gridY.mid}
              className="reading-curve-gridline"
              strokeDasharray="3 3"
            />
            <line
              x1={PAD_LEFT}
              x2={VIEW_WIDTH - PAD_RIGHT}
              y1={gridY.bottom}
              y2={gridY.bottom}
              className="reading-curve-baseline"
            />

            {/* Filled area */}
            <polygon points={polygonPoints} fill={`url(#${areaGradientId})`} />

            {/* Line */}
            <polyline
              points={points}
              stroke="var(--heatmap-ink-strong, var(--md-sys-color-primary, #1565c0))"
              strokeWidth="2.2"
              vectorEffect="non-scaling-stroke"
              fill="none"
              strokeLinejoin="round"
              strokeLinecap="round"
            />

            {/* Active data point markers */}
            {activePoints.map((pt) => {
              const isPeak = pt.minutes === resolvedModel.peakMinutes && pt.minutes > 0;
              return (
                <circle
                  key={pt.date}
                  cx={pt.x}
                  cy={pt.y}
                  r={isPeak ? 4 : 3.2}
                  fill={
                    isPeak
                      ? "var(--heatmap-ink-strong, var(--md-sys-color-primary, #1565c0))"
                      : "var(--md-sys-color-surface, #ffffff)"
                  }
                  stroke={
                    isPeak
                      ? "var(--md-sys-color-surface, #ffffff)"
                      : "var(--heatmap-ink-strong, var(--md-sys-color-primary, #1565c0))"
                  }
                  strokeWidth={isPeak ? 1.8 : 2}
                >
                  <title>{formatHeatmapTooltip(pt.date, pt.minutes, language)}</title>
                </circle>
              );
            })}
          </svg>
        </div>
      </div>

      {/* Crisp HTML X-axis date labels outside the SVG */}
      <div className="reading-curve-xaxis" aria-hidden="true">
        {resolvedModel.labelIndices.map((idx, pos) => {
          const day = resolvedModel.days[idx];
          if (!day) return null;
          const alignClass =
            pos === 0
              ? " reading-curve-label-start"
              : pos === resolvedModel.labelIndices.length - 1
                ? " reading-curve-label-end"
                : "";
          return (
            <span key={day.date} className={`reading-curve-label${alignClass}`}>
              {day.date.slice(5)}
            </span>
          );
        })}
      </div>
    </div>
  );
}

export function ReadingCurveTable({
  model,
  t
}: {
  model: ReadingCurveDataModel;
  t: ReturnType<typeof createTranslator>;
}) {
  return (
    <table className="accessible-chart-table">
      <caption className="sr-only">{t("readingTrend")}</caption>
      <thead>
        <tr>
          <th scope="col">{t("dateColumn")}</th>
          <th scope="col">{t("minutesColumn")}</th>
        </tr>
      </thead>
      <tbody>
        {model.days.map((day) => (
          <tr key={day.date}>
            <td>{day.date}</td>
            <td>{day.minutes}</td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}
