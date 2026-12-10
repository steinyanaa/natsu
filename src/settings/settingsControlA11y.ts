export function toggleSettingAriaLabel(label: string, fallback = "开关"): string {
  return label.trim() || fallback;
}
