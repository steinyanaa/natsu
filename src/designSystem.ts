import type { ThemeName } from "./types";

export type GlassElevationTier =
  | "navigationChrome"
  | "floatingToolbar"
  | "inspectorSheet"
  | "modalDialog";

export interface NatsuColorTokens {
  isDark: boolean;
  canvasBackground: string;
  paperSurface: string;
  primaryInk: string;
  mutedInk: string;
  accent: string;
  onAccent: string;
  secondaryTint: string;
  tertiaryWarm: string;
  hairlineSeparator: string;
  outline: string;
  elevatedOverlay: string;
  elevatedOverlayHigh: string;
  elevatedOverlayHighest: string;
  surfaceContainerLowest: string;
  secondaryContainer: string;
  inverseSurface: string;
  inverseOnSurface: string;
  error: string;
  onError: string;
  streak: string;
}

export interface ClampedCoverTint {
  glassTintHex: string;
  accentHex: string;
  onAccentHex: string;
  tintOpacity: number;
  clampedSaturation: number;
}

export interface GlassTierSpec {
  tier: GlassElevationTier;
  blurPx: number;
  saturate: number;
  lightFillAlpha: number;
  darkFillAlpha: number;
  lightMaxTintOpacity: number;
  darkMaxTintOpacity: number;
  lightSpecularAlpha: number;
  darkSpecularAlpha: number;
}

export const MAX_GLASS_SATURATION = 0.42;
export const MAX_DARK_TINT_OPACITY = 0.14;
export const MAX_LIGHT_TINT_OPACITY = 0.10;

export const GLASS_ELEVATION_TIERS: Record<GlassElevationTier, GlassTierSpec> = {
  navigationChrome: {
    tier: "navigationChrome",
    blurPx: 22,
    saturate: 1.35,
    lightFillAlpha: 0.70,
    darkFillAlpha: 0.72,
    lightMaxTintOpacity: 0.06,
    darkMaxTintOpacity: 0.08,
    lightSpecularAlpha: 0.36,
    darkSpecularAlpha: 0.10
  },
  floatingToolbar: {
    tier: "floatingToolbar",
    blurPx: 28,
    saturate: 1.65,
    lightFillAlpha: 0.74,
    darkFillAlpha: 0.75,
    lightMaxTintOpacity: 0.08,
    darkMaxTintOpacity: 0.12,
    lightSpecularAlpha: 0.46,
    darkSpecularAlpha: 0.14
  },
  inspectorSheet: {
    tier: "inspectorSheet",
    blurPx: 30,
    saturate: 1.55,
    lightFillAlpha: 0.80,
    darkFillAlpha: 0.78,
    lightMaxTintOpacity: 0.10,
    darkMaxTintOpacity: 0.14,
    lightSpecularAlpha: 0.50,
    darkSpecularAlpha: 0.16
  },
  modalDialog: {
    tier: "modalDialog",
    blurPx: 34,
    saturate: 1.6,
    lightFillAlpha: 0.86,
    darkFillAlpha: 0.84,
    lightMaxTintOpacity: 0.07,
    darkMaxTintOpacity: 0.10,
    lightSpecularAlpha: 0.56,
    darkSpecularAlpha: 0.20
  }
};

export interface RGB {
  r: number;
  g: number;
  b: number;
}

export function hexToRgb(hex: string): RGB {
  const cleaned = hex.trim().replace(/^#/, "");
  if (!/^[0-9a-f]{6}$/i.test(cleaned)) {
    return { r: 0, g: 0, b: 0 };
  }
  const num = parseInt(cleaned, 16);
  return {
    r: (num >> 16) & 0xff,
    g: (num >> 8) & 0xff,
    b: num & 0xff
  };
}

export function rgbToHex({ r, g, b }: RGB): string {
  const clampByte = (v: number) => Math.max(0, Math.min(255, Math.round(v)));
  return (
    "#" +
    [clampByte(r), clampByte(g), clampByte(b)]
      .map((c) => c.toString(16).padStart(2, "0"))
      .join("")
      .toUpperCase()
  );
}

export function rgbTupleString(hex: string): string {
  const { r, g, b } = hexToRgb(hex);
  return `${r}, ${g}, ${b}`;
}

export function blendHex(baseHex: string, mixHex: string, amount: number): string {
  const t = Math.max(0, Math.min(1, amount));
  const a = hexToRgb(baseHex);
  const b = hexToRgb(mixHex);
  return rgbToHex({
    r: a.r + (b.r - a.r) * t,
    g: a.g + (b.g - a.g) * t,
    b: a.b + (b.b - a.b) * t
  });
}

export function relativeLuminance(hex: string): number {
  const { r, g, b } = hexToRgb(hex);
  const linearize = (channel: number) => {
    const c = channel / 255;
    return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  };
  return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b);
}

