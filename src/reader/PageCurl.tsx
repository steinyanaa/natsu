import { useEffect } from "react";
import type * as React from "react";
import { prefersReducedMotion } from "../components/reducedMotion";

interface PageCurlProps {
  direction: 1 | -1;   // 1 = forward (right edge curls), -1 = backward (left edge curls)
  onDone: () => void;
}

export function PageCurl({ direction, onDone }: PageCurlProps) {
  const reduced = prefersReducedMotion();

  useEffect(() => {
    if (reduced) {
      onDone();
      return;
    }
    const timer = setTimeout(onDone, 600);
    return () => clearTimeout(timer);
  }, [onDone, reduced]);

  if (reduced) {
    return null;
  }

  return (
    <div
      className={`page-curl-overlay ${direction > 0 ? "curl-forward" : "curl-backward"}`}
      aria-hidden="true"
    />
  );
}
