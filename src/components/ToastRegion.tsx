import { useCallback, useEffect, useRef, useState } from "react";
import type * as React from "react";
import { readerToastA11y } from "../reader/readerToastA11y";

export interface ToastItem {
  id: number;
  message: string;
  actionLabel?: string;
  onAction?: () => void;
  durationMs?: number;
  persistent?: boolean;
  dismissLabel?: string;
}

export type ShowToastInput = Omit<ToastItem, "id">;

export interface ToastRegionA11y {
  role: "status";
  ariaLive: "polite";
  ariaAtomic: true;
  actionAriaLabel?: string;
  dismissAriaLabel: string;
}

export function toastRegionA11y(actionLabel?: string, dismissLabel?: string): ToastRegionA11y {
  const base = readerToastA11y(actionLabel);
  const safeDismiss = dismissLabel?.trim();
  return {
    ...base,
    dismissAriaLabel: safeDismiss || "关闭通知"
  };
}

export function isToastPersistent(toast: Pick<ToastItem, "onAction" | "persistent">): boolean {
  return Boolean(toast.persistent || toast.onAction);
}

export interface ToastTimerController {
  start: (durationMs: number, onExpire: () => void) => void;
  pause: () => void;
  resume: () => void;
  clear: () => void;
  isPaused: () => boolean;
  getRemainingMs: () => number;
}

export function createToastTimerController(
  now: () => number = () => Date.now(),
  schedule: (cb: () => void, ms: number) => ReturnType<typeof setTimeout> = (cb, ms) => setTimeout(cb, ms),
  cancel: (id: ReturnType<typeof setTimeout>) => void = (id) => clearTimeout(id)
): ToastTimerController {
  let timerId: ReturnType<typeof setTimeout> | undefined;
  let remainingMs = 0;
  let startedAt = 0;
  let paused = false;
  let callback: (() => void) | undefined;

  const clearTimerOnly = () => {
    if (timerId !== undefined) {
      cancel(timerId);
      timerId = undefined;
    }
  };

  const clear = () => {
    clearTimerOnly();
    remainingMs = 0;
    startedAt = 0;
    paused = false;
    callback = undefined;
  };

  const arm = () => {
    clearTimerOnly();
    if (!callback || remainingMs <= 0) {
      return;
    }
    startedAt = now();
    const cb = callback;
    timerId = schedule(() => {
      clear();
      cb();
    }, remainingMs);
  };

  const start = (durationMs: number, onExpire: () => void) => {
    clear();
    if (durationMs <= 0) {
      onExpire();
      return;
    }
    remainingMs = durationMs;
    callback = onExpire;
    paused = false;
    arm();
  };

  const pause = () => {
    if (paused || timerId === undefined) {
      return;
    }
    clearTimerOnly();
    const elapsed = Math.max(0, now() - startedAt);
    remainingMs = Math.max(0, remainingMs - elapsed);
    paused = true;
  };

  const resume = () => {
    if (!paused || !callback) {
      return;
    }
    paused = false;
    if (remainingMs <= 0) {
      const cb = callback;
      clear();
      cb();
      return;
    }
    arm();
  };

  return {
    start,
    pause,
    resume,
    clear,
    isPaused: () => paused,
    getRemainingMs: () => remainingMs
  };
}

export interface UseToastResult {
  toast: ToastItem | undefined;
  showToast: (input: ShowToastInput) => void;
  dismissToast: () => void;
  pauseToast: () => void;
  resumeToast: () => void;
}

const DEFAULT_PASSIVE_TOAST_MS = 1600;

export function useToast(): UseToastResult {
  const [toast, setToast] = useState<ToastItem | undefined>();
  const nextIdRef = useRef(1);
  const timerRef = useRef<ToastTimerController | null>(null);
  const hoveredRef = useRef(false);
  const focusedRef = useRef(false);

  if (!timerRef.current) {
    timerRef.current = createToastTimerController();
  }

  const dismissToast = useCallback(() => {
    timerRef.current?.clear();
    hoveredRef.current = false;
    focusedRef.current = false;
    setToast(undefined);
  }, []);

  const showToast = useCallback((input: ShowToastInput) => {
    timerRef.current?.clear();
    hoveredRef.current = false;
    focusedRef.current = false;
    const id = nextIdRef.current++;
    const next: ToastItem = { ...input, id };
    setToast(next);

    if (!isToastPersistent(next)) {
      const duration = next.durationMs ?? DEFAULT_PASSIVE_TOAST_MS;
      timerRef.current?.start(duration, () => {
        setToast((current) => (current?.id === id ? undefined : current));
      });
    }
  }, []);

  const pauseToast = useCallback(() => {
    timerRef.current?.pause();
  }, []);

  const resumeToast = useCallback(() => {
    if (!hoveredRef.current && !focusedRef.current) {
      timerRef.current?.resume();
    }
  }, []);

  useEffect(() => {
    const controller = timerRef.current;
    return () => {
      controller?.clear();
    };
  }, []);

  return {
    toast,
    showToast,
    dismissToast,
    pauseToast,
    resumeToast
  };
}

export interface ToastRegionProps {
  toast: ToastItem | undefined;
  onDismiss: () => void;
  onPause?: () => void;
  onResume?: () => void;
  dismissLabel?: string;
}

export function ToastRegion({
  toast,
  onDismiss,
  onPause,
  onResume,
  dismissLabel
}: ToastRegionProps) {
  const a11y = toastRegionA11y(toast?.actionLabel, toast?.dismissLabel ?? dismissLabel);
  const hoveredRef = useRef(false);
  const focusedRef = useRef(false);

  useEffect(() => {
    hoveredRef.current = false;
    focusedRef.current = false;
  }, [toast?.id]);

  useEffect(() => {
    if (!toast) {
      return;
    }
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        onDismiss();
      }
    };
    window.addEventListener("keydown", handleKeyDown);
    return () => window.removeEventListener("keydown", handleKeyDown);
  }, [toast, onDismiss]);

  const handlePointerEnter = () => {
    hoveredRef.current = true;
    onPause?.();
  };

  const handlePointerLeave = () => {
    hoveredRef.current = false;
    if (!focusedRef.current) {
      onResume?.();
    }
  };

  const handleFocus = () => {
    focusedRef.current = true;
    onPause?.();
  };

  const handleBlur = (event: React.FocusEvent<HTMLDivElement>) => {
    if (event.currentTarget.contains(event.relatedTarget as Node | null)) {
      return;
    }
    focusedRef.current = false;
    if (!hoveredRef.current) {
      onResume?.();
    }
  };

  const handleAction = () => {
    const action = toast?.onAction;
    onDismiss();
    action?.();
  };

  return (
    <div
      className="reader-toast-region"
      role={a11y.role}
      aria-live={a11y.ariaLive}
      aria-atomic={a11y.ariaAtomic}
    >
      {toast ? (
        <div
          key={toast.id}
          className={`reader-toast${toast.onAction ? " actionable" : ""}`}
          onPointerEnter={handlePointerEnter}
          onPointerLeave={handlePointerLeave}
          onFocus={handleFocus}
          onBlur={handleBlur}
        >
          <span>{toast.message}</span>
          {toast.actionLabel && toast.onAction ? (
            <button
              type="button"
              className="reader-toast-action"
              aria-label={a11y.actionAriaLabel}
              onClick={handleAction}
            >
              {toast.actionLabel}
            </button>
          ) : null}
          <button
            type="button"
            className="reader-toast-close"
            aria-label={a11y.dismissAriaLabel}
            onClick={onDismiss}
          >
            ×
          </button>
        </div>
      ) : null}
    </div>
  );
}
