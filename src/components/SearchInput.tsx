import { Search } from "lucide-react";
import type * as React from "react";

export interface SearchInputProps {
  value: string;
  onChange: (value: string) => void;
  label: string;
  placeholder?: string;
  onKeyDown?: React.KeyboardEventHandler<HTMLInputElement>;
  className?: string;
  inputClassName?: string;
  autoFocus?: boolean;
  ref?: React.Ref<HTMLInputElement>;
}

export function SearchInput({
  value,
  onChange,
  label,
  placeholder,
  onKeyDown,
  className,
  inputClassName,
  autoFocus,
  ref
}: SearchInputProps) {
  return (
    <div className={className ? `search-box ${className}` : "search-box"}>
      <Search size={18} aria-hidden="true" />
      <input
        ref={ref}
        type="search"
        className={inputClassName}
        value={value}
        onChange={(event) => onChange(event.target.value)}
        onKeyDown={onKeyDown}
        placeholder={placeholder ?? label}
        aria-label={label}
        autoFocus={autoFocus}
      />
    </div>
  );
}
