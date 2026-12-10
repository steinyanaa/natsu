import { useEffect } from "react";
import type * as React from "react";
import { prefersReducedMotion } from "../components/reducedMotion";

interface OpenBookTransitionProps {
  rect: DOMRect;
  onDone: () => void;
}

export function OpenBookTransition({ rect, onDone }: OpenBookTransitionProps) {
  const reduced = prefersReducedMotion();

  useEffect(() => {
    if (reduced) {
      onDone();
      return;
    }
    const id = setTimeout(onDone, 450);
    return () => clearTimeout(id);
  }, [onDone, reduced]);

  if (reduced) {
    return null;
  }

  return (
    <div
      className="open-book-transition"
      aria-hidden="true"
      style={{
        "--start-left": `${rect.left}px`,
        "--start-top": `${rect.top}px`,
        "--start-width": `${rect.width}px`,
        "--start-height": `${rect.height}px`,
      } as React.CSSProperties}
    />
  );
}
