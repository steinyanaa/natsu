import { useEffect, useRef, type RefObject } from "react";

export const FOCUSABLE_SELECTOR = [
  "a[href]",
  "area[href]",
  "button:not([disabled])",
  'input:not([disabled]):not([type="hidden"])',
  "select:not([disabled])",
  "textarea:not([disabled])",
  '[tabindex]:not([tabindex="-1"])',
  "details > summary:first-of-type",
  '[contenteditable]:not([contenteditable="false"])'
].join(", ");

export interface FocusableElementLike {
  focus: () => void;
  isConnected?: boolean;
  disabled?: boolean;
  hidden?: boolean | string;
  tabIndex?: number;
  getAttribute?: (name: string) => string | null;
  hasAttribute?: (name: string) => boolean;
  closest?: (selector: string) => unknown;
}

export function isElementFocusable(element: FocusableElementLike | null | undefined): element is FocusableElementLike {
  if (!element || typeof element.focus !== "function") {
    return false;
  }
  if (element.isConnected === false) {
    return false;
  }
  if (element.disabled || element.hidden) {
    return false;
  }
  if (typeof element.tabIndex === "number" && element.tabIndex < 0) {
    return false;
  }
  if (element.getAttribute?.("aria-hidden") === "true") {
    return false;
  }
  if (element.hasAttribute?.("inert") || element.closest?.("[inert], [aria-hidden='true']")) {
    return false;
  }
  if (typeof window !== "undefined" && typeof window.getComputedStyle === "function" && element instanceof Element) {
    const style = window.getComputedStyle(element);
    if (style.display === "none" || style.visibility === "hidden") {
      return false;
    }
  }
  return true;
}

export function getFocusableElements(container: HTMLElement | null): HTMLElement[] {
  if (!container || typeof container.querySelectorAll !== "function") {
    return [];
  }
  return Array.from(container.querySelectorAll<HTMLElement>(FOCUSABLE_SELECTOR)).filter((el) =>
    isElementFocusable(el)
  );
}

export function getNextFocusTrapElement<T extends FocusableElementLike>(
  focusables: readonly T[],
  activeElement: T | null,
  shiftKey: boolean
): T | null {
  if (focusables.length === 0) {
    return null;
  }

  const first = focusables[0];
  const last = focusables[focusables.length - 1];
  const currentIndex = activeElement ? focusables.indexOf(activeElement) : -1;

  if (shiftKey) {
    if (currentIndex <= 0) {
      return last;
    }
    return null;
  }

  if (currentIndex === -1 || currentIndex === focusables.length - 1) {
    return first;
  }
  return null;
}

export function restoreFocusToElement(
  previousElement: FocusableElementLike | null,
  fallbackTarget?: FocusableElementLike | null
): boolean {
  if (isElementFocusable(previousElement)) {
    previousElement.focus();
    return true;
  }

  if (fallbackTarget && typeof fallbackTarget.focus === "function" && fallbackTarget.isConnected !== false) {
    fallbackTarget.focus();
    return true;
  }

  if (typeof document !== "undefined") {
    const landmark = document.querySelector<HTMLElement>('main, [role="main"], .library-view, .reader-shell');
    if (landmark) {
      if (!landmark.hasAttribute("tabindex")) {
        landmark.setAttribute("tabindex", "-1");
      }
      landmark.focus();
      return true;
    }
    if (document.body && typeof document.body.focus === "function") {
      document.body.focus();
      return true;
    }
  }

  return false;
}

export interface UseDialogFocusOptions {
  open: boolean;
  containerRef: RefObject<HTMLElement | null>;
  initialFocusRef?: RefObject<HTMLElement | null>;
  onClose?: () => void;
  trapFocus?: boolean;
  closeOnEscape?: boolean;
  restoreFocus?: boolean;
}

export function useDialogFocus({
  open,
  containerRef,
  initialFocusRef,
  onClose,
  trapFocus = true,
  closeOnEscape = true,
  restoreFocus = true
}: UseDialogFocusOptions): void {
  const previousFocusRef = useRef<HTMLElement | null>(null);
  const wasOpenRef = useRef(false);
  const onCloseRef = useRef(onClose);
  onCloseRef.current = onClose;

  useEffect(() => {
    if (!open) {
      if (wasOpenRef.current) {
        wasOpenRef.current = false;
        if (restoreFocus) {
          restoreFocusToElement(previousFocusRef.current);
        }
        previousFocusRef.current = null;
      }
      return;
    }

    wasOpenRef.current = true;
    previousFocusRef.current =
      typeof document !== "undefined" && document.activeElement instanceof HTMLElement
        ? document.activeElement
        : null;

    const container = containerRef.current;
    const preferredTarget = initialFocusRef?.current ?? null;
    if (preferredTarget && isElementFocusable(preferredTarget)) {
      preferredTarget.focus();
    } else {
      const focusables = getFocusableElements(container);
      if (focusables.length > 0) {
        focusables[0].focus();
      } else if (container) {
        if (!container.hasAttribute("tabindex")) {
          container.setAttribute("tabindex", "-1");
        }
        container.focus();
      }
    }

    const handleKeyDown = (event: KeyboardEvent) => {
      if (closeOnEscape && event.key === "Escape") {
        event.preventDefault();
        event.stopPropagation();
        onCloseRef.current?.();
        return;
      }

      if (!trapFocus || event.key !== "Tab") {
        return;
      }

      const activeContainer = containerRef.current;
      if (!activeContainer) {
        return;
      }

      const focusables = getFocusableElements(activeContainer);
      if (focusables.length === 0) {
        event.preventDefault();
        activeContainer.focus();
        return;
      }

      const active = document.activeElement instanceof HTMLElement ? document.activeElement : null;
      const next = getNextFocusTrapElement(focusables, active, event.shiftKey);
      if (next) {
        event.preventDefault();
        next.focus();
      }
    };

    window.addEventListener("keydown", handleKeyDown, true);
    return () => {
      window.removeEventListener("keydown", handleKeyDown, true);
    };
  }, [closeOnEscape, containerRef, initialFocusRef, open, restoreFocus, trapFocus]);

  useEffect(() => {
    return () => {
      if (wasOpenRef.current && restoreFocus) {
        wasOpenRef.current = false;
        restoreFocusToElement(previousFocusRef.current);
        previousFocusRef.current = null;
      }
    };
  }, [restoreFocus]);
}
