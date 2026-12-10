import {
  argbFromHex,
  blueFromArgb,
  Contrast,
  greenFromArgb,
  Hct,
  hexFromArgb,
  MaterialDynamicColors,
  redFromArgb,
  SchemeTonalSpot
} from "@material/material-color-utilities";
import type { ReaderPreferences, ThemeCustomColors } from "./types";
import { themeOptions } from "./themes";

const fallbackSeed = "#35a7d8";
const LIGHT_STREAK_COLOR = "#b23c00";
const DARK_STREAK_COLOR = "#ffb599";

const mdc = new MaterialDynamicColors();

function safeHex(value: string | undefined, fallback: string): string {
  const trimmed = value?.trim() ?? "";
  return /^#[0-9a-f]{6}$/i.test(trimmed) ? trimmed : fallback;
}

function colorMix(color: string, alpha: number): string {
  return `rgb(from ${color} r g b / ${alpha})`;
}

function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

function rgbChannels(argb: number): string {
  return `${redFromArgb(argb)} ${greenFromArgb(argb)} ${blueFromArgb(argb)}`;
}

function hctWithTone(hct: Hct, tone: number, maxChroma?: number): number {
  const chroma = maxChroma === undefined ? hct.chroma : Math.min(hct.chroma, maxChroma);
  return Hct.from(hct.hue, chroma, clamp(tone, 0, 100)).toInt();
}

function ensureContrastTone(
  baseTone: number,
  targetTone: number,
  minRatio: number,
  preferDarker: boolean
): number {
  if (Contrast.ratioOfTones(baseTone, targetTone) >= minRatio) {
    return targetTone;
  }

  const primaryTry = preferDarker
    ? Contrast.darker(baseTone, minRatio)
    : Contrast.lighter(baseTone, minRatio);
  if (primaryTry >= 0) {
    return primaryTry;
  }

  const fallbackTry = preferDarker
    ? Contrast.lighter(baseTone, minRatio)
    : Contrast.darker(baseTone, minRatio);
  if (fallbackTry >= 0) {
    return fallbackTry;
  }

  return preferDarker ? 0 : 100;
}

function resolveOnColorTone(backgroundTone: number, minRatio: number): number {
  const lighter = Contrast.lighter(backgroundTone, minRatio);
  const darker = Contrast.darker(backgroundTone, minRatio);

  if (lighter >= 0 && darker >= 0) {
    const lightRatio = Contrast.ratioOfTones(backgroundTone, 100);
    const darkRatio = Contrast.ratioOfTones(backgroundTone, 0);
    return lightRatio >= darkRatio ? Math.max(lighter, 96) : Math.min(darker, 14);
  }
  if (lighter >= 0) {
    return Math.max(lighter, 96);
  }
  if (darker >= 0) {
    return Math.min(darker, 14);
  }
  return backgroundTone >= 50 ? 0 : 100;
}

function modeIsDark(preferences: ReaderPreferences, systemPrefersDark: boolean): boolean {
  if (preferences.themeMode === "dark") {
    return true;
  }

  if (preferences.themeMode === "light") {
    return false;
  }

  return systemPrefersDark;
}

function seedForPreferences(preferences: ReaderPreferences): string {
  if (preferences.themeSource === "seed") {
    return safeHex(preferences.themeSeedColor, fallbackSeed);
  }

  if (preferences.themeSource === "custom") {
    return safeHex(preferences.customColors.primary, fallbackSeed);
  }

  return themeOptions.find((theme) => theme.id === preferences.theme)?.seed ?? fallbackSeed;
}

function customColorsForPreferences(preferences: ReaderPreferences): ThemeCustomColors {
  return {
    primary: safeHex(preferences.customColors.primary, fallbackSeed),
    secondary: safeHex(preferences.customColors.secondary, "#ffc4d6"),
    tertiary: safeHex(preferences.customColors.tertiary, "#ffe27a"),
    surface: safeHex(preferences.customColors.surface, "#f7fcff")
  };
}

