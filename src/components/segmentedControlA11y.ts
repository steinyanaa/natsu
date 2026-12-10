export function segmentedOptionA11y(
  optionValue: string,
  currentValue: string,
  optionIndex: number,
  activeIndex: number
): { ariaChecked: boolean; tabIndex: 0 | -1 } {
  return {
    ariaChecked: optionValue === currentValue,
    tabIndex: optionIndex === activeIndex ? 0 : -1
  };
}

export function segmentedControlLabel(label?: string): string {
  return label?.trim() || "选项";
}

export function nextSegmentedIndex(
  currentIndex: number,
  total: number,
  key: string
): number | null {
  if (total <= 1) return null;
  if (key === "ArrowRight" || key === "ArrowDown") {
    return (currentIndex + 1) % total;
  }
  if (key === "ArrowLeft" || key === "ArrowUp") {
    return (currentIndex - 1 + total) % total;
  }
  if (key === "Home") {
    return 0;
  }
  if (key === "End") {
    return total - 1;
  }
  return null;
}
