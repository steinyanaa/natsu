import { describe, expect, it } from "vitest";
import {
  READER_GLASS_THEMES,
  resolveReaderColorScheme,
  resolveReaderGlassTheme,
  type ReaderColorPreset
} from "./readerGlassTheme";

describe("resolveReaderColorScheme", () => {
  it("resolves paper and quiet to light regardless of app color scheme", () => {
    expect(resolveReaderColorScheme("paper", "dark")).toBe("light");
    expect(resolveReaderColorScheme("paper", "light")).toBe("light");
    expect(resolveReaderColorScheme("quiet", "dark")).toBe("light");
    expect(resolveReaderColorScheme("quiet", "light")).toBe("light");
  });

  it("resolves gray and night to dark regardless of app color scheme", () => {
    expect(resolveReaderColorScheme("gray", "light")).toBe("dark");
    expect(resolveReaderColorScheme("gray", "dark")).toBe("dark");
    expect(resolveReaderColorScheme("night", "light")).toBe("dark");
    expect(resolveReaderColorScheme("night", "dark")).toBe("dark");
  });

  it("follows app color scheme for default preset", () => {
    expect(resolveReaderColorScheme("default", "light")).toBe("light");
    expect(resolveReaderColorScheme("default", "dark")).toBe("dark");
  });
});

describe("READER_GLASS_THEMES", () => {
  it("defines non-empty semantic tokens with zero undefined values for every preset", () => {
    const presets: ReaderColorPreset[] = ["default", "paper", "quiet", "gray", "night"];
    for (const preset of presets) {
      for (const appScheme of ["light", "dark"] as const) {
        const theme = resolveReaderGlassTheme(preset, appScheme);
        expect(theme.colorScheme).toBe(resolveReaderColorScheme(preset, appScheme));
        for (const [key, value] of Object.entries(theme)) {
          expect(value, `${preset}/${appScheme}.${key}`).toBeTruthy();
        }
      }
    }
    expect(Object.keys(READER_GLASS_THEMES)).toHaveLength(6);
  });
});
