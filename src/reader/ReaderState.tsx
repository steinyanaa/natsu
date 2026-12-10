import type * as React from "react";

export function LoadingState({ label }: { label: string }) {
  return (
    <div className="reader-state">
      <LoadingStrip label={label} />
    </div>
  );
}

export function ErrorState({ title }: { title: string }) {
  return (
    <div className="reader-state">
      <div className="error-bubble">{title}</div>
    </div>
  );
}

export function LoadingStrip({ label }: { label: string }) {
  return (
    <div className="loading-stagger" role="status" aria-live="polite" aria-atomic="true" aria-label={label}>
      {Array.from(label).map((char, index) => (
        <span key={`${char}-${index}`} aria-hidden="true" style={{ "--i": index } as React.CSSProperties}>
          {char}
        </span>
      ))}
    </div>
  );
}
