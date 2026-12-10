import { describe, expect, it } from "vitest";
import { consumeJumpRequest, shouldApplyJumpRequest } from "./comicJump";
import type { JumpRequest } from "./types";

function makeJumpRequest(token: number, pageIndex = 12): JumpRequest {
  return {
    token,
    progress: {
      kind: "page",
      current: pageIndex * 1000,
      total: 50_000,
      percent: 0.24,
      pageIndex,
      pageOffset: 0,
      updatedAt: "2026-01-01T00:00:00.000Z"
    }
  };
}

describe("shouldApplyJumpRequest", () => {
  it("returns false when jumpRequest is missing, pageCount is zero, or scroller is unavailable", () => {
    const request = makeJumpRequest(100);
    expect(shouldApplyJumpRequest(undefined, 20, true, undefined)).toBe(false);
    expect(shouldApplyJumpRequest(request, 0, true, undefined)).toBe(false);
    expect(shouldApplyJumpRequest(request, 20, false, undefined)).toBe(false);
  });

  it("returns true for a new token and false once that token has been applied", () => {
    const request = makeJumpRequest(100);
    expect(shouldApplyJumpRequest(request, 20, true, undefined)).toBe(true);
    expect(shouldApplyJumpRequest(request, 20, true, 100)).toBe(false);
  });

  it("returns true again when the user triggers a new jump token for the same bookmark", () => {
    const firstJump = makeJumpRequest(100, 12);
    const secondJump = makeJumpRequest(200, 12);
    expect(shouldApplyJumpRequest(firstJump, 20, true, 100)).toBe(false);
    expect(shouldApplyJumpRequest(secondJump, 20, true, 100)).toBe(true);
  });
});

describe("consumeJumpRequest", () => {
  it("returns undefined when handledToken matches the current request", () => {
    const request = makeJumpRequest(100);
    expect(consumeJumpRequest(request, 100)).toBeUndefined();
  });

  it("keeps current when a newer token exists", () => {
    const newerRequest = makeJumpRequest(200);
    expect(consumeJumpRequest(newerRequest, 100)).toBe(newerRequest);
  });

  it("returns undefined when current is already undefined", () => {
    expect(consumeJumpRequest(undefined, 100)).toBeUndefined();
  });
});
