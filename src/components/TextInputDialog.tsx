import { useEffect, useId, useRef, useState, type RefObject } from "react";
import { ModalDialog } from "./ModalDialog";
import { shouldSubmitTextInputDialog } from "./textInputDialogKeys";

export function TextInputDialog({
  title,
  body,
  initialValue = "",
  placeholder,
  confirmLabel,
  cancelLabel,
  multiline,
  onConfirm,
  onCancel
}: {
  title: string;
  body?: string;
  initialValue?: string;
  placeholder?: string;
  confirmLabel: string;
  cancelLabel: string;
  multiline?: boolean;
  onConfirm: (value: string) => void;
  onCancel: () => void;
}) {
  const [value, setValue] = useState(initialValue);
  const inputRef = useRef<HTMLInputElement | HTMLTextAreaElement | null>(null);
  const titleId = useId();
  const bodyId = useId();
  const submit = () => onConfirm(value);

  useEffect(() => {
    inputRef.current?.select();
  }, []);

  return (
    <ModalDialog
      ariaLabelledBy={titleId}
      ariaDescribedBy={body ? bodyId : undefined}
      initialFocusRef={inputRef}
      onClose={onCancel}
    >
      <form
        className="dialog-card text-input-dialog"
        onSubmit={(event) => {
          event.preventDefault();
          submit();
        }}
      >
        <h3 id={titleId}>{title}</h3>
        {body ? <p id={bodyId}>{body}</p> : null}
        {multiline ? (
          <textarea
            ref={inputRef as RefObject<HTMLTextAreaElement>}
            className="dialog-text-input multiline"
            aria-label={placeholder || title}
            value={value}
            placeholder={placeholder}
            rows={5}
            onChange={(event) => setValue(event.currentTarget.value)}
            onKeyDown={(event) => {
              if (shouldSubmitTextInputDialog({
                key: event.key,
                multiline: true,
                ctrlKey: event.ctrlKey,
                metaKey: event.metaKey
              })) {
                event.preventDefault();
                submit();
              }
            }}
          />
        ) : (
          <input
            ref={inputRef as RefObject<HTMLInputElement>}
            className="dialog-text-input"
            aria-label={placeholder || title}
            value={value}
            placeholder={placeholder}
            onChange={(event) => setValue(event.currentTarget.value)}
          />
        )}
        <div className="dialog-actions">
          <button className="soft-button pressable" type="button" onClick={onCancel}>{cancelLabel}</button>
          <button className="primary-button pressable" type="submit">{confirmLabel}</button>
        </div>
      </form>
    </ModalDialog>
  );
}
