import type * as React from "react";

export type GlassCapsuleVariant = "toolbar" | "scrubber" | "hud" | "icon-button" | "popover";
export type GlassCapsuleTone = "auto" | "light" | "dark";

type AdaptiveGlassCapsuleProps<T extends React.ElementType = "div"> = {
  as?: T;
  variant?: GlassCapsuleVariant;
  tone?: GlassCapsuleTone;
  /** Optional 0..1 backing opacity boost from edge luminance sampling. */
  backingBoost?: number;
  className?: string;
  style?: React.CSSProperties;
  children?: React.ReactNode;
} & Omit<React.ComponentPropsWithoutRef<T>, "as" | "className" | "style" | "children">;

/**
 * Shared adaptive Liquid Glass surface with a defined specular rim stroke,
 * dynamic edge-luminance backing boost, and automatic opaque high-contrast
 * fallbacks under Reduce Transparency / Increase Contrast.
 */
export function AdaptiveGlassCapsule<T extends React.ElementType = "div">({
  as,
  variant = "toolbar",
  tone = "auto",
  backingBoost = 0,
  className,
  style,
  children,
  ...rest
}: AdaptiveGlassCapsuleProps<T>) {
  const Component = (as ?? "div") as React.ElementType;
  const clampedBoost = Math.max(0, Math.min(1, Number.isFinite(backingBoost) ? backingBoost : 0));
  const mergedClassName = className
    ? `adaptive-glass-capsule ${className}`
    : "adaptive-glass-capsule";
  const mergedStyle = {
    ...style,
    "--glass-backing-boost": clampedBoost
  } as React.CSSProperties;

  return (
    <Component
      className={mergedClassName}
      data-glass-variant={variant}
      data-glass-tone={tone === "auto" ? undefined : tone}
      style={mergedStyle}
      {...rest}
    >
      {children}
    </Component>
  );
}
