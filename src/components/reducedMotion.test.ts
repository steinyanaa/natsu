import { afterEach, describe, expect, it, vi } from "vitest";
import { prefersReducedMotion } from "./reducedMotion";

describe("prefersReducedMotion", () => {
  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it("returns false when no reduced-motion preference is active", () => {
    vi.stubGlobal("window", {
      matchMedia: vi.fn().mockReturnValue({ matches: false })
    });
    const root = {
      classList: { contains: () => false },
      getAttribute: () => "full"
    } as unknown as Element;

    expect(prefersReducedMotion(root)).toBe(false);
  });

  it("returns true when OS prefers-reduced-motion media query matches", () => {
    const matchMedia = vi.fn().mockReturnValue({ matches: true });
    vi.stubGlobal("window", { matchMedia });

    expect(prefersReducedMotion(null)).toBe(true);
    expect(matchMedia).toHaveBeenCalledWith("(prefers-reduced-motion: reduce)");
  });

  it("returns true when .reduce-motion class is present on root", () => {
    vi.stubGlobal("window", {
      matchMedia: vi.fn().mockReturnValue({ matches: false })
    });
    const root = {
      classList: { contains: (cls: string) => cls === "reduce-motion" },
      getAttribute: () => "full"
    } as unknown as Element;

    expect(prefersReducedMotion(root)).toBe(true);
  });

  it("returns true when data-motion=\"reduced\" attribute is set on root", () => {
    vi.stubGlobal("window", {
      matchMedia: vi.fn().mockReturnValue({ matches: false })
    });
    const root = {
      classList: { contains: () => false },
      getAttribute: (name: string) => (name === "data-motion" ? "reduced" : null)
    } as unknown as Element;

    expect(prefersReducedMotion(root)).toBe(true);
  });
});
