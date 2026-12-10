import { describe, expect, it } from "vitest";
import { toggleSettingAriaLabel } from "./settingsControlA11y";

describe("settings control a11y helpers", () => {
  it("returns the clean trimmed label without duplicating on/off state text", () => {
    expect(toggleSettingAriaLabel("  阅读焦点  ")).toBe("阅读焦点");
  });

  it("uses a fallback label when toggle text is empty", () => {
    expect(toggleSettingAriaLabel("  ")).toBe("开关");
    expect(toggleSettingAriaLabel("", "Toggle source")).toBe("Toggle source");
  });
});
