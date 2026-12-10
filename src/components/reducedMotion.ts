export function prefersReducedMotion(root?: Element | null): boolean {
  if (typeof window !== "undefined" && typeof window.matchMedia === "function") {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      return true;
    }
  }

  const target = root ?? (typeof document !== "undefined" ? document.documentElement : null);
  if (!target) {
    return false;
  }

  if (target.classList?.contains("reduce-motion")) {
    return true;
  }

  if (target.getAttribute?.("data-motion") === "reduced") {
    return true;
  }

  return false;
}
