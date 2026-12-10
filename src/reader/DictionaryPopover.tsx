import type * as React from "react";
import { useEffect, useLayoutEffect, useRef, useState } from "react";
import type { DictionaryEntry } from "./dictionary";
import { lookupWord } from "./dictionary";
import { ExternalLink } from "lucide-react";
import { clampDictionaryPopoverPosition, type AnchorRect } from "./selectionMenuState";

interface DictionaryPopoverProps {
  word: string;
  x: number;
  y: number;
  placement?: "above" | "below";
  anchorRect?: AnchorRect;
  onClose: () => void;
}

export function DictionaryPopover({ word, x, y, placement = "above", anchorRect, onClose }: DictionaryPopoverProps) {
  const popoverRef = useRef<HTMLDivElement>(null);
  const [entries, setEntries] = useState<DictionaryEntry[] | null>(null);
  const [loading, setLoading] = useState(true);
  const [position, setPosition] = useState({ x, y, placement });

  useEffect(() => {
    setPosition({ x, y, placement });
  }, [x, y, placement]);

  useEffect(() => {
    setLoading(true);
    setEntries(null);
    lookupWord(word).then((results) => {
      setEntries(results);
      setLoading(false);
    });
  }, [word]);

  useLayoutEffect(() => {
    const el = popoverRef.current;
    if (!el || !anchorRect) {
      return;
    }
    const next = clampDictionaryPopoverPosition(
      anchorRect,
      { width: window.innerWidth, height: window.innerHeight },
      { width: el.offsetWidth || 320, height: el.offsetHeight || 180 }
    );
    setPosition(next);
  }, [anchorRect, loading, entries]);

  const openOnline = () => {
    const url = `https://www.google.com/search?q=${encodeURIComponent(word)}+meaning`;
    void window.readerApi?.openExternal(url);
    onClose();
  };

  return (
    <div
      ref={popoverRef}
      className="dict-popover"
      data-placement={position.placement}
      style={{ left: position.x, top: position.y }}
      onPointerDown={(e) => e.stopPropagation()}
    >
      <div className="dict-popover-word">{word}</div>
      {loading && <div className="dict-popover-loading">查询中…</div>}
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
      {!loading && (!entries || entries.length === 0) && (
        <div className="dict-popover-empty">未找到本地释义</div>
      )}
      <button className="dict-online-btn" onClick={openOnline}>
        <ExternalLink size={12} />
        在线查询
      </button>
    </div>
  );
}
