import { toggleSettingAriaLabel } from "../settings/settingsControlA11y";

export interface SwitchButtonProps {
  label: string;
  checked: boolean;
  onChange: (checked: boolean) => void;
  className?: string;
  disabled?: boolean;
  fallbackLabel?: string;
}

export function SwitchButton({
  label,
  checked,
  onChange,
  className,
  disabled,
  fallbackLabel
}: SwitchButtonProps) {
  const ariaLabel = toggleSettingAriaLabel(label, fallbackLabel);
  return (
    <button
      className={`toggle-switch ${checked ? "checked" : ""}${className ? ` ${className}` : ""}`}
      type="button"
      role="switch"
      aria-checked={checked}
      aria-label={ariaLabel}
      title={ariaLabel}
      disabled={disabled}
      onClick={() => onChange(!checked)}
    >
      <i className="toggle-thumb" aria-hidden="true" />
    </button>
  );
}
