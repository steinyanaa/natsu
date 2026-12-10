import { useId } from "react";
import { ModalDialog } from "./ModalDialog";

export function ConfirmDialog({
  title,
  body,
  confirmLabel,
  cancelLabel,
  danger,
  onConfirm,
  onCancel
}: {
  title: string;
  body: string;
  confirmLabel: string;
  cancelLabel: string;
  danger?: boolean;
  onConfirm: () => void;
  onCancel: () => void;
}) {
  const titleId = useId();
  const bodyId = useId();

  return (
    <ModalDialog
      role={danger ? "alertdialog" : "dialog"}
      ariaLabelledBy={titleId}
      ariaDescribedBy={bodyId}
      onClose={onCancel}
    >
      <div className="dialog-card">
        <h3 id={titleId}>{title}</h3>
        <p id={bodyId}>{body}</p>
        <div className="dialog-actions">
          <button type="button" className="soft-button pressable" onClick={onCancel}>{cancelLabel}</button>
          <button type="button" className={`primary-button pressable${danger ? " danger" : ""}`} onClick={onConfirm}>{confirmLabel}</button>
        </div>
      </div>
    </ModalDialog>
  );
}
