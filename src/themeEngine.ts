import {
  argbFromHex,
  Contrast,
  Hct,
  hexFromArgb
} from "@material/material-color-utilities";
import type { ReaderPreferences, ThemeCustomColors } from "./types";
import { themeOptions } from "./themes";
import {
  applyCoverTintToTokens,
  blendHex,
  clampCoverTintHex,
  contrastRatio,
  getPresetTokens,
  GLASS_ELEVATION_TIERS,
  hexToRgb,
  relativeLuminance,
  type ClampedCoverTint,
  type NatsuColorTokens
} from "./designSystem";

export { contrastRatio, relativeLuminance };

const fallbackSeed = "#35a7d8";
const LIGHT_STREAK_COLOR = "#b23c00";
const DARK_STREAK_COLOR = "#ffb599";

function safeHex(value: string | undefined, fallback: string): string {
  const trimmed = value?.trim() ?? "";
  return /^#[0-9a-f]{6}$/i.test(trimmed) ? trimmed : fallback;
}

function rgbaColor(hex: string, alpha: number): string {
  return `rgb(from ${hex} r g b / ${alpha})`;
}

function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

function rgbChannels(hex: string): string {
  const { r, g, b } = hexToRgb(hex);
  return `${r} ${g} ${b}`;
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

function ensureDarkDialogContrast(tokens: NatsuColorTokens): NatsuColorTokens {
  if (!tokens.isDark || contrastRatio(tokens.primaryInk, tokens.elevatedOverlayHigh) >= 11) {
    return tokens;
  }
  const overlayTone = Hct.fromInt(argbFromHex(tokens.elevatedOverlayHigh)).tone;
  const inkHct = Hct.fromInt(argbFromHex(tokens.primaryInk));
  const adjustedTone = ensureContrastTone(overlayTone, inkHct.tone, 11.2, false);
  return {
    ...tokens,
    primaryInk: hexFromArgb(hctWithTone(inkHct, adjustedTone, Math.min(inkHct.chroma, 8)))
  };
}

function buildContrastEnforcedCustomTokens(
  custom: ThemeCustomColors,
  isDark: boolean,
  baseErrorHex: string
): NatsuColorTokens {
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

  const surfaceArgb = hctWithTone(surfaceHct, surfaceTone, surfaceChroma);
  const surfaceContainerLowestArgb = hctWithTone(surfaceHct, lowestTone, surfaceChroma);
  const surfaceContainerArgb = hctWithTone(surfaceHct, containerTone, surfaceChroma);
  const surfaceContainerHighArgb = hctWithTone(surfaceHct, containerHighTone, surfaceChroma);
  const surfaceContainerHighestArgb = hctWithTone(surfaceHct, containerHighestTone, surfaceChroma);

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

  const onSurfaceArgb = hctWithTone(surfaceHct, onSurfaceTone, Math.min(surfaceHct.chroma, 8));
  const onSurfaceVariantArgb = hctWithTone(surfaceHct, onSurfaceVariantTone, Math.min(surfaceHct.chroma, 12));
  const outlineArgb = hctWithTone(surfaceHct, outlineTone, Math.min(surfaceHct.chroma, 10));
  const outlineVariantArgb = hctWithTone(surfaceHct, outlineVariantTone, Math.min(surfaceHct.chroma, 10));

  // Preserve custom.primary verbatim if it already satisfies all WCAG 2.2 AA contrast ratios;
  // otherwise clamp its tone to meet >= 4.5:1 against surface/container tiers and >= 4.5:1 against onPrimary.
  const surfaceHex = hexFromArgb(surfaceArgb);
  const surfaceContainerHex = hexFromArgb(surfaceContainerArgb);
  const surfaceContainerHighHex = hexFromArgb(surfaceContainerHighArgb);
  const surfaceContainerHighestHex = hexFromArgb(surfaceContainerHighestArgb);

  const rawOnPrimaryTone = resolveOnColorTone(primaryHct.tone, 4.7);
  const rawOnPrimaryHex = hexFromArgb(
    hctWithTone(primaryHct, rawOnPrimaryTone, Math.min(primaryHct.chroma, 10))
  );
  const rawPrimaryPasses =
    contrastRatio(custom.primary, surfaceHex) >= 4.5 &&
    contrastRatio(custom.primary, surfaceContainerHex) >= 4.5 &&
    contrastRatio(custom.primary, surfaceContainerHighHex) >= 3.0 &&
    contrastRatio(custom.primary, surfaceContainerHighestHex) >= 3.0 &&
    contrastRatio(rawOnPrimaryHex, custom.primary) >= 4.5;

  let primaryHex: string;
  let onPrimaryHex: string;
  if (rawPrimaryPasses) {
    primaryHex = custom.primary;
    onPrimaryHex = rawOnPrimaryHex;
  } else {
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
    const primaryArgb = hctWithTone(primaryHct, primaryTone);
    const resolvedPrimaryTone = Hct.fromInt(primaryArgb).tone;
    const onPrimaryTone = resolveOnColorTone(resolvedPrimaryTone, 4.7);
    const onPrimaryArgb = hctWithTone(primaryHct, onPrimaryTone, Math.min(primaryHct.chroma, 10));
    primaryHex = hexFromArgb(primaryArgb);
    onPrimaryHex = hexFromArgb(onPrimaryArgb);
  }

  const secondaryArgb = hctWithTone(
    secondaryHct,
    ensureContrastTone(containerTone, secondaryHct.tone, 4.6, !isDark)
  );
  const secondaryContainerArgb = hctWithTone(
    secondaryHct,
    isDark ? 26 : 88,
    Math.min(secondaryHct.chroma, 28)
  );
  const tertiaryArgb = hctWithTone(
    tertiaryHct,
    ensureContrastTone(containerTone, tertiaryHct.tone, 4.6, !isDark)
  );

  const errorHct = Hct.fromInt(argbFromHex(baseErrorHex));
  const errorArgb = hctWithTone(
    errorHct,
    ensureContrastTone(containerHighTone, errorHct.tone, 4.7, !isDark)
  );

  const inverseSurfaceArgb = hctWithTone(surfaceHct, isDark ? 90 : 20, Math.min(surfaceHct.chroma, 8));
  const inverseOnSurfaceArgb = hctWithTone(surfaceHct, isDark ? 18 : 95, Math.min(surfaceHct.chroma, 8));

  return {
    isDark,
    canvasBackground: surfaceHex,
    paperSurface: surfaceHex,
    primaryInk: hexFromArgb(onSurfaceArgb),
    mutedInk: hexFromArgb(onSurfaceVariantArgb),
    accent: primaryHex,
    onAccent: onPrimaryHex,
    secondaryTint: hexFromArgb(secondaryArgb),
    tertiaryWarm: hexFromArgb(tertiaryArgb),
    hairlineSeparator: hexFromArgb(outlineVariantArgb),
    outline: hexFromArgb(outlineArgb),
    elevatedOverlay: surfaceContainerHex,
    elevatedOverlayHigh: surfaceContainerHighHex,
    elevatedOverlayHighest: surfaceContainerHighestHex,
    surfaceContainerLowest: hexFromArgb(surfaceContainerLowestArgb),
    secondaryContainer: hexFromArgb(secondaryContainerArgb),
    inverseSurface: hexFromArgb(inverseSurfaceArgb),
    inverseOnSurface: hexFromArgb(inverseOnSurfaceArgb),
    error: hexFromArgb(errorArgb)
  };
}

function resolveStreakColor(tokens: NatsuColorTokens): string {
  const baseHex = tokens.isDark ? DARK_STREAK_COLOR : LIGHT_STREAK_COLOR;
  if (
    contrastRatio(baseHex, tokens.paperSurface) >= 4.5 &&
    contrastRatio(baseHex, tokens.elevatedOverlay) >= 4.5
  ) {
    return baseHex;
  }
  const containerTone = Hct.fromInt(argbFromHex(tokens.elevatedOverlay)).tone;
  const streakHct = Hct.fromInt(argbFromHex(baseHex));
  const adjustedTone = ensureContrastTone(containerTone, streakHct.tone, 4.7, !tokens.isDark);
  return hexFromArgb(hctWithTone(streakHct, adjustedTone));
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

export function computeFocusTokens(
  primary: string,
  background: string,
  surfaceContainer: string,
  isDark: boolean
): { color: string; halo: string } {
  const bgLum = relativeLuminance(background);
  const preferLightRing = bgLum < 0.18 || (isDark && bgLum < 0.35);
  const targets = [background, surfaceContainer];
  const minContrast = (candidate: string, halo: string) =>
    Math.min(contrastRatio(candidate, halo), ...targets.map((bg) => contrastRatio(candidate, bg)));

  const resolveDirection = (lightRing: boolean) => {
    const halo = lightRing
      ? (bgLum <= 0.05 ? background : "#0b0e14")
      : (bgLum >= 0.85 ? background : "#ffffff");
    const targetHex = lightRing ? "#ffffff" : "#000000";

    if (minContrast(primary, halo) >= 4.5) {
      return { color: primary, halo, score: minContrast(primary, halo) };
    }

    for (let step = 1; step <= 20; step += 1) {
      const candidate = blendHex(primary, targetHex, step / 20);
      const score = minContrast(candidate, halo);
      if (score >= 4.5) {
        return { color: candidate, halo, score };
      }
    }

    return { color: targetHex, halo, score: minContrast(targetHex, halo) };
  };

  const preferred = resolveDirection(preferLightRing);
  if (preferred.score >= 3.0) {
    return { color: preferred.color, halo: preferred.halo };
  }

  const alternate = resolveDirection(!preferLightRing);
  const best = alternate.score > preferred.score ? alternate : preferred;
  return { color: best.color, halo: best.halo };
}

export function resolveThemeTokens(
  preferences: ReaderPreferences,
  systemPrefersDark: boolean,
  seedOverride?: string
): { tokens: NatsuColorTokens; coverTint?: ClampedCoverTint } {
  const isDark = modeIsDark(preferences, systemPrefersDark);
  const trimmedOverride = seedOverride?.trim() ?? "";
  const usingOverride = /^#[0-9a-f]{6}$/i.test(trimmedOverride);
  const tokens = getPresetTokens(preferences.theme, isDark);

  if (usingOverride) {
    const coverTint = clampCoverTintHex(trimmedOverride, isDark);
    return {
      tokens: ensureDarkDialogContrast(applyCoverTintToTokens(tokens, coverTint)),
      coverTint
    };
  }

  if (preferences.themeSource === "seed") {
    const clamped = clampCoverTintHex(safeHex(preferences.themeSeedColor, fallbackSeed), isDark);
    return {
      tokens: ensureDarkDialogContrast(applyCoverTintToTokens(tokens, clamped)),
      coverTint: clamped
    };
  }

  if (preferences.themeSource === "custom") {
    const custom = customColorsForPreferences(preferences);
    return {
      tokens: buildContrastEnforcedCustomTokens(custom, isDark, tokens.error)
    };
  }

  return { tokens };
}

export function applyReaderTheme(
  root: HTMLElement,
  preferences: ReaderPreferences,
  systemPrefersDark: boolean,
  seedOverride?: string
) {
  const { tokens, coverTint } = resolveThemeTokens(preferences, systemPrefersDark, seedOverride);
  const isDark = tokens.isDark;
  const tintHex = coverTint?.glassTintHex ?? tokens.accent;
  const streakColor = resolveStreakColor(tokens);
  const focusTokens = computeFocusTokens(
    tokens.accent,
    tokens.canvasBackground,
    tokens.elevatedOverlay,
    isDark
  );

  root.dataset.theme = preferences.theme;
  root.dataset.themeMode = isDark ? "dark" : "light";
  root.style.setProperty("color-scheme", isDark ? "dark" : "light");
  // Complete 19-token Material / semantic surface set (zero undefined tokens)
  root.style.setProperty("--md-sys-color-primary", tokens.accent);
  root.style.setProperty("--md-sys-color-primary-rgb", rgbChannels(tokens.accent));
  root.style.setProperty("--md-sys-color-on-primary", tokens.onAccent);
  root.style.setProperty("--md-sys-color-secondary", tokens.secondaryTint);
  root.style.setProperty("--md-sys-color-secondary-container", tokens.secondaryContainer);
  root.style.setProperty("--md-sys-color-tertiary", tokens.tertiaryWarm);
  root.style.setProperty("--md-sys-color-surface", tokens.paperSurface);
  root.style.setProperty("--md-sys-color-surface-variant", tokens.elevatedOverlayHighest);
  root.style.setProperty("--md-sys-color-surface-container-lowest", tokens.surfaceContainerLowest);
  root.style.setProperty("--md-sys-color-surface-container", tokens.elevatedOverlay);
  root.style.setProperty("--md-sys-color-surface-container-high", tokens.elevatedOverlayHigh);
  root.style.setProperty("--md-sys-color-surface-container-highest", tokens.elevatedOverlayHighest);
  root.style.setProperty("--md-sys-color-on-surface", tokens.primaryInk);
  root.style.setProperty("--md-sys-color-on-surface-variant", tokens.mutedInk);
  root.style.setProperty("--md-sys-color-outline", tokens.outline);
  root.style.setProperty("--md-sys-color-outline-variant", tokens.hairlineSeparator);
  root.style.setProperty("--md-sys-color-inverse-surface", tokens.inverseSurface);
  root.style.setProperty("--md-sys-color-inverse-on-surface", tokens.inverseOnSurface);
  root.style.setProperty("--md-sys-color-error", tokens.error);

  // Semantic app tokens
  root.style.setProperty("--natsu-streak-color", streakColor);

  // Reader semantic tokens
  root.style.setProperty("--reader-bg", tokens.canvasBackground);
  root.style.setProperty("--reader-ink", tokens.primaryInk);
  root.style.setProperty("--reader-muted", tokens.mutedInk);
  root.style.setProperty("--reader-accent", tokens.accent);
  root.style.setProperty("--reader-warm", tokens.tertiaryWarm);
  root.style.setProperty("--reader-paper", tokens.paperSurface);
  root.style.setProperty("--focus-ring-color", focusTokens.color);
  root.style.setProperty("--focus-ring-halo", focusTokens.halo);
  root.style.setProperty("--cover-shade", isDark ? "rgb(4 7 11 / 82%)" : "rgb(15 39 48 / 78%)");

  // Four semantic Liquid Glass elevation tiers
  const chrome = GLASS_ELEVATION_TIERS.navigationChrome;
  const toolbar = GLASS_ELEVATION_TIERS.floatingToolbar;
  const sheet = GLASS_ELEVATION_TIERS.inspectorSheet;
  const modal = GLASS_ELEVATION_TIERS.modalDialog;

  const chromeTintAlpha = coverTint
    ? Math.min(coverTint.tintOpacity, isDark ? chrome.darkMaxTintOpacity : chrome.lightMaxTintOpacity)
    : isDark ? 0.04 : 0.03;
  const toolbarTintAlpha = coverTint
    ? Math.min(coverTint.tintOpacity, isDark ? toolbar.darkMaxTintOpacity : toolbar.lightMaxTintOpacity)
    : isDark ? 0.06 : 0.04;
  const sheetTintAlpha = coverTint
    ? Math.min(coverTint.tintOpacity, isDark ? sheet.darkMaxTintOpacity : sheet.lightMaxTintOpacity)
    : isDark ? 0.06 : 0.04;
  const modalTintAlpha = coverTint
    ? Math.min(coverTint.tintOpacity, isDark ? modal.darkMaxTintOpacity : modal.lightMaxTintOpacity)
    : isDark ? 0.05 : 0.03;

  // Tier 1: navigationChrome
  root.style.setProperty(
    "--glass-tier-chrome-bg",
    rgbaColor(tokens.elevatedOverlay, isDark ? chrome.darkFillAlpha : chrome.lightFillAlpha)
  );
  root.style.setProperty("--glass-tier-chrome-opaque", tokens.elevatedOverlay);
  root.style.setProperty("--glass-tier-chrome-blur", `blur(${chrome.blurPx}px) saturate(${chrome.saturate})`);
  root.style.setProperty(
    "--glass-tier-chrome-wash",
    `radial-gradient(circle at 20% 0%, ${rgbaColor(tintHex, chromeTintAlpha)}, transparent 65%)`
  );

  // Tier 2: floatingToolbar
  root.style.setProperty(
    "--glass-tier-toolbar-bg",
    rgbaColor(tokens.elevatedOverlay, isDark ? toolbar.darkFillAlpha : toolbar.lightFillAlpha)
  );
  root.style.setProperty("--glass-tier-toolbar-opaque", tokens.elevatedOverlay);
  root.style.setProperty("--glass-tier-toolbar-blur", `blur(${toolbar.blurPx}px) saturate(${toolbar.saturate})`);
  root.style.setProperty(
    "--glass-tier-toolbar-wash",
    `radial-gradient(circle at 20% 0%, ${rgbaColor(tintHex, toolbarTintAlpha)}, transparent 65%)`
  );

  // Tier 3: inspectorSheet
  root.style.setProperty(
    "--glass-tier-sheet-bg",
    rgbaColor(tokens.elevatedOverlayHigh, isDark ? sheet.darkFillAlpha : sheet.lightFillAlpha)
  );
  root.style.setProperty("--glass-tier-sheet-opaque", tokens.elevatedOverlayHigh);
  root.style.setProperty("--glass-tier-sheet-blur", `blur(${sheet.blurPx}px) saturate(${sheet.saturate})`);
  root.style.setProperty(
    "--glass-tier-sheet-wash",
    `radial-gradient(circle at 20% 0%, ${rgbaColor(tintHex, sheetTintAlpha)}, transparent 65%)`
  );

  // Tier 4: modalDialog
  root.style.setProperty(
    "--glass-tier-modal-bg",
    rgbaColor(tokens.elevatedOverlayHighest, isDark ? modal.darkFillAlpha : modal.lightFillAlpha)
  );
  root.style.setProperty("--glass-tier-modal-opaque", tokens.elevatedOverlayHighest);
  root.style.setProperty("--glass-tier-modal-blur", `blur(${modal.blurPx}px) saturate(${modal.saturate})`);
  root.style.setProperty(
    "--glass-tier-modal-wash",
    `radial-gradient(circle at 20% 0%, ${rgbaColor(tintHex, modalTintAlpha)}, transparent 65%)`
  );

  // Shared glass rim & specular highlight tokens
  root.style.setProperty(
    "--glass-bg",
    rgbaColor(tokens.elevatedOverlay, isDark ? toolbar.darkFillAlpha : toolbar.lightFillAlpha)
  );
  root.style.setProperty(
    "--glass-line",
    isDark ? rgbaColor(tokens.hairlineSeparator, 0.55) : rgbaColor(tokens.hairlineSeparator, 0.85)
  );
  root.style.setProperty(
    "--glass-specular-rim",
    isDark ? "inset 0 1px 0 0 rgb(255 255 255 / 10%)" : "inset 0 1px 0 0 rgb(255 255 255 / 62%)"
  );
  root.style.setProperty(
    "--glass-highlight",
    isDark
      ? "linear-gradient(135deg, rgb(255 255 255 / 11%), transparent 48%)"
      : "linear-gradient(135deg, rgb(255 255 255 / 48%), transparent 48%)"
  );
}