export function resolveSeed(preferences: ReaderPreferences, seedOverride?: string): string {
  const trimmed = seedOverride?.trim() ?? "";
  if (/^#[0-9a-f]{6}$/i.test(trimmed)) {
    return trimmed;
  }
  return seedForPreferences(preferences);
}

export function applyReaderTheme(
  root: HTMLElement,
  preferences: ReaderPreferences,
  systemPrefersDark: boolean,
  seedOverride?: string
) {
  const isDark = modeIsDark(preferences, systemPrefersDark);
  const trimmedOverride = seedOverride?.trim() ?? "";
  const usingOverride = /^#[0-9a-f]{6}$/i.test(trimmedOverride);
  const seed = resolveSeed(preferences, seedOverride);
  const scheme = new SchemeTonalSpot(Hct.fromInt(argbFromHex(seed)), isDark, 0.0);

  let primaryArgb = mdc.primary().getArgb(scheme);
  let onPrimaryArgb = mdc.onPrimary().getArgb(scheme);
  let secondaryArgb = mdc.secondary().getArgb(scheme);
  let secondaryContainerArgb = mdc.secondaryContainer().getArgb(scheme);
  let tertiaryArgb = mdc.tertiary().getArgb(scheme);
  let surfaceArgb = mdc.surface().getArgb(scheme);
  let backgroundArgb = mdc.background().getArgb(scheme);
  let onSurfaceArgb = mdc.onSurface().getArgb(scheme);
  let surfaceVariantArgb = mdc.surfaceVariant().getArgb(scheme);
  let onSurfaceVariantArgb = mdc.onSurfaceVariant().getArgb(scheme);
  let surfaceContainerLowestArgb = mdc.surfaceContainerLowest().getArgb(scheme);
  let surfaceContainerArgb = mdc.surfaceContainer().getArgb(scheme);
  let surfaceContainerHighArgb = mdc.surfaceContainerHigh().getArgb(scheme);
  let surfaceContainerHighestArgb = mdc.surfaceContainerHighest().getArgb(scheme);
  let outlineArgb = mdc.outline().getArgb(scheme);
  let outlineVariantArgb = mdc.outlineVariant().getArgb(scheme);
  let errorArgb = mdc.error().getArgb(scheme);
  let inverseSurfaceArgb = mdc.inverseSurface().getArgb(scheme);
  let inverseOnSurfaceArgb = mdc.inverseOnSurface().getArgb(scheme);
  let streakArgb = argbFromHex(isDark ? DARK_STREAK_COLOR : LIGHT_STREAK_COLOR);

  if (preferences.themeSource === "custom" && !usingOverride) {
    const custom = customColorsForPreferences(preferences);
    const surfaceHct = Hct.fromInt(argbFromHex(custom.surface));
    const primaryHct = Hct.fromInt(argbFromHex(custom.primary));
    const secondaryHct = Hct.fromInt(argbFromHex(custom.secondary));
    const tertiaryHct = Hct.fromInt(argbFromHex(custom.tertiary));

    const surfaceChroma = Math.min(surfaceHct.chroma, 12);
    const surfaceTone = isDark
      ? clamp(surfaceHct.tone, 6, 14)
      : clamp(surfaceHct.tone, 92, 99);

    const lowestTone = isDark ? Math.max(2, surfaceTone - 4) : 100;
    const containerTone = isDark ? surfaceTone + 5 : Math.max(88, surfaceTone - 4);
    const containerHighTone = isDark ? surfaceTone + 10 : Math.max(84, surfaceTone - 8);
    const containerHighestTone = isDark ? surfaceTone + 14 : Math.max(80, surfaceTone - 12);

    surfaceArgb = hctWithTone(surfaceHct, surfaceTone, surfaceChroma);
    backgroundArgb = surfaceArgb;
    surfaceContainerLowestArgb = hctWithTone(surfaceHct, lowestTone, surfaceChroma);
    surfaceContainerArgb = hctWithTone(surfaceHct, containerTone, surfaceChroma);
    surfaceContainerHighArgb = hctWithTone(surfaceHct, containerHighTone, surfaceChroma);
    surfaceContainerHighestArgb = hctWithTone(surfaceHct, containerHighestTone, surfaceChroma);
    surfaceVariantArgb = hctWithTone(
      surfaceHct,
      isDark ? containerHighestTone + 4 : containerHighestTone - 2,
      Math.min(surfaceHct.chroma, 16)
    );

    const onSurfaceTone = ensureContrastTone(
      containerHighTone,
      isDark ? 92 : 12,
      11.0,
      !isDark
    );
    const onSurfaceVariantTone = ensureContrastTone(
      containerHighestTone,
      isDark ? 80 : 30,
      4.8,
      !isDark
    );
    const outlineTone = ensureContrastTone(
      containerTone,
      isDark ? 60 : 50,
      3.3,
      !isDark
    );
    const outlineVariantTone = isDark
      ? clamp(containerHighestTone + 10, 26, 42)
      : clamp(containerHighestTone - 10, 68, 82);

    onSurfaceArgb = hctWithTone(surfaceHct, onSurfaceTone, Math.min(surfaceHct.chroma, 8));
    onSurfaceVariantArgb = hctWithTone(surfaceHct, onSurfaceVariantTone, Math.min(surfaceHct.chroma, 12));
    outlineArgb = hctWithTone(surfaceHct, outlineTone, Math.min(surfaceHct.chroma, 10));
    outlineVariantArgb = hctWithTone(surfaceHct, outlineVariantTone, Math.min(surfaceHct.chroma, 10));

    // Clamp primary tone so it meets >= 4.5:1 against all container tiers and >= 4.5:1 against onPrimary
    let primaryTone = ensureContrastTone(
      containerHighestTone,
      primaryHct.tone,
      4.7,
      !isDark
    );
    primaryTone = isDark ? clamp(primaryTone, 70, 88) : clamp(primaryTone, 22, 46);
    if (Contrast.ratioOfTones(containerHighestTone, primaryTone) < 4.6) {
      primaryTone = ensureContrastTone(containerHighestTone, primaryTone, 4.7, !isDark);
    }
    primaryArgb = hctWithTone(primaryHct, primaryTone);
    const resolvedPrimaryTone = Hct.fromInt(primaryArgb).tone;
    const onPrimaryTone = resolveOnColorTone(resolvedPrimaryTone, 4.7);
    onPrimaryArgb = hctWithTone(primaryHct, onPrimaryTone, Math.min(primaryHct.chroma, 10));

    secondaryArgb = hctWithTone(
      secondaryHct,
      ensureContrastTone(containerTone, secondaryHct.tone, 4.6, !isDark)
    );
    secondaryContainerArgb = hctWithTone(
      secondaryHct,
      isDark ? 26 : 88,
      Math.min(secondaryHct.chroma, 28)
    );
    tertiaryArgb = hctWithTone(
      tertiaryHct,
      ensureContrastTone(containerTone, tertiaryHct.tone, 4.6, !isDark)
    );

    const errorHct = Hct.fromInt(errorArgb);
    errorArgb = hctWithTone(
      errorHct,
      ensureContrastTone(containerHighTone, errorHct.tone, 4.7, !isDark)
    );

    const streakHct = Hct.fromInt(streakArgb);
    streakArgb = hctWithTone(
      streakHct,
      ensureContrastTone(containerTone, streakHct.tone, 4.7, !isDark)
    );

    inverseSurfaceArgb = hctWithTone(surfaceHct, isDark ? 90 : 20, Math.min(surfaceHct.chroma, 8));
    inverseOnSurfaceArgb = hctWithTone(surfaceHct, isDark ? 18 : 95, Math.min(surfaceHct.chroma, 8));
  }

  const primary = hexFromArgb(primaryArgb);
  const onPrimary = hexFromArgb(onPrimaryArgb);
  const secondary = hexFromArgb(secondaryArgb);
  const secondaryContainer = hexFromArgb(secondaryContainerArgb);
  const tertiary = hexFromArgb(tertiaryArgb);
  const surface = hexFromArgb(surfaceArgb);
  const background = hexFromArgb(backgroundArgb);
  const onSurface = hexFromArgb(onSurfaceArgb);
  const surfaceVariant = hexFromArgb(surfaceVariantArgb);
  const onSurfaceVariant = hexFromArgb(onSurfaceVariantArgb);
  const surfaceContainerLowest = hexFromArgb(surfaceContainerLowestArgb);
  const surfaceContainer = hexFromArgb(surfaceContainerArgb);
  const surfaceContainerHigh = hexFromArgb(surfaceContainerHighArgb);
  const surfaceContainerHighest = hexFromArgb(surfaceContainerHighestArgb);
  const outline = hexFromArgb(outlineArgb);
  const outlineVariant = hexFromArgb(outlineVariantArgb);
  const error = hexFromArgb(errorArgb);
  const inverseSurface = hexFromArgb(inverseSurfaceArgb);
  const inverseOnSurface = hexFromArgb(inverseOnSurfaceArgb);
  const streakColor = hexFromArgb(streakArgb);

  root.dataset.theme = preferences.theme;
  root.dataset.themeMode = isDark ? "dark" : "light";
  root.style.setProperty("color-scheme", isDark ? "dark" : "light");

  // Material 3 color tokens (19 tokens)
  root.style.setProperty("--md-sys-color-primary", primary);
  root.style.setProperty("--md-sys-color-on-primary", onPrimary);
  root.style.setProperty("--md-sys-color-primary-rgb", rgbChannels(primaryArgb));
  root.style.setProperty("--md-sys-color-secondary", secondary);
  root.style.setProperty("--md-sys-color-secondary-container", secondaryContainer);
  root.style.setProperty("--md-sys-color-tertiary", tertiary);
  root.style.setProperty("--md-sys-color-surface", surface);
  root.style.setProperty("--md-sys-color-on-surface", onSurface);
  root.style.setProperty("--md-sys-color-surface-variant", surfaceVariant);
  root.style.setProperty("--md-sys-color-on-surface-variant", onSurfaceVariant);
  root.style.setProperty("--md-sys-color-surface-container-lowest", surfaceContainerLowest);
  root.style.setProperty("--md-sys-color-surface-container", surfaceContainer);
  root.style.setProperty("--md-sys-color-surface-container-high", surfaceContainerHigh);
  root.style.setProperty("--md-sys-color-surface-container-highest", surfaceContainerHighest);
  root.style.setProperty("--md-sys-color-outline", outline);
  root.style.setProperty("--md-sys-color-outline-variant", outlineVariant);
  root.style.setProperty("--md-sys-color-error", error);
  root.style.setProperty("--md-sys-color-inverse-surface", inverseSurface);
  root.style.setProperty("--md-sys-color-inverse-on-surface", inverseOnSurface);

  // Semantic app tokens
  root.style.setProperty("--natsu-streak-color", streakColor);

  // Reader & glass tokens
  root.style.setProperty("--reader-bg", background);
  root.style.setProperty("--reader-ink", onSurface);
  root.style.setProperty("--reader-muted", onSurfaceVariant);
  root.style.setProperty("--reader-accent", primary);
  root.style.setProperty("--reader-warm", tertiary);
  root.style.setProperty("--reader-paper", surface);
  root.style.setProperty("--cover-shade", isDark ? "rgb(4 7 11 / 82%)" : "rgb(15 39 48 / 78%)");
  root.style.setProperty(
    "--glass-bg",
    isDark ? colorMix(surface, 0.72) : colorMix(surface, 0.66)
  );
  root.style.setProperty(
    "--glass-line",
    isDark ? colorMix(outlineVariant, 0.72) : colorMix(outlineVariant, 0.86)
  );
  root.style.setProperty(
    "--glass-highlight",
    isDark
      ? "linear-gradient(135deg, rgb(255 255 255 / 12%), transparent 48%)"
      : "linear-gradient(135deg, rgb(255 255 255 / 45%), transparent 48%)"
  );
}
