import { useId, useMemo } from "react";
import type { createTranslator } from "../i18n";
import type { DailyReadingStat, LanguageCode } from "../types";
import {
  buildHeatmapData,
  formatHeatmapTooltip,
  getTierTranslationKey,
  HEATMAP_COLS,
  HEATMAP_ROWS,
  type HeatmapDataModel,
  type HeatmapTier
} from "./statsChartUtils";

interface HeatmapCalendarProps {
  data: DailyReadingStat[];
  t: ReturnType<typeof createTranslator>;
  language: LanguageCode;
  describedById?: string;
  model?: HeatmapDataModel;
}

const CELL = 12;
const GAP = 2;
const STEP = CELL + GAP; // 14
const LABEL_HEIGHT = 18;
const SVG_WIDTH = HEATMAP_COLS * STEP;
const SVG_HEIGHT = HEATMAP_ROWS * STEP + LABEL_HEIGHT;

const LEGEND_TIERS: HeatmapTier[] = [0, 1, 2, 3];

export function HeatmapCalendar({
  data,
  t,
  language,
  describedById,
  model
}: HeatmapCalendarProps) {
  const uid = useId();
  const tier1PatternId = `${uid}-hm-tier1`;
  const tier2PatternId = `${uid}-hm-tier2`;

  const resolvedModel = useMemo(
    () => model ?? buildHeatmapData(data, t),
    [data, model, t]
  );

  const cellPresentation = (tier: HeatmapTier) => {
    switch (tier) {
      case 0:
        return {
          fill: "var(--heatmap-tier0-bg)",
          stroke: "var(--heatmap-tier0-border)",
          strokeWidth: 1
        };
      case 1:
        return {
          fill: `url(#${tier1PatternId})`,
          stroke: "var(--heatmap-tier1-border)",
          strokeWidth: 1.15
        };
      case 2:
        return {
          fill: `url(#${tier2PatternId})`,
          stroke: "var(--heatmap-tier2-border)",
          strokeWidth: 1.4
        };
      case 3:
        return {
          fill: "var(--heatmap-tier3-bg)",
          stroke: "var(--heatmap-tier3-border)",
          strokeWidth: 1.4
        };
    }
  };

  return (
    <svg
      className="heatmap-svg"
      width="100%"
      height="auto"
      viewBox={`0 0 ${SVG_WIDTH} ${SVG_HEIGHT}`}
      role="img"
      aria-label={t("heatmapAriaLabel")}
      aria-describedby={describedById}
      style={{ display: "block", width: "100%", height: "auto", minWidth: "520px" }}
    >
      <defs>
        <pattern
          id={tier1PatternId}
          width="5"
          height="5"
          patternUnits="userSpaceOnUse"
        >
          <rect width="5" height="5" fill="var(--heatmap-tier1-bg)" />
          <circle cx="2.5" cy="2.5" r="1.1" fill="var(--heatmap-ink-strong)" />
        </pattern>
        <pattern
          id={tier2PatternId}
          width="5"
          height="5"
          patternUnits="userSpaceOnUse"
          patternTransform="rotate(-45)"
        >
          <rect width="5" height="5" fill="var(--heatmap-tier2-bg)" />
          <line
            x1="0"
            y1="2.5"
            x2="5"
            y2="2.5"
            stroke="var(--heatmap-tier2-stripe)"
            strokeWidth="1.4"
          />
        </pattern>
      </defs>

      {/* Month labels */}
      {resolvedModel.monthLabels.map(({ col, label }) => {
        const alignEnd = col >= HEATMAP_COLS - 2;
        return (
          <text
            key={`month-${col}`}
            x={alignEnd ? SVG_WIDTH : col * STEP}
            y={LABEL_HEIGHT - 4}
            fontSize="10"
            textAnchor={alignEnd ? "end" : "start"}
            fill="var(--md-sys-color-on-surface-variant, var(--reader-muted, #607984))"
          >
            {label}
          </text>
        );
      })}

      {/* Cells */}
      {resolvedModel.cells.map(({ col, row, date, minutes, tier }) => {
        const { fill, stroke, strokeWidth } = cellPresentation(tier);
        const x = col * STEP + 0.5;
        const y = LABEL_HEIGHT + row * STEP + 0.5;
        const size = CELL - 1;
        return (
          <g key={date}>
            <rect
              x={x}
              y={y}
              width={size}
              height={size}
              rx="2.5"
              fill={fill}
              stroke={stroke}
              strokeWidth={strokeWidth}
            >
              <title>{formatHeatmapTooltip(date, minutes, language)}</title>
            </rect>
            {tier === 3 && (
              <rect
                x={x + 2}
                y={y + 2}
                width={size - 4}
                height={size - 4}
                rx="1"
                fill="none"
                stroke="var(--heatmap-tier3-inner)"
                strokeWidth="0.9"
                pointerEvents="none"
              />
            )}
          </g>
        );
      })}
    </svg>
  );
}

export function HeatmapLegend({
  t
}: {
  t: ReturnType<typeof createTranslator>;
}) {
  return (
    <div className="heatmap-legend" aria-label={t("activityLevelColumn")}>
      {LEGEND_TIERS.map((tier) => (
        <span key={tier} className="heatmap-legend-item">
          <span
            className={`heatmap-swatch heatmap-swatch-tier-${tier}`}
            aria-hidden="true"
          />
          <span>{t(getTierTranslationKey(tier))}</span>
        </span>
      ))}
    </div>
  );
}

export function HeatmapTable({
  model,
  t
}: {
  model: HeatmapDataModel;
  t: ReturnType<typeof createTranslator>;
}) {
  return (
    <table className="accessible-chart-table">
      <caption className="sr-only">{t("heatmapTitle")}</caption>
      <thead>
        <tr>
          <th scope="col">{t("dateColumn")}</th>
          <th scope="col">{t("minutesColumn")}</th>
          <th scope="col">{t("activityLevelColumn")}</th>
        </tr>
      </thead>
      <tbody>
        {model.activeRows.length > 0 ? (
          model.activeRows.map((row) => (
            <tr key={row.date}>
              <td>{row.date}</td>
              <td>{row.minutes}</td>
              <td>{t(getTierTranslationKey(row.tier))}</td>
            </tr>
          ))
        ) : (
          <tr>
            <td colSpan={3} className="accessible-chart-table-empty">
              {t("noStats")}
            </td>
          </tr>
        )}
      </tbody>
    </table>
  );
}
