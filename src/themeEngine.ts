import type { ReaderPreferences, ThemeCustomColors } from "./types";
import { themeOptions } from "./themes";
import {
  applyCoverTintToTokens,
  clampCoverTintHex,
  contrastRatio,
  getPresetTokens,
  GLASS_ELEVATION_TIERS,
  rgbTupleString,
  type ClampedCoverTint,
  type NatsuColorTokens
} from "./designSystem";

const fallbackSeed = "#35a7d8";
const MIN_FOCUS_RING_CONTRAST = 3;

export function resolveFocusRingColor(tokens: NatsuColorTokens): string {
  const surfaces = [tokens.paperSurface, tokens.elevatedOverlay];
  const meetsContrast = (candidate: string) =>
    surfaces.every((surface) => contrastRatio(candidate, surface) >= MIN_FOCUS_RING_CONTRAST);

  if (meetsContrast(tokens.accent)) {
    return tokens.accent;
  }
  if (meetsContrast(tokens.primaryInk)) {
    return tokens.primaryInk;
  }

  const darkMin = Math.min(...surfaces.map((surface) => contrastRatio("#14100C", surface)));
  const lightMin = Math.min(...surfaces.map((surface) => contrastRatio("#FFFFFF", surface)));
  return darkMin >= lightMin ? "#14100C" : "#FFFFFF";
}

function safeHex(value: string | undefined, fallback: string): string {
  const trimmed = value?.trim() ?? "";
  return /^#[0-9a-f]{6}$/i.test(trimmed) ? trimmed : fallback;
}

function rgbaColor(hex: string, alpha: number): string {
  return `rgb(from ${hex} r g b / ${alpha})`;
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

export function resolveThemeTokens(
  preferences: ReaderPreferences,
  systemPrefersDark: boolean,
  seedOverride?: string
): { tokens: NatsuColorTokens; coverTint?: ClampedCoverTint } {
  const isDark = modeIsDark(preferences, systemPrefersDark);
  const trimmedOverride = seedOverride?.trim() ?? "";
  const usingOverride = /^#[0-9a-f]{6}$/i.test(trimmedOverride);
  let tokens = getPresetTokens(preferences.theme, isDark);

  if (usingOverride) {
    const coverTint = clampCoverTintHex(trimmedOverride, isDark);
    return {
      tokens: applyCoverTintToTokens(tokens, coverTint),
      coverTint
    };
  }

  if (preferences.themeSource === "seed") {
    const clamped = clampCoverTintHex(safeHex(preferences.themeSeedColor, fallbackSeed), isDark);
    return {
      tokens: applyCoverTintToTokens(tokens, clamped),
      coverTint: clamped
    };
  }

  if (preferences.themeSource === "custom") {
    const custom = customColorsForPreferences(preferences);
    const onAccent =
      contrastRatio("#14100C", custom.primary) >= contrastRatio("#FFFFFF", custom.primary)
        ? "#14100C"
        : "#FFFFFF";
    tokens = {
      ...tokens,
      accent: custom.primary,
      onAccent,
      secondaryTint: custom.secondary,
      tertiaryWarm: custom.tertiary,
      canvasBackground: custom.surface,
      paperSurface: custom.surface
    };
    return { tokens };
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

  root.dataset.theme = preferences.theme;
  root.dataset.themeMode = isDark ? "dark" : "light";
  root.style.setProperty("color-scheme", isDark ? "dark" : "light");

  // Complete 19-token Material / semantic surface set (zero undefined tokens)
  root.style.setProperty("--md-sys-color-primary", tokens.accent);
  root.style.setProperty("--md-sys-color-primary-rgb", rgbTupleString(tokens.accent));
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

  // Reader semantic tokens
  root.style.setProperty("--reader-bg", tokens.canvasBackground);
  root.style.setProperty("--reader-ink", tokens.primaryInk);
  root.style.setProperty("--reader-muted", tokens.mutedInk);
  root.style.setProperty("--reader-accent", tokens.accent);
  root.style.setProperty("--reader-warm", tokens.tertiaryWarm);
  root.style.setProperty("--reader-paper", tokens.paperSurface);
  root.style.setProperty("--focus-ring-color", resolveFocusRingColor(tokens));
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
