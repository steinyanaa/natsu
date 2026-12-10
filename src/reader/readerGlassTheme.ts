import type { ReaderPreferences } from "../types";

export type ReaderColorPreset = ReaderPreferences["readerColorPreset"];
export type ResolvedColorScheme = "light" | "dark";

export interface GlassThemeTokens {
  colorScheme: ResolvedColorScheme;
  glassBg: string;
  glassBgElevated: string;
  glassRim: string;
  glassSpecular: string;
  glassShadow: string;
  glassInk: string;
  glassMuted: string;
  glassAccent: string;
  glassTrackBg: string;
  glassTrackFill: string;
  glassHandleBg: string;
  glassHandleRing: string;
  glassSolidBg: string;
  glassSolidBorder: string;
  glassSolidInk: string;
}

/**
 * Resolves the explicit color scheme for a reader color preset.
 * `paper` and `quiet` always resolve to light glass; `gray` and `night`
 * always resolve to dark glass; `default` follows the active app color scheme.
 */
export function resolveReaderColorScheme(
  preset: ReaderColorPreset,
  appColorScheme: ResolvedColorScheme
): ResolvedColorScheme {
  switch (preset) {
    case "paper":
    case "quiet":
      return "light";
    case "gray":
    case "night":
      return "dark";
    case "default":
    default:
      return appColorScheme;
  }
}

/**
 * Single semantic Liquid Glass theme table for all reader presets.
 * Every token is explicitly defined with zero undefined fallbacks.
 */
export const READER_GLASS_THEMES: Record<
  "light" | "dark" | "paper" | "quiet" | "gray" | "night",
  GlassThemeTokens
> = {
  light: {
    colorScheme: "light",
    glassBg: "rgba(255, 255, 255, 0.78)",
    glassBgElevated: "rgba(255, 255, 255, 0.92)",
    glassRim: "rgba(27, 52, 64, 0.16)",
    glassSpecular: "rgba(255, 255, 255, 0.65)",
    glassShadow: "0 12px 32px rgba(15, 39, 48, 0.14)",
    glassInk: "#1b3440",
    glassMuted: "#47606b",
    glassAccent: "#0b6ea8",
    glassTrackBg: "rgba(27, 52, 64, 0.20)",
    glassTrackFill: "linear-gradient(90deg, #1b7ec2, #35a7d8)",
    glassHandleBg: "#ffffff",
    glassHandleRing: "#1b7ec2",
    glassSolidBg: "#ffffff",
    glassSolidBorder: "#5b727d",
    glassSolidInk: "#10242d"
  },
  dark: {
    colorScheme: "dark",
    glassBg: "rgba(31, 31, 33, 0.76)",
    glassBgElevated: "rgba(31, 31, 33, 0.92)",
    glassRim: "rgba(229, 225, 228, 0.16)",
    glassSpecular: "rgba(255, 255, 255, 0.14)",
    glassShadow: "0 12px 32px rgba(0, 0, 0, 0.55)",
    glassInk: "#e5e1e4",
    glassMuted: "#c0c6d6",
    glassAccent: "#aac7ff",
    glassTrackBg: "rgba(229, 225, 228, 0.22)",
    glassTrackFill: "linear-gradient(90deg, #3e90ff, #7bd0ff)",
    glassHandleBg: "#f5f4f7",
    glassHandleRing: "#7bd0ff",
    glassSolidBg: "#1c1c1e",
    glassSolidBorder: "#8b91a0",
    glassSolidInk: "#f5f4f7"
  },
  paper: {
    colorScheme: "light",
    glassBg: "rgba(255, 247, 232, 0.80)",
    glassBgElevated: "rgba(255, 247, 232, 0.94)",
    glassRim: "rgba(110, 82, 34, 0.22)",
    glassSpecular: "rgba(255, 253, 246, 0.72)",
    glassShadow: "0 12px 32px rgba(62, 44, 18, 0.14)",
    glassInk: "#2b2116",
    glassMuted: "#5c4c37",
    glassAccent: "#7a591e",
    glassTrackBg: "rgba(43, 33, 22, 0.20)",
    glassTrackFill: "linear-gradient(90deg, #8d6a2b, #b68a3a)",
    glassHandleBg: "#fffdf7",
    glassHandleRing: "#7a591e",
    glassSolidBg: "#fff7e8",
    glassSolidBorder: "#7a591e",
    glassSolidInk: "#20170e"
  },
  quiet: {
    colorScheme: "light",
    glassBg: "rgba(255, 253, 247, 0.80)",
    glassBgElevated: "rgba(255, 253, 247, 0.94)",
    glassRim: "rgba(74, 70, 64, 0.20)",
    glassSpecular: "rgba(255, 255, 255, 0.72)",
    glassShadow: "0 12px 32px rgba(36, 36, 35, 0.12)",
    glassInk: "#242423",
    glassMuted: "#55524d",
    glassAccent: "#565149",
    glassTrackBg: "rgba(36, 36, 35, 0.20)",
    glassTrackFill: "linear-gradient(90deg, #565149, #756f66)",
    glassHandleBg: "#ffffff",
    glassHandleRing: "#565149",
    glassSolidBg: "#fffdf7",
    glassSolidBorder: "#68645d",
    glassSolidInk: "#171716"
  },
  gray: {
    colorScheme: "dark",
    glassBg: "rgba(46, 46, 50, 0.78)",
    glassBgElevated: "rgba(46, 46, 50, 0.94)",
    glassRim: "rgba(235, 235, 240, 0.18)",
    glassSpecular: "rgba(255, 255, 255, 0.14)",
    glassShadow: "0 12px 32px rgba(0, 0, 0, 0.45)",
    glassInk: "#f0f0f2",
    glassMuted: "#c2c2c8",
    glassAccent: "#9cc2ff",
    glassTrackBg: "rgba(240, 240, 242, 0.24)",
    glassTrackFill: "linear-gradient(90deg, #3e90ff, #7bd0ff)",
    glassHandleBg: "#f5f5f7",
    glassHandleRing: "#7bd0ff",
    glassSolidBg: "#2c2c30",
    glassSolidBorder: "#98989f",
    glassSolidInk: "#f5f5f7"
  },
  night: {
    colorScheme: "dark",
    glassBg: "rgba(31, 31, 33, 0.76)",
    glassBgElevated: "rgba(31, 31, 33, 0.92)",
    glassRim: "rgba(229, 225, 228, 0.16)",
    glassSpecular: "rgba(255, 255, 255, 0.14)",
    glassShadow: "0 12px 32px rgba(0, 0, 0, 0.58)",
    glassInk: "#e5e1e4",
    glassMuted: "#c0c6d6",
    glassAccent: "#aac7ff",
    glassTrackBg: "rgba(229, 225, 228, 0.22)",
    glassTrackFill: "linear-gradient(90deg, #3e90ff, #7bd0ff)",
    glassHandleBg: "#f5f4f7",
    glassHandleRing: "#7bd0ff",
    glassSolidBg: "#18181a",
    glassSolidBorder: "#8b91a0",
    glassSolidInk: "#f5f4f7"
  }
};

export function resolveReaderGlassTheme(
  preset: ReaderColorPreset,
  appColorScheme: ResolvedColorScheme
): GlassThemeTokens {
  if (preset === "default") {
    return READER_GLASS_THEMES[appColorScheme];
  }
  return READER_GLASS_THEMES[preset];
}
