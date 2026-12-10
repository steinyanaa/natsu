import { useMemo } from "react";
import type { DailyReadingStat } from "../types";

interface Props {
  data: DailyReadingStat[];
}

const VIEW_WIDTH = 400;
const VIEW_HEIGHT = 100;
const PAD_LEFT = 0;
const PAD_RIGHT = 0;
const PAD_TOP = 8;
const PAD_BOTTOM = 4;

function toDateStr(d: Date): string {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

function xFor(i: number, n: number, chartWidth: number): number {
  return PAD_LEFT + (i / (n - 1)) * chartWidth;
}

function yFor(minutes: number, maxVal: number, chartHeight: number): number {
  return PAD_TOP + chartHeight - (minutes / maxVal) * chartHeight;
}

const LABEL_INDICES = [0, 5, 10, 15, 20, 25, 29];

export function ReadingCurve({ data }: Props) {
  const { points, polygonPoints, days } = useMemo(() => {
    const today = new Date();
    today.setHours(0, 0, 0, 0);

    const lookup = new Map<string, number>();
    for (const stat of data) {
      lookup.set(stat.date, stat.minutes);
    }

    const builtDays: { date: string; minutes: number }[] = [];
    for (let i = 29; i >= 0; i--) {
      const d = new Date(today);
      d.setDate(today.getDate() - i);
      const dateStr = toDateStr(d);
      builtDays.push({ date: dateStr, minutes: lookup.get(dateStr) ?? 0 });
    }

    const rawMax = Math.max(...builtDays.map((d) => d.minutes));
    const maxVal = Math.max(rawMax, 30);
    const chartWidth = VIEW_WIDTH - PAD_LEFT - PAD_RIGHT;
    const chartHeight = VIEW_HEIGHT - PAD_TOP - PAD_BOTTOM;
    const n = builtDays.length;

    const builtPoints = builtDays
      .map((d, i) => `${xFor(i, n, chartWidth)},${yFor(d.minutes, maxVal, chartHeight)}`)
      .join(" ");

    const baselineY = PAD_TOP + chartHeight;
    const firstX = xFor(0, n, chartWidth);
    const lastX = xFor(n - 1, n, chartWidth);
    const builtPolygon =
      `${firstX},${baselineY} ` +
      builtDays.map((d, i) => `${xFor(i, n, chartWidth)},${yFor(d.minutes, maxVal, chartHeight)}`).join(" ") +
      ` ${lastX},${baselineY}`;

    return {
      points: builtPoints,
      polygonPoints: builtPolygon,
      days: builtDays,
    };
  }, [data]);

  return (
    <div className="reading-curve">
      <svg
        className="reading-curve-svg"
        width="100%"
        height={VIEW_HEIGHT}
        viewBox={`0 0 ${VIEW_WIDTH} ${VIEW_HEIGHT}`}
        preserveAspectRatio="none"
        role="img"
        aria-label="Reading trend last 30 days"
        style={{ display: "block" }}
      >
        {/* Filled area */}
        <polygon
          points={polygonPoints}
          fill="var(--md-sys-color-primary, #1565c0)"
          opacity={0.12}
        />

        {/* Line */}
        <polyline
          points={points}
          stroke="var(--md-sys-color-primary, #1565c0)"
          strokeWidth="2"
          vectorEffect="non-scaling-stroke"
          fill="none"
          strokeLinejoin="round"
          strokeLinecap="round"
        />
      </svg>

      {/* X-axis labels rendered as crisp HTML below the scalable SVG */}
      <div className="reading-curve-axis" aria-hidden="true">
        {LABEL_INDICES.map((i, idx) => {
          const label = days[i].date.slice(5);
          const alignClass =
            idx === 0
              ? " reading-curve-label-start"
              : idx === LABEL_INDICES.length - 1
                ? " reading-curve-label-end"
                : "";
          return (
            <span key={i} className={`reading-curve-label${alignClass}`}>
              {label}
            </span>
          );
        })}
      </div>
    </div>
  );
}
