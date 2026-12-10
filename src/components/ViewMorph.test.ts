import * as React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";
import { createTranslator } from "../i18n";
import { ViewMorph } from "./ViewMorph";

type ButtonProps = React.ButtonHTMLAttributes<HTMLButtonElement> & {
  "aria-label"?: string;
  "aria-pressed"?: boolean;
};

function getViewMorphChildren(value: "grid" | "list", onChange = vi.fn()) {
  const t = createTranslator("en-US");
  const element = ViewMorph({ value, t, onChange });
  const children = React.Children.toArray(element.props.children) as React.ReactElement<
    Record<string, unknown>
  >[];
  return { element, children, t, onChange };
}

describe("ViewMorph", () => {
  it("renders grid mode without .morph-lines while keeping the indicator and active grid button", () => {
    const t = createTranslator("en-US");
    const html = renderToStaticMarkup(
      React.createElement(ViewMorph, { value: "grid", t, onChange: vi.fn() })
    );

    expect(html).not.toContain("morph-lines");
    expect(html).not.toContain("<i>");
    expect(html).toContain('class="view-morph grid"');
    expect(html).toContain('class="view-morph-indicator"');

    const { children } = getViewMorphChildren("grid");
    const buttons = children.filter((child) => child.type === "button") as React.ReactElement<ButtonProps>[];
    expect(buttons).toHaveLength(2);

    const [gridButton, listButton] = buttons;
    expect(gridButton.props["aria-label"]).toBe(t("grid"));
    expect(gridButton.props["aria-pressed"]).toBe(true);
    expect(gridButton.props.className).toBe("active");

    expect(listButton.props["aria-label"]).toBe(t("list"));
    expect(listButton.props["aria-pressed"]).toBe(false);
    expect(listButton.props.className).toBe("");
  });

  it("renders list mode without .morph-lines while toggling aria-pressed and .active to the list button", () => {
    const t = createTranslator("en-US");
    const html = renderToStaticMarkup(
      React.createElement(ViewMorph, { value: "list", t, onChange: vi.fn() })
    );

    expect(html).not.toContain("morph-lines");
    expect(html).not.toContain("<i>");
    expect(html).toContain('class="view-morph list"');
    expect(html).toContain('class="view-morph-indicator"');

    const { children } = getViewMorphChildren("list");
    const buttons = children.filter((child) => child.type === "button") as React.ReactElement<ButtonProps>[];
    expect(buttons).toHaveLength(2);

    const [gridButton, listButton] = buttons;
    expect(gridButton.props["aria-pressed"]).toBe(false);
    expect(gridButton.props.className).toBe("");

    expect(listButton.props["aria-pressed"]).toBe(true);
    expect(listButton.props.className).toBe("active");
  });

  it("invokes onChange with the corresponding view mode when buttons are clicked", () => {
    const onChange = vi.fn();
    const { children } = getViewMorphChildren("grid", onChange);
    const buttons = children.filter((child) => child.type === "button") as React.ReactElement<ButtonProps>[];
    const [gridButton, listButton] = buttons;

    listButton.props.onClick?.({} as React.MouseEvent<HTMLButtonElement>);
    gridButton.props.onClick?.({} as React.MouseEvent<HTMLButtonElement>);

    expect(onChange).toHaveBeenNthCalledWith(1, "list");
    expect(onChange).toHaveBeenNthCalledWith(2, "grid");
  });
});
