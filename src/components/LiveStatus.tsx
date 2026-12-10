import * as React from "react";

export type LiveStatusVariant = "status" | "alert";

export interface LiveStatusA11yProps {
  role: "status" | "alert";
  "aria-live": "polite" | "assertive";
  "aria-atomic": true;
}

export function liveStatusA11y(variant: LiveStatusVariant = "status"): LiveStatusA11yProps {
  if (variant === "alert") {
    return {
      role: "alert",
      "aria-live": "assertive",
      "aria-atomic": true
    };
  }
  return {
    role: "status",
    "aria-live": "polite",
    "aria-atomic": true
  };
}

function hasLiveContent(children: React.ReactNode): boolean {
  if (children === null || children === undefined || typeof children === "boolean") {
    return false;
  }
  if (typeof children === "string") {
    return children.trim().length > 0;
  }
  if (Array.isArray(children)) {
    return children.some(hasLiveContent);
  }
  return true;
}

export interface LiveStatusProps extends React.HTMLAttributes<HTMLElement> {
  variant?: LiveStatusVariant;
  as?: "div" | "span" | "p";
  children?: React.ReactNode;
}

export function LiveStatus({
  variant = "status",
  as = "div",
  className,
  children,
  ...rest
}: LiveStatusProps) {
  const a11y = liveStatusA11y(variant);
  const populated = hasLiveContent(children);
  const Tag = as;

  return (
    <Tag
      {...rest}
      {...a11y}
      className={populated ? className : "sr-only"}
    >
      {populated ? children : null}
    </Tag>
  );
}