export function contrastRatio(foregroundHex: string, backgroundHex: string): number {
  const l1 = Math.max(relativeLuminance(foregroundHex), relativeLuminance(backgroundHex));
  const l2 = Math.min(relativeLuminance(foregroundHex), relativeLuminance(backgroundHex));
  return (l1 + 0.05) / (l2 + 0.05);
}

function rgbToHsb(r: number, g: number, b: number): [number, number, number] {
  const rn = r / 255;
  const gn = g / 255;
  const bn = b / 255;
  const maxC = Math.max(rn, gn, bn);
  const minC = Math.min(rn, gn, bn);
  const delta = maxC - minC;

  let h = 0;
  if (delta > 1e-5) {
    if (maxC === rn) {
      h = ((gn - bn) / delta) % 6;
    } else if (maxC === gn) {
      h = (bn - rn) / delta + 2;
    } else {
      h = (rn - gn) / delta + 4;
    }
    h /= 6;
    if (h < 0) h += 1;
  }
  const s = maxC <= 1e-5 ? 0 : delta / maxC;
  return [h, s, maxC];
}

function hsbToHex(h: number, s: number, b: number): string {
  const sector = Math.floor(h * 6);
  const f = h * 6 - sector;
  const p = b * (1 - s);
  const q = b * (1 - f * s);
  const t = b * (1 - (1 - f) * s);

  let rn = 0;
  let gn = 0;
  let bn = 0;
  switch (sector % 6) {
    case 0:
      rn = b; gn = t; bn = p;
      break;
    case 1:
      rn = q; gn = b; bn = p;
      break;
    case 2:
      rn = p; gn = b; bn = t;
      break;
    case 3:
      rn = p; gn = q; bn = b;
      break;
    case 4:
      rn = t; gn = p; bn = b;
      break;
    default:
      rn = b; gn = p; bn = q;
      break;
  }
  return rgbToHex({ r: rn * 255, g: gn * 255, b: bn * 255 });
}

/**
 * Clamps any raw cover RGB color to a legibility-safe glass tint and WCAG AA accent/onAccent pair.
 */
export function clampCoverTintHex(rawHex: string, isDark: boolean): ClampedCoverTint {
  const { r, g, b } = hexToRgb(rawHex);
  const [h, s, v] = rgbToHsb(r, g, b);

  const clampedGlassSat = Math.min(Math.max(s, 0.14), MAX_GLASS_SATURATION);
  const glassBrightness = isDark
    ? Math.min(Math.max(v, 0.56), 0.78)
    : Math.min(Math.max(v, 0.36), 0.58);
  const glassTintHex = hsbToHex(h, clampedGlassSat, glassBrightness);

  const accentSat = Math.min(Math.max(s, 0.28), 0.62);
  const referenceOverlay = isDark ? "#313540" : "#D8C8B6";
  let accentBrightness = isDark ? 0.86 : 0.40;
  let adjustedSat = accentSat;
  let accentHex = hsbToHex(h, adjustedSat, accentBrightness);

  for (let i = 0; i < 24; i++) {
    if (contrastRatio(accentHex, referenceOverlay) >= 5.2) {
      break;
    }
    if (isDark) {
      accentBrightness = Math.min(1, accentBrightness + 0.04);
      if (accentBrightness >= 0.96) {
        adjustedSat = Math.max(0.14, adjustedSat - 0.06);
      }
      accentHex = hsbToHex(h, adjustedSat, accentBrightness);
    } else {
      accentBrightness = Math.max(0.12, accentBrightness - 0.03);
      accentHex = hsbToHex(h, adjustedSat, accentBrightness);
    }
  }

  const darkOnAccent = "#14100C";
  const lightOnAccent = "#FFFFFF";
  const onAccentHex =
    contrastRatio(darkOnAccent, accentHex) >= contrastRatio(lightOnAccent, accentHex)
      ? darkOnAccent
      : lightOnAccent;

  const maxOpacity = isDark ? MAX_DARK_TINT_OPACITY : MAX_LIGHT_TINT_OPACITY;
  const tintOpacity = Math.min(maxOpacity, Math.max(0.05, (clampedGlassSat * maxOpacity) / MAX_GLASS_SATURATION));

  return {
    glassTintHex,
    accentHex,
    onAccentHex,
    tintOpacity,
    clampedSaturation: clampedGlassSat
  };
}

