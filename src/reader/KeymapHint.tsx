import { useId } from "react";
import { X } from "lucide-react";
import { ModalDialog } from "../components/ModalDialog";

interface KeymapEntry {
  keys: string;
  description: string;
  singleKey?: boolean;
}

const ENTRIES: KeymapEntry[] = [
  { keys: "← →", description: "翻页 / 滚动" },
  { keys: "↑ ↓", description: "上下滚动" },
  { keys: "Ctrl/⌘ + F", description: "搜索" },
  { keys: "Space", description: "自动滚动", singleKey: true },
  { keys: ",  .", description: "滚动速度 - / +", singleKey: true },
  { keys: "I", description: "沉浸模式", singleKey: true },
  { keys: "[  ]", description: "亮度 -5% / +5%", singleKey: true },
  { keys: "+  -", description: "缩放（手动模式）" },
  { keys: "?", description: "显示 / 隐藏此面板", singleKey: true },
  { keys: "Esc", description: "关闭面板 / 搜索" }
];

export function KeymapHint({
  onClose,
  singleKeyShortcuts = true,
  onToggleSingleKeyShortcuts
}: {
  onClose: () => void;
  singleKeyShortcuts?: boolean;
  onToggleSingleKeyShortcuts?: (enabled: boolean) => void;
}) {
  const titleId = useId();

  return (
    <ModalDialog
      dialogClassName="keymap-hint-dialog"
      ariaLabelledBy={titleId}
      onClose={onClose}
    >
      <div className="keymap-hint">
        <div className="keymap-hint-header">
          <span id={titleId}>快捷键</span>
          <button type="button" className="icon-button pressable" onClick={onClose} aria-label="关闭">
            <X size={16} />
          </button>
        </div>
        {onToggleSingleKeyShortcuts && (
          <div className="keymap-hint-toggle">
            <span>单键快捷键</span>
            <button
              type="button"
              className={`toggle-switch ${singleKeyShortcuts ? "checked" : ""}`}
              role="switch"
              aria-checked={singleKeyShortcuts}
              aria-label={`单键快捷键：${singleKeyShortcuts ? "已开启" : "已关闭"}`}
              onClick={() => onToggleSingleKeyShortcuts(!singleKeyShortcuts)}
            >
              <i className="toggle-thumb" />
            </button>
          </div>
        )}
        <ul className="keymap-hint-list">
          {ENTRIES.map((entry) => (
            <li
              key={entry.keys}
              className={entry.singleKey && !singleKeyShortcuts ? "keymap-disabled" : undefined}
            >
              <kbd>{entry.keys}</kbd>
              <span>{entry.description}</span>
            </li>
          ))}
        </ul>
      </div>
    </ModalDialog>
  );
}
