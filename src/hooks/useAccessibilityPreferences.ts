import { useEffect, useState } from "react";

export interface AccessibilityPreferences {
  reduceTransparency: boolean;
  increaseContrast: boolean;
}

export function resolveAccessibilityPreferences(flags: {
  prefersReducedTransparency: boolean;
  prefersMoreContrast: boolean;
  forcedColors: boolean;
}): AccessibilityPreferences {
  const increaseContrast = flags.prefersMoreContrast || flags.forcedColors;
  return {
    reduceTransparency: flags.prefersReducedTransparency || increaseContrast,
    increaseContrast
  };
}

/**
 * Observes OS accessibility settings (`prefers-reduced-transparency`,
 * `prefers-contrast: more`, `forced-colors: active`) and reflects them
 * onto `document.documentElement` so glass capsules swap to opaque
 * high-contrast surfaces with explicit 1px borders.
 */
export function useAccessibilityPreferences(): AccessibilityPreferences {
  const [prefs, setPrefs] = useState<AccessibilityPreferences>({
    reduceTransparency: false,
    increaseContrast: false
  });

  useEffect(() => {
    if (typeof window === "undefined" || typeof window.matchMedia !== "function") {
      return;
    }

    const reducedTransparencyMq = window.matchMedia("(prefers-reduced-transparency: reduce)");
    const moreContrastMq = window.matchMedia("(prefers-contrast: more)");
    const forcedColorsMq = window.matchMedia("(forced-colors: active)");

    const update = () => {
      const next = resolveAccessibilityPreferences({
        prefersReducedTransparency: reducedTransparencyMq.matches,
        prefersMoreContrast: moreContrastMq.matches,
        forcedColors: forcedColorsMq.matches
      });
      setPrefs(next);

      const root = document.documentElement;
      if (next.reduceTransparency) {
        root.dataset.reduceTransparency = "true";
      } else {
        root.removeAttribute("data-reduce-transparency");
      }
      if (next.increaseContrast) {
        root.dataset.increaseContrast = "true";
      } else {
        root.removeAttribute("data-increase-contrast");
      }
    };

    update();
    reducedTransparencyMq.addEventListener("change", update);
    moreContrastMq.addEventListener("change", update);
    forcedColorsMq.addEventListener("change", update);

    return () => {
      reducedTransparencyMq.removeEventListener("change", update);
      moreContrastMq.removeEventListener("change", update);
      forcedColorsMq.removeEventListener("change", update);
    };
  }, []);

  return prefs;
}
