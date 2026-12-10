import { BookOpen, Copy, MessageSquarePlus } from "lucide-react";
import { IconButton } from "../components/IconButton";
import { createTranslator, type TranslationKey } from "../i18n";
import { shouldShowDictionaryAction } from "./selectionMenuState";

const HIGHLIGHT_COLORS: Array<{
  id: "yellow" | "green" | "blue" | "pink";
  bg: string;
  labelKey: TranslationKey;
}> = [
  { id: "yellow", bg: "#FFEB3B", labelKey: "highlightYellow" },
  { id: "green", bg: "#A5D6A7", labelKey: "highlightGreen" },
  { id: "blue", bg: "#90CAF9", labelKey: "highlightBlue" },
  { id: "pink", bg: "#F48FB1", labelKey: "highlightPink" },
];

const defaultTranslator = createTranslator("zh-CN");

export function SelectionMenu({
  x,
  y,
  onHighlight,
  onCopy,
  onNote,
  onLookup,
  selectedText,
  t = defaultTranslator,
}: {
  x: number;
  y: number;
  onHighlight: (color: "yellow" | "green" | "blue" | "pink") => void;
  onCopy: () => void;
  onNote: () => void;
  onLookup?: (word: string) => void;
  selectedText?: string;
  t?: ReturnType<typeof createTranslator>;
}) {
  const canLookup = Boolean(onLookup) && shouldShowDictionaryAction(true, selectedText);

  return (
    <div
      className="selection-menu"
      role="toolbar"
      aria-label={t("selectionMenu")}
      style={{ left: x, top: y }}
      onPointerDown={(event) => event.preventDefault()}
    >
      <IconButton className="selection-menu-btn" onClick={onCopy} label={t("copySelection")}>
        <Copy size={16} />
      </IconButton>
      <div className="selection-menu-divider" />
      <div className="selection-menu-colors" role="group" aria-label={t("highlightColors")}>
        {HIGHLIGHT_COLORS.map(({ id, bg, labelKey }) => (
          <IconButton
            key={id}
            className="selection-color-dot"
            style={{ background: bg }}
            label={t(labelKey)}
            onClick={() => onHighlight(id)}
          />
        ))}
      </div>
      <div className="selection-menu-divider" />
      <IconButton className="selection-menu-btn" onClick={onNote} label={t("addNote")}>
        <MessageSquarePlus size={16} />
      </IconButton>
      {canLookup ? (
        <>
          <div className="selection-menu-divider" />
          <IconButton
            className="selection-menu-btn"
            onClick={() => onLookup?.(selectedText!.trim())}
            label={t("lookupDictionary")}
          >
            <BookOpen size={16} />
          </IconButton>
        </>
      ) : null}
    </div>
  );
}
