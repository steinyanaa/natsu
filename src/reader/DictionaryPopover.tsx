import { useEffect, useRef, useState } from "react";
import { ExternalLink, X } from "lucide-react";
import { LiveStatus } from "../components/LiveStatus";
import { useDialogFocus } from "../components/useDialogFocus";
import type { DictionaryEntry } from "./dictionary";
import { lookupWord } from "./dictionary";

interface DictionaryPopoverProps {
  word: string;
  x: number;
  y: number;
  onClose: () => void;
}

export function DictionaryPopover({ word, x, y, onClose }: DictionaryPopoverProps) {
  const [entries, setEntries] = useState<DictionaryEntry[] | null>(null);
  const [loading, setLoading] = useState(true);
  const popoverRef = useRef<HTMLDivElement | null>(null);
  const closeButtonRef = useRef<HTMLButtonElement | null>(null);

  useDialogFocus({
    open: true,
    containerRef: popoverRef,
    initialFocusRef: closeButtonRef,
    onClose
  });

  useEffect(() => {
    setLoading(true);
    setEntries(null);
    lookupWord(word).then((results) => {
      setEntries(results);
      setLoading(false);
    });
  }, [word]);

  const openOnline = () => {
    const url = `https://www.google.com/search?q=${encodeURIComponent(word)}+meaning`;
    void window.readerApi?.openExternal(url);
    onClose();
  };

  return (
    <div
      ref={popoverRef}
      className="dict-popover"
      role="dialog"
      aria-label={`词典释义：${word}`}
      style={{ left: x, top: y }}
      onPointerDown={(e) => e.stopPropagation()}
    >
      <div className="dict-popover-header">
        <div className="dict-popover-word">{word}</div>
        <button
          ref={closeButtonRef}
          type="button"
          className="dict-popover-close"
          onClick={onClose}
          aria-label="关闭词典"
        >
          <X size={14} />
        </button>
      </div>
      <LiveStatus
        as="div"
        variant="status"
        className={loading ? "dict-popover-loading" : "dict-popover-empty"}
      >
        {loading ? "查询中…" : !entries || entries.length === 0 ? "未找到本地释义" : null}
      </LiveStatus>
      {!loading && entries && entries.length > 0 && (
        <div className="dict-popover-entries">
          {entries.map((entry, i) => (
            <div key={i} className="dict-entry">
              <span className="dict-pinyin">{entry.pinyin}</span>
              <span className="dict-defs">{entry.definitions.join("; ")}</span>
            </div>
          ))}
        </div>
      )}
      <button type="button" className="dict-online-btn" onClick={openOnline}>
        <ExternalLink size={12} aria-hidden="true" />
        在线查询
      </button>
    </div>
  );
}
