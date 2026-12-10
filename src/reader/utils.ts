import type { ReaderFontFamily, ReaderPreferences, ReaderProgress } from "../types";

const fontStacks: Record<ReaderFontFamily, string> = {
  "serif-cn": '"Noto Serif SC", "Source Han Serif SC", "SimSun", "Songti SC", Georgia, serif',
  "anthropic-sans": '"Anthropic Sans", "Inter", "Segoe UI", "Noto Sans SC", sans-serif',
  sans: '"Segoe UI", "Microsoft YaHei UI", "Noto Sans SC", "Hiragino Sans", Arial, sans-serif',
  kai: '"KaiTi", "STKaiti", "Kaiti SC", "DFKai-SB", "Noto Serif SC", serif',
  "jp-serif":
    '"Yu Mincho", "Yu Mincho Demibold", "MS PMincho", "MS Mincho", "BIZ UDPMincho", "Hiragino Mincho ProN", "SimSun", serif',
  "serif-en": 'Georgia, "Times New Roman", "Noto Serif SC", serif',
  custom: ""
};

export function readerFontStack(preferences: ReaderPreferences): string {
  if (preferences.fontFamily === "custom" && preferences.customFontStack.trim()) {
    return `${preferences.customFontStack}, ${fontStacks["serif-cn"]}`;
  }

  return fontStacks[preferences.fontFamily] || fontStacks["serif-cn"];
}

const EDITABLE_TARGET_SELECTOR = "input, textarea, select, [contenteditable='true']";

const INTERACTIVE_TARGET_SELECTOR = [
  EDITABLE_TARGET_SELECTOR,
  "button",
  "a[href]",
  "[role='button']",
  "[role='radio']",
  "[role='slider']",
  "[role='menuitem']",
  "[role='menuitemcheckbox']",
  "[role='checkbox']",
  "[role='switch']"
].join(", ");

function hasClosest(target: EventTarget | null): target is Element {
  return (
    typeof target === "object" &&
    target !== null &&
    "closest" in target &&
    typeof (target as { closest?: unknown }).closest === "function"
  );
}

export function editableEventTarget(target: EventTarget | null): boolean {
  if (!hasClosest(target)) {
    return false;
  }

  return Boolean(target.closest(EDITABLE_TARGET_SELECTOR));
}

export function interactiveEventTarget(target: EventTarget | null): boolean {
  if (!hasClosest(target)) {
    return false;
  }

  return Boolean(target.closest(INTERACTIVE_TARGET_SELECTOR));
}

export function nowProgress(progress: Omit<ReaderProgress, "updatedAt">): ReaderProgress {
  return {
    ...progress,
    percent: Number.isFinite(progress.percent) ? progress.percent : 0,
    updatedAt: new Date().toISOString()
  };
}

/** Formats reading progress as a clamped whole-percent string, e.g. "73%". */
export function percentLabel(progress?: ReaderProgress): string {
  if (!progress) {
    return "0%";
  }
  return `${Math.max(0, Math.min(100, Math.round(progress.percent * 100)))}%`;
}
