import { SwitchButton } from "../components/SwitchButton";

export { SwitchButton };

export function ChoiceList({
  value,
  options,
  ariaLabel,
  className,
  onChange
}: {
  value: string;
  options: [string, string][];
  ariaLabel?: string;
  className?: string;
  onChange: (value: string) => void;
}) {
  const groupLabel = ariaLabel?.trim() || undefined;
  return (
    <div
      className={className ? `choice-list ${className}` : "choice-list"}
      role="group"
      aria-label={groupLabel}
    >
      {options.map(([optionValue, label]) => {
        const selected = optionValue === value;
        return (
          <button
            key={optionValue}
            className={selected ? "active" : ""}
            type="button"
            aria-pressed={selected}
            onClick={() => onChange(optionValue)}
          >
            {label}
          </button>
        );
      })}
    </div>
  );
}

export function ToggleSetting({
  label,
  checked,
  onChange
}: {
  label: string;
  checked: boolean;
  onChange: (checked: boolean) => void;
}) {
  return (
    <div className="toggle-setting">
      <span>{label}</span>
      <SwitchButton label={label} checked={checked} onChange={onChange} />
    </div>
  );
}

export function TextSetting({
  label,
  value,
  placeholder,
  onChange
}: {
  label: string;
  value: string;
  placeholder?: string;
  onChange: (value: string) => void;
}) {
  if (placeholder === "https://example.com/search?q={query}") {
    return null;
  }

  return (
    <label className="text-setting">
      <span>{label}</span>
      <input
        value={value}
        placeholder={placeholder}
        onChange={(event) => onChange(event.target.value)}
      />
    </label>
  );
}

export function CodeTextSetting({
  label,
  value,
  placeholder,
  help,
  onChange
}: {
  label: string;
  value: string;
  placeholder?: string;
  help?: string;
  onChange: (value: string) => void;
}) {
  if (label === "Online source adapter") {
    return null;
  }

  return (
    <label className="text-setting code-text-setting">
      <span>{label}</span>
      <textarea
        value={value}
        placeholder={placeholder}
        rows={10}
        onChange={(event) => onChange(event.target.value)}
      />
      {help ? <pre className="source-config-help">{help}</pre> : null}
    </label>
  );
}

export function ColorSetting({
  label,
  value,
  onChange
}: {
  label: string;
  value: string;
  onChange: (value: string) => void;
}) {
  return (
    <label className="color-setting">
      <span>{label}</span>
      <input type="color" value={value} onChange={(event) => onChange(event.target.value)} />
    </label>
  );
}

export function RangeSetting({
  label,
  value,
  min,
  max,
  step = 1,
  unit = "",
  disabled = false,
  onChange
}: {
  label: string;
  value: number;
  min: number;
  max: number;
  step?: number;
  unit?: string;
  disabled?: boolean;
  onChange: (value: number) => void;
}) {
  return (
    <label className={`range-setting ${disabled ? "disabled" : ""}`}>
      <span>
        {label}
        <strong>
          {value}
          {unit}
        </strong>
      </span>
      <input
        type="range"
        value={value}
        min={min}
        max={max}
        step={step}
        disabled={disabled}
        onChange={(event) => onChange(Number(event.target.value))}
      />
    </label>
  );
}