export const PRESET_PALETTES: Record<ThemeName, { light: NatsuColorTokens; dark: NatsuColorTokens }> = {
  ramune: {
    light: {
      isDark: false,
      canvasBackground: "#F4FAFD",
      paperSurface: "#FFFFFF",
      primaryInk: "#142A35",
      mutedInk: "#415B68",
      accent: "#0B6E99",
      onAccent: "#FFFFFF",
      secondaryTint: "#B53E66",
      tertiaryWarm: "#9A6B00",
      hairlineSeparator: "#B9D5E2",
      outline: "#668594",
      elevatedOverlay: "#EAF5FA",
      elevatedOverlayHigh: "#E0EFF7",
      elevatedOverlayHighest: "#D4E8F3",
      surfaceContainerLowest: "#FFFFFF",
      secondaryContainer: "#D5ECF6",
      inverseSurface: "#162630",
      inverseOnSurface: "#EFF7FB",
      error: "#B3261E",
      onError: "#FFFFFF",
      streak: "#9E3400"
    },
    dark: {
      isDark: true,
      canvasBackground: "#0B141A",
      paperSurface: "#101B23",
      primaryInk: "#E6F2F8",
      mutedInk: "#A5C0CE",
      accent: "#63C8F2",
      onAccent: "#06202C",
      secondaryTint: "#F4A6C1",
      tertiaryWarm: "#F5D66B",
      hairlineSeparator: "#2E4654",
      outline: "#6F8E9F",
      elevatedOverlay: "#16242E",
      elevatedOverlayHigh: "#1E2E3A",
      elevatedOverlayHighest: "#273A48",
      surfaceContainerLowest: "#070E13",
      secondaryContainer: "#233B4B",
      inverseSurface: "#E6F2F8",
      inverseOnSurface: "#142A35",
      error: "#FFB4AB",
      onError: "#690005",
      streak: "#FFB74D"
    }
  },
  seaside: {
    light: {
      isDark: false,
      canvasBackground: "#F4FBF8",
      paperSurface: "#FFFDF7",
      primaryInk: "#123030",
      mutedInk: "#3E5D57",
      accent: "#147160",
      onAccent: "#FFFFFF",
      secondaryTint: "#B84E32",
      tertiaryWarm: "#8F6506",
      hairlineSeparator: "#B6D8CE",
      outline: "#60827A",
      elevatedOverlay: "#E8F5F0",
      elevatedOverlayHigh: "#DCEEE7",
      elevatedOverlayHighest: "#CEE6DD",
      surfaceContainerLowest: "#FFFFFF",
      secondaryContainer: "#D2ECE3",
      inverseSurface: "#142C2B",
      inverseOnSurface: "#EDF8F4",
      error: "#B3261E",
      onError: "#FFFFFF",
      streak: "#9E3400"
    },
    dark: {
      isDark: true,
      canvasBackground: "#0B1717",
      paperSurface: "#102020",
      primaryInk: "#E4F4F0",
      mutedInk: "#A4C4BC",
      accent: "#5CD4BC",
      onAccent: "#06241F",
      secondaryTint: "#FFB094",
      tertiaryWarm: "#F5D470",
      hairlineSeparator: "#2E4D4A",
      outline: "#6E948E",
      elevatedOverlay: "#162A29",
      elevatedOverlayHigh: "#1E3534",
      elevatedOverlayHighest: "#274240",
      surfaceContainerLowest: "#071010",
      secondaryContainer: "#23413F",
      inverseSurface: "#E4F4F0",
      inverseOnSurface: "#123030",
      error: "#FFB4AB",
      onError: "#690005",
      streak: "#FFB74D"
    }
  },
  natsumatsuri: {
    light: {
      isDark: false,
      canvasBackground: "#FDF8F2",
      paperSurface: "#FFFCF8",
      primaryInk: "#241C16",
      mutedInk: "#5C4C3E",
      accent: "#9A5500",
      onAccent: "#FFFFFF",
      secondaryTint: "#B53D38",
      tertiaryWarm: "#6A4FA8",
      hairlineSeparator: "#D8C3AE",
      outline: "#8A735E",
      elevatedOverlay: "#F6ECE0",
      elevatedOverlayHigh: "#EEE0D0",
      elevatedOverlayHighest: "#E4D3BE",
      surfaceContainerLowest: "#FFFFFF",
      secondaryContainer: "#F0DFCB",
      inverseSurface: "#1B1F2A",
      inverseOnSurface: "#DFE2F1",
      error: "#AE231B",
      onError: "#FFFFFF",
      streak: "#9E3400"
    },
    dark: {
      isDark: true,
      canvasBackground: "#0F131D",
      paperSurface: "#171B26",
      primaryInk: "#DFE2F1",
      mutedInk: "#D7C3B2",
      accent: "#FFB86E",
      onAccent: "#492900",
      secondaryTint: "#C2C6D9",
      tertiaryWarm: "#CAC6BE",
      hairlineSeparator: "#524437",
      outline: "#9F8E7E",
      elevatedOverlay: "#1B1F2A",
      elevatedOverlayHigh: "#262A35",
      elevatedOverlayHighest: "#313540",
      surfaceContainerLowest: "#0A0E18",
      secondaryContainer: "#414656",
      inverseSurface: "#DFE2F1",
      inverseOnSurface: "#2C303B",
      error: "#FFB4AB",
      onError: "#690005",
      streak: "#FFB74D"
    }
  },
  "google-night": {
    light: {
      isDark: false,
      canvasBackground: "#F6F8FC",
      paperSurface: "#FFFFFF",
      primaryInk: "#1B1E24",
      mutedInk: "#4E5663",
      accent: "#1A56B8",
      onAccent: "#FFFFFF",
      secondaryTint: "#7A42B5",
      tertiaryWarm: "#8F6500",
      hairlineSeparator: "#C4CDD9",
      outline: "#707A89",
      elevatedOverlay: "#EDF1F8",
      elevatedOverlayHigh: "#E3E9F3",
      elevatedOverlayHighest: "#D8E0EE",
      surfaceContainerLowest: "#FFFFFF",
      secondaryContainer: "#DCE5F5",
      inverseSurface: "#202124",
      inverseOnSurface: "#E8EAED",
      error: "#B3261E",
      onError: "#FFFFFF",
      streak: "#9E3400"
    },
    dark: {
      isDark: true,
      canvasBackground: "#111418",
      paperSurface: "#171A1F",
      primaryInk: "#E8EAED",
      mutedInk: "#BDC1C6",
      accent: "#8AB4F8",
      onAccent: "#0B1D34",
      secondaryTint: "#C58AF9",
      tertiaryWarm: "#FDD663",
      hairlineSeparator: "#3C4043",
      outline: "#8E9196",
      elevatedOverlay: "#202124",
      elevatedOverlayHigh: "#292A2D",
      elevatedOverlayHighest: "#35363A",
      surfaceContainerLowest: "#0B0D10",
      secondaryContainer: "#363D49",
      inverseSurface: "#E8EAED",
      inverseOnSurface: "#202124",
      error: "#F28B82",
      onError: "#690005",
      streak: "#FFB74D"
    }
  }
};

