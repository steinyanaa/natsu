import { useRef } from "react";
import type * as React from "react";
import {
  nextSegmentedIndex,
  segmentedControlLabel,
  segmentedOptionA11y
} from "./segmentedControlA11y";

export function SegmentedControl({
  value,
  options,
  ariaLabel,
  className,
  onChange
}: {
  value: string;
  options: [string, string][];
  ariaLabel?: string;
  className?: string;
  onChange: (value: string) => void;
}) {
  const buttonRefs = useRef<(HTMLButtonElement | null)[]>([]);
  const index = Math.max(
    0,
    options.findIndex(([optionValue]) => optionValue === value)
  );

  const handleKeyDown = (event: React.KeyboardEvent<HTMLButtonElement>, optionIndex: number) => {
    const nextIdx = nextSegmentedIndex(optionIndex, options.length, event.key);
    if (nextIdx === null) return;
    event.preventDefault();
    const nextOption = options[nextIdx];
    if (!nextOption) return;
    onChange(nextOption[0]);
    buttonRefs.current[nextIdx]?.focus();
  };

  return (
    <div
      className={className ? `segmented-control ${className}` : "segmented-control"}
      role="radiogroup"
      aria-label={segmentedControlLabel(ariaLabel)}
      style={
        {
          "--segments": options.length,
          "--active-index": index
        } as React.CSSProperties
      }
    >
      <span className="segmented-indicator" aria-hidden="true" />
      {options.map(([optionValue, label], optionIndex) => {
        const optionA11y = segmentedOptionA11y(optionValue, value, optionIndex, index);
        return (
          <button
            key={optionValue}
            ref={(el) => {
              buttonRefs.current[optionIndex] = el;
            }}
            className={optionValue === value ? "selected" : ""}
            type="button"
            role="radio"
            aria-checked={optionA11y.ariaChecked}
            tabIndex={optionA11y.tabIndex}
            onClick={() => onChange(optionValue)}
            onKeyDown={(event) => handleKeyDown(event, optionIndex)}
          >
            {label}
          </button>
        );
      })}
    </div>
  );
}

