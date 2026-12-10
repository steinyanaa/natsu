import type * as React from "react";

export interface IconButtonProps
  extends Omit<
    React.ButtonHTMLAttributes<HTMLButtonElement>,
    "aria-label" | "aria-pressed" | "aria-expanded" | "aria-controls"
  > {
  label: string;
  pressed?: boolean;
  expanded?: boolean;
  controls?: string;
  ref?: React.Ref<HTMLButtonElement>;
}

export function IconButton({
  label,
  title,
  type = "button",
  pressed,
  expanded,
  controls,
  children,
  ref,
  ...rest
}: IconButtonProps) {
  return (
    <button
      ref={ref}
      type={type}
      aria-label={label}
      title={title ?? label}
      aria-pressed={pressed}
      aria-expanded={expanded}
      aria-controls={controls}
      {...rest}
    >
      {children != null ? (
        <span aria-hidden="true" style={{ display: "contents" }}>
          {children}
        </span>
      ) : null}
    </button>
  );
}
