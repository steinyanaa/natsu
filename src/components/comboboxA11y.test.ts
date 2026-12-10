import { describe, expect, it } from "vitest";
import { buildComboboxA11y, comboboxOptionId } from "./comboboxA11y";

describe("comboboxA11y", () => {
  it("wires combobox input, named listbox, and deterministic active option IDs", () => {
    const a11y = buildComboboxA11y({
      baseId: "cmd",
      optionCount: 3,
      activeIndex: 1,
      inputLabel: "Quick book switch",
      listboxLabel: "Matching books"
    });

    expect(a11y.inputProps).toEqual({
      role: "combobox",
      "aria-expanded": true,
      "aria-controls": "cmd-listbox",
      "aria-autocomplete": "list",
      "aria-label": "Quick book switch",
      "aria-activedescendant": "cmd-option-1"
    });
    expect(a11y.listboxProps).toEqual({
      id: "cmd-listbox",
      role: "listbox",
      "aria-label": "Matching books"
    });
    expect(a11y.getOptionProps(0)).toEqual({
      id: comboboxOptionId("cmd", 0),
      role: "option",
      "aria-selected": false
    });
    expect(a11y.getOptionProps(1)).toEqual({
      id: comboboxOptionId("cmd", 1),
      role: "option",
      "aria-selected": true
    });
  });

  it("omits aria-activedescendant and sets aria-expanded=false when results are empty", () => {
    const a11y = buildComboboxA11y({
      baseId: "cmd",
      optionCount: 0,
      activeIndex: 0,
      inputLabel: "Quick book switch",
      listboxLabel: "Matching books"
    });

    expect(a11y.activeOptionId).toBeUndefined();
    expect(a11y.inputProps["aria-expanded"]).toBe(false);
    expect("aria-activedescendant" in a11y.inputProps).toBe(false);
  });

  it("clamps out-of-range activeIndex safely within option bounds", () => {
    const a11y = buildComboboxA11y({
      baseId: "cmd",
      optionCount: 2,
      activeIndex: 9,
      inputLabel: "Quick book switch",
      listboxLabel: "Matching books"
    });

    expect(a11y.activeOptionId).toBe("cmd-option-1");
    expect(a11y.getOptionProps(1)["aria-selected"]).toBe(true);
  });
});
