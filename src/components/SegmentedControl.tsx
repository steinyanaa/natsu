import type * as React from "react";
import { useRef } from "react";
import {
  segmentedControlLabel,
  segmentedNextIndex,
  segmentedOptionA11y
} from "./segmentedControlA11y";

export function SegmentedControl({
  value,
  options,
  ariaLabel,
  ariaLabelledBy,
  className,
  onChange
}: {
  value: string;
  options: [string, string][];
  ariaLabel?: string;
  ariaLabelledBy?: string;
  className?: string;
  onChange: (value: string) => void;
}) {
  const buttonRefs = useRef<Array<HTMLButtonElement | null>>([]);
  const index = Math.max(
    0,
    options.findIndex(([optionValue]) => optionValue === value)
  );

  const handleKeyDown = (optionIndex: number, event: React.KeyboardEvent<HTMLButtonElement>) => {
    const nextIndex = segmentedNextIndex(optionIndex, options.length, event.key);
    if (nextIndex === null) {
      return;
    }

    event.preventDefault();
    const nextOption = options[nextIndex];
    if (nextOption) {
      onChange(nextOption[0]);
      buttonRefs.current[nextIndex]?.focus();
    }
  };

  return (
    <div
      className={className ? `segmented-control ${className}` : "segmented-control"}
      role="radiogroup"
      aria-labelledby={ariaLabelledBy}
      aria-label={ariaLabelledBy ? undefined : segmentedControlLabel(ariaLabel)}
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
            onKeyDown={(event) => handleKeyDown(optionIndex, event)}
          >
            {label}
          </button>
        );
      })}
    </div>
  );
}

