import { BookOpen, Copy, MessageSquarePlus } from "lucide-react";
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
      aria-label={t("selectionToolbar")}
      style={{ left: x, top: y }}
      onPointerDown={(event) => event.preventDefault()}
    >
      <button
        type="button"
        className="selection-menu-btn"
        onClick={onCopy}
        title={t("copy")}
        aria-label={t("copySelectedText")}
      >
        <Copy size={16} />
      </button>
      <div className="selection-menu-divider" />
      <div className="selection-menu-colors" role="group" aria-label={t("highlightColors")}>
        {HIGHLIGHT_COLORS.map(({ id, bg, labelKey }) => {
          const label = t(labelKey);
          return (
            <button
              key={id}
              type="button"
              className="selection-color-dot"
              style={{ background: bg }}
              title={label}
              aria-label={label}
              onClick={() => onHighlight(id)}
            />
          );
        })}
      </div>
      <div className="selection-menu-divider" />
      <button
        type="button"
        className="selection-menu-btn"
        onClick={onNote}
        title={t("addNote")}
        aria-label={t("addNote")}
      >
        <MessageSquarePlus size={16} />
      </button>
      {canLookup ? (
        <>
          <div className="selection-menu-divider" />
          <button
            type="button"
            className="selection-menu-btn"
            onClick={() => onLookup?.(selectedText!.trim())}
            title={t("dictionary")}
            aria-label={t("lookupDictionary")}
          >
            <BookOpen size={16} />
          </button>
        </>
      ) : null}
    </div>
  );
}
