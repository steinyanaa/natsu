import { useId } from "react";

export interface ComboboxA11yOptions {
  baseId: string;
  optionCount: number;
  activeIndex: number;
  inputLabel: string;
  listboxLabel: string;
}

export interface ComboboxInputProps {
  role: "combobox";
  "aria-expanded": boolean;
  "aria-controls": string;
  "aria-autocomplete": "list";
  "aria-label": string;
  "aria-activedescendant"?: string;
}

export interface ComboboxListboxProps {
  id: string;
  role: "listbox";
  "aria-label": string;
}

export interface ComboboxOptionProps {
  id: string;
  role: "option";
  "aria-selected": boolean;
}

export interface ComboboxA11yResult {
  listboxId: string;
  activeOptionId?: string;
  inputProps: ComboboxInputProps;
  listboxProps: ComboboxListboxProps;
  getOptionProps: (index: number) => ComboboxOptionProps;
}

export function comboboxOptionId(baseId: string, index: number): string {
  return `${baseId}-option-${index}`;
}

export function buildComboboxA11y({
  baseId,
  optionCount,
  activeIndex,
  inputLabel,
  listboxLabel
}: ComboboxA11yOptions): ComboboxA11yResult {
  const listboxId = `${baseId}-listbox`;
  const expanded = optionCount > 0;
  const clampedIndex = expanded ? Math.max(0, Math.min(activeIndex, optionCount - 1)) : -1;
  const activeOptionId = clampedIndex >= 0 ? comboboxOptionId(baseId, clampedIndex) : undefined;

  const inputProps: ComboboxInputProps = {
    role: "combobox",
    "aria-expanded": expanded,
    "aria-controls": listboxId,
    "aria-autocomplete": "list",
    "aria-label": inputLabel,
    ...(activeOptionId ? { "aria-activedescendant": activeOptionId } : {})
  };

  const listboxProps: ComboboxListboxProps = {
    id: listboxId,
    role: "listbox",
    "aria-label": listboxLabel
  };

  const getOptionProps = (index: number): ComboboxOptionProps => ({
    id: comboboxOptionId(baseId, index),
    role: "option",
    "aria-selected": index === clampedIndex
  });

  return {
    listboxId,
    activeOptionId,
    inputProps,
    listboxProps,
    getOptionProps
  };
}

export function useComboboxA11y(
  options: Omit<ComboboxA11yOptions, "baseId">
): ComboboxA11yResult {
  const baseId = useId();
  return buildComboboxA11y({ baseId, ...options });
}
