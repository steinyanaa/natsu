import type { createTranslator, TranslationKey } from "../i18n";
import type { DailyReadingStat, LanguageCode } from "../types";

export type HeatmapTier = 0 | 1 | 2 | 3;
export type ChartViewMode = "chart" | "table";

export interface HeatmapCell {
  col: number;
  row: number;
  date: string;
  minutes: number;
  tier: HeatmapTier;
}

export interface HeatmapMonthLabel {
  col: number;
  label: string;
}

export interface HeatmapDataModel {
  cells: HeatmapCell[];
  monthLabels: HeatmapMonthLabel[];
  activeDays: number;
  totalMinutes: number;
  activeRows: { date: string; minutes: number; tier: HeatmapTier }[];
}

export interface ReadingCurveDay {
  date: string;
  minutes: number;
}

export interface ReadingCurveDataModel {
  days: ReadingCurveDay[];
  maxVal: number;
  midVal: number;
  totalMinutes: number;
  peakMinutes: number;
  labelIndices: number[];
}

export const HEATMAP_COLS = 52;
export const HEATMAP_ROWS = 7;
export const CURVE_LABEL_INDICES = [0, 5, 10, 15, 20, 25, 29];

const MONTH_KEYS: TranslationKey[] = [
  "monthJan",
  "monthFeb",
  "monthMar",
  "monthApr",
  "monthMay",
  "monthJun",
  "monthJul",
  "monthAug",
  "monthSep",
  "monthOct",
  "monthNov",
  "monthDec"
];

const TIER_KEYS: Record<HeatmapTier, TranslationKey> = {
  0: "heatmapTier0",
  1: "heatmapTier1",
  2: "heatmapTier2",
  3: "heatmapTier3"
};

export function toDateStr(d: Date): string {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

export function getHeatmapTier(minutes: number): HeatmapTier {
  if (minutes <= 0) return 0;
  if (minutes <= 15) return 1;
  if (minutes <= 45) return 2;
  return 3;
}

export function getMonthTranslationKey(monthIndex: number): TranslationKey {
  return MONTH_KEYS[((monthIndex % 12) + 12) % 12];
}

export function getTierTranslationKey(tier: HeatmapTier): TranslationKey {
  return TIER_KEYS[tier];
}

export function resolveChartViewMode(next: string): ChartViewMode {
  return next === "table" ? "table" : "chart";
}

export function formatHeatmapTooltip(
  date: string,
  minutes: number,
  language: LanguageCode
): string {
  if (language === "ja-JP") {
    return `${date} · ${minutes} 分読書`;
  }
  if (language === "en-US") {
    return `${date} · ${minutes} min read`;
  }
  return `${date} · 读了 ${minutes} 分钟`;
}

export function formatHeatmapSummary(
  activeDays: number,
  totalMinutes: number,
  language: LanguageCode
): string {
  if (language === "ja-JP") {
    return `過去1年間で活動 ${activeDays} 日、合計 ${totalMinutes} 分`;
  }
  if (language === "en-US") {
    const dayWord = activeDays === 1 ? "day" : "days";
    return `Active ${activeDays} ${dayWord} in the past year, ${totalMinutes} min total`;
  }
  return `过去一年活跃 ${activeDays} 天，共 ${totalMinutes} 分钟`;
}

export function formatReadingCurveSummary(
  totalMinutes: number,
  peakMinutes: number,
  language: LanguageCode
): string {
  if (language === "ja-JP") {
    return `過去30日間で合計 ${totalMinutes} 分、1日最大 ${peakMinutes} 分`;
  }
  if (language === "en-US") {
    return `${totalMinutes} min over the last 30 days, peak ${peakMinutes} min/day`;
  }
  return `近 30 天共 ${totalMinutes} 分钟，单日最高 ${peakMinutes} 分钟`;
}

export function buildHeatmapData(
  data: DailyReadingStat[],
  t: ReturnType<typeof createTranslator>,
  referenceDate: Date = new Date()
): HeatmapDataModel {
  const lookup = new Map<string, number>();
  for (const stat of data) {
    lookup.set(stat.date, stat.minutes);
  }

  const today = new Date(referenceDate);
  today.setHours(0, 0, 0, 0);

  const builtCells: HeatmapCell[] = [];
  const colMonth: (number | null)[] = new Array(HEATMAP_COLS).fill(null);
  let activeDays = 0;
  let totalMinutes = 0;
  const activeRows: { date: string; minutes: number; tier: HeatmapTier }[] = [];

  for (let dayIndex = 0; dayIndex < HEATMAP_COLS * HEATMAP_ROWS; dayIndex++) {
    const d = new Date(today);
    d.setDate(today.getDate() - dayIndex);

    const row = d.getDay();
    const col = HEATMAP_COLS - 1 - Math.floor(dayIndex / HEATMAP_ROWS);
    const dateStr = toDateStr(d);
    const minutes = Math.max(0, Math.round(lookup.get(dateStr) ?? 0));
    const tier = getHeatmapTier(minutes);

    builtCells.push({ col, row, date: dateStr, minutes, tier });

    if (minutes > 0) {
      activeDays += 1;
      totalMinutes += minutes;
      activeRows.push({ date: dateStr, minutes, tier });
    }

    if (colMonth[col] === null) {
      colMonth[col] = d.getMonth();
    }
  }

  const builtLabels: HeatmapMonthLabel[] = [];
  for (let c = 1; c < HEATMAP_COLS; c++) {
    if (colMonth[c] !== null && colMonth[c - 1] !== null && colMonth[c] !== colMonth[c - 1]) {
      builtLabels.push({ col: c, label: t(getMonthTranslationKey(colMonth[c] as number)) });
    }
  }
  if (colMonth[0] !== null) {
    builtLabels.unshift({ col: 0, label: t(getMonthTranslationKey(colMonth[0] as number)) });
  }

  return {
    cells: builtCells,
    monthLabels: builtLabels,
    activeDays,
    totalMinutes,
    activeRows
  };
}

export function buildReadingCurveData(
  data: DailyReadingStat[],
  referenceDate: Date = new Date()
): ReadingCurveDataModel {
  const today = new Date(referenceDate);
  today.setHours(0, 0, 0, 0);

  const lookup = new Map<string, number>();
  for (const stat of data) {
    lookup.set(stat.date, stat.minutes);
  }

  const days: ReadingCurveDay[] = [];
  let totalMinutes = 0;
  let peakMinutes = 0;

  for (let i = 29; i >= 0; i--) {
    const d = new Date(today);
    d.setDate(today.getDate() - i);
    const dateStr = toDateStr(d);
    const minutes = Math.max(0, Math.round(lookup.get(dateStr) ?? 0));
    days.push({ date: dateStr, minutes });
    totalMinutes += minutes;
    if (minutes > peakMinutes) {
      peakMinutes = minutes;
    }
  }

  const maxVal = Math.max(30, Math.ceil(peakMinutes / 10) * 10);
  const midVal = Math.round(maxVal / 2);

  return {
    days,
    maxVal,
    midVal,
    totalMinutes,
    peakMinutes,
    labelIndices: CURVE_LABEL_INDICES
  };
}
