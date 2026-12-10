import type { JumpRequest } from "./types";

export function shouldApplyJumpRequest(
  jumpRequest: JumpRequest | undefined,
  pageCount: number,
  hasScroller: boolean,
  appliedToken: number | undefined
): jumpRequest is JumpRequest {
  return Boolean(jumpRequest && pageCount > 0 && hasScroller && jumpRequest.token !== appliedToken);
}

export function consumeJumpRequest(
  current: JumpRequest | undefined,
  handledToken: number
): JumpRequest | undefined {
  return current?.token === handledToken ? undefined : current;
}
