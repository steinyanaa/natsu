import { describe, expect, it } from "vitest";
import { computeRailScrollFade } from "./railScrollFade";

describe("computeRailScrollFade", () => {
  it("disables both fades when content fits without overflow", () => {
    expect(
      computeRailScrollFade({ scrollTop: 0, clientHeight: 400, scrollHeight: 400 })
    ).toEqual({ fadeTop: false, fadeBottom: false });

    expect(
      computeRailScrollFade({ scrollTop: 0, clientHeight: 400, scrollHeight: 402 })
    ).toEqual({ fadeTop: false, fadeBottom: false });
  });

  it("enables only bottom fade when scrolled to the top of overflowing list", () => {
    expect(
      computeRailScrollFade({ scrollTop: 0, clientHeight: 300, scrollHeight: 600 })
    ).toEqual({ fadeTop: false, fadeBottom: true });
  });

  it("enables both fades when scrolled in the middle of overflowing list", () => {
    expect(
      computeRailScrollFade({ scrollTop: 120, clientHeight: 300, scrollHeight: 600 })
    ).toEqual({ fadeTop: true, fadeBottom: true });
  });

  it("enables only top fade when scrolled to the bottom of overflowing list", () => {
    expect(
      computeRailScrollFade({ scrollTop: 300, clientHeight: 300, scrollHeight: 600 })
    ).toEqual({ fadeTop: true, fadeBottom: false });

    expect(
      computeRailScrollFade({ scrollTop: 299, clientHeight: 300, scrollHeight: 600 })
    ).toEqual({ fadeTop: true, fadeBottom: false });
  });
});