export function getPresetTokens(
  theme: ThemeName,
  isDark: boolean,
  highContrast = false
): NatsuColorTokens {
  const palette = PRESET_PALETTES[theme] ?? PRESET_PALETTES.ramune;
  const base = isDark ? palette.dark : palette.light;
  return highContrast ? withIncreasedContrast(base) : base;
}

export function withIncreasedContrast(tokens: NatsuColorTokens): NatsuColorTokens {
  const targetInk = tokens.isDark ? "#FFFFFF" : "#091016";
  return {
    ...tokens,
    primaryInk: targetInk,
    mutedInk: blendHex(tokens.mutedInk, targetInk, 0.45),
    hairlineSeparator: blendHex(tokens.hairlineSeparator, targetInk, tokens.isDark ? 0.35 : 0.38),
    outline: blendHex(tokens.outline, targetInk, tokens.isDark ? 0.30 : 0.32),
    accent: blendHex(tokens.accent, tokens.isDark ? "#FFFFFF" : "#000000", tokens.isDark ? 0.22 : 0.24),
    onAccent: tokens.isDark ? "#050A0E" : "#FFFFFF"
  };
}

export function applyCoverTintToTokens(
  tokens: NatsuColorTokens,
  clampedTint: ClampedCoverTint
): NatsuColorTokens {
  const blend = clampedTint.tintOpacity;
  return {
    ...tokens,
    accent: clampedTint.accentHex,
    onAccent: clampedTint.onAccentHex,
    hairlineSeparator: blendHex(tokens.hairlineSeparator, clampedTint.glassTintHex, Math.min(0.25, blend * 1.5)),
    elevatedOverlay: blendHex(tokens.elevatedOverlay, clampedTint.glassTintHex, blend * 0.5),
    elevatedOverlayHigh: blendHex(tokens.elevatedOverlayHigh, clampedTint.glassTintHex, blend * 0.45),
    elevatedOverlayHighest: blendHex(tokens.elevatedOverlayHighest, clampedTint.glassTintHex, blend * 0.4),
    secondaryContainer: blendHex(tokens.secondaryContainer, clampedTint.glassTintHex, blend * 0.5)
  };
}
