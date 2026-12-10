import type * as React from "react";
import { useEffect, useRef, type RefObject } from "react";
import {
  getFocusableElements,
  getNextFocusTrapElement,
  isElementFocusable,
  restoreFocusToElement
} from "./useDialogFocus";

export type ModalDialogRole = "dialog" | "alertdialog";

export interface ModalDialogAttributesOptions {
  role?: ModalDialogRole;
  ariaLabel?: string;
  ariaLabelledBy?: string;
  ariaDescribedBy?: string;
}

export function modalDialogAttributes({
  role = "dialog",
  ariaLabel,
  ariaLabelledBy,
  ariaDescribedBy
}: ModalDialogAttributesOptions) {
  return {
    role,
    "aria-modal": true as const,
    ...(ariaLabel ? { "aria-label": ariaLabel } : {}),
    ...(ariaLabelledBy ? { "aria-labelledby": ariaLabelledBy } : {}),
    ...(ariaDescribedBy ? { "aria-describedby": ariaDescribedBy } : {})
  };
}

export interface ModalDialogProps {
  open?: boolean;
  onClose: () => void;
  role?: ModalDialogRole;
  ariaLabel?: string;
  ariaLabelledBy?: string;
  ariaDescribedBy?: string;
  initialFocusRef?: RefObject<HTMLElement | null>;
  dialogClassName?: string;
  closeOnBackdropClick?: boolean;
  children: React.ReactNode;
}

export function ModalDialog({
  open = true,
  onClose,
  role = "dialog",
  ariaLabel,
  ariaLabelledBy,
  ariaDescribedBy,
  initialFocusRef,
  dialogClassName,
  closeOnBackdropClick = true,
  children
}: ModalDialogProps) {
  const dialogRef = useRef<HTMLDialogElement | null>(null);
  const previousFocusRef = useRef<HTMLElement | null>(null);
  const pointerDownOnBackdropRef = useRef(false);
  const onCloseRef = useRef(onClose);
  onCloseRef.current = onClose;

  useEffect(() => {
    const dialog = dialogRef.current;
    if (!dialog || !open) {
      return;
    }

    previousFocusRef.current =
      typeof document !== "undefined" && document.activeElement instanceof HTMLElement
        ? document.activeElement
        : null;

    if (!dialog.open && typeof dialog.showModal === "function") {
      dialog.showModal();
    }

    const preferredTarget = initialFocusRef?.current ?? null;
    if (preferredTarget && isElementFocusable(preferredTarget)) {
      preferredTarget.focus();
    } else {
      const focusables = getFocusableElements(dialog);
      if (focusables.length > 0) {
        focusables[0].focus();
      } else {
        dialog.focus();
      }
    }

    const handleCancel = (event: Event) => {
      event.preventDefault();
      onCloseRef.current();
    };

    dialog.addEventListener("cancel", handleCancel);

    return () => {
      dialog.removeEventListener("cancel", handleCancel);
      if (dialog.open && typeof dialog.close === "function") {
        dialog.close();
      }
      restoreFocusToElement(previousFocusRef.current);
      previousFocusRef.current = null;
    };
  }, [initialFocusRef, open]);

  const handleKeyDown = (event: React.KeyboardEvent<HTMLDialogElement>) => {
    const dialog = dialogRef.current;
    if (!dialog) {
      return;
    }

    if (event.key === "Escape") {
      event.stopPropagation();
      if (typeof dialog.showModal !== "function") {
        event.preventDefault();
        onCloseRef.current();
      }
      return;
    }

    if (event.key !== "Tab") {
      return;
    }

    const focusables = getFocusableElements(dialog);
    if (focusables.length === 0) {
      event.preventDefault();
      dialog.focus();
      return;
    }

    const active = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    const next = getNextFocusTrapElement(focusables, active, event.shiftKey);
    if (next) {
      event.preventDefault();
      next.focus();
    }
  };

  const handlePointerDown = (event: React.PointerEvent<HTMLDialogElement>) => {
    pointerDownOnBackdropRef.current = event.target === dialogRef.current;
  };

  const handleClick = (event: React.MouseEvent<HTMLDialogElement>) => {
    if (closeOnBackdropClick && pointerDownOnBackdropRef.current && event.target === dialogRef.current) {
      onCloseRef.current();
    }
    pointerDownOnBackdropRef.current = false;
  };

  const classes = dialogClassName ? `modal-dialog ${dialogClassName}` : "modal-dialog";

  return (
    <dialog
      ref={dialogRef}
      className={classes}
      tabIndex={-1}
      {...modalDialogAttributes({ role, ariaLabel, ariaLabelledBy, ariaDescribedBy })}
      onKeyDown={handleKeyDown}
      onPointerDown={handlePointerDown}
      onClick={handleClick}
    >
      {children}
    </dialog>
  );
}
