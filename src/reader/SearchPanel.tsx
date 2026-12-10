import { Search, X } from "lucide-react";
import { useCallback, useEffect, useRef, useState } from "react";
import type * as React from "react";
import type { ParsedTextDocument } from "../types";
import { activeSearchResultId, searchResultCountLabel, searchResultOptionId } from "./searchPanelA11y";
import { createSearchWorkerCode, type SearchResult } from "./searchChapters";
import { resolveSearchPanelKey } from "./searchPanelKeyboard";

function createSearchWorker(): Worker {
  const code = createSearchWorkerCode();
  const blob = new Blob([code], { type: "application/javascript" });
  const url = URL.createObjectURL(blob);
  const worker = new Worker(url);
  URL.revokeObjectURL(url);
  return worker;
}

export function SearchPanel({
  chapters,
  open,
  onClose,
  onJump,
}: {
  chapters: ParsedTextDocument["chapters"];
  open: boolean;
  onClose: () => void;
  onJump: (chapterId: string, searchText: string) => void;
}) {
  const [query, setQuery] = useState("");
  const [results, setResults] = useState<SearchResult[]>([]);
  const [activeIndex, setActiveIndex] = useState(0);
  const inputRef = useRef<HTMLInputElement>(null);
  const searchTimerRef = useRef<number | undefined>(undefined);
  const workerRef = useRef<Worker | null>(null);
  const indexedChaptersRef = useRef<ParsedTextDocument["chapters"] | null>(null);
  const searchIdRef = useRef(0);

  useEffect(() => {
    if (open) {
      const focusTimer = window.setTimeout(() => inputRef.current?.focus(), 50);
      return () => window.clearTimeout(focusTimer);
    } else {
      window.clearTimeout(searchTimerRef.current);
      searchIdRef.current += 1;
      setQuery("");
      setResults([]);
      setActiveIndex(0);
    }
  }, [open]);

  useEffect(() => {
    return () => {
      window.clearTimeout(searchTimerRef.current);
      workerRef.current?.terminate();
      workerRef.current = null;
      indexedChaptersRef.current = null;
    };
  }, []);

  const runSearch = useCallback((q: string) => {
    if (q.trim().length < 1) {
      searchIdRef.current += 1;
      setResults([]);
      setActiveIndex(0);
      return;
    }

    // Create worker on first use
    if (!workerRef.current) {
      const worker = createSearchWorker();
      worker.onmessage = (e: MessageEvent<{ id: number; results: SearchResult[] }>) => {
        // Ignore stale results from previous searches
        if (e.data.id !== searchIdRef.current) return;
        setResults(e.data.results);
        setActiveIndex(0);
      };
      workerRef.current = worker;
      indexedChaptersRef.current = null;
    }

    const id = ++searchIdRef.current;
    const worker = workerRef.current;

    if (indexedChaptersRef.current !== chapters) {
      // Prepare lightweight data to send once per chapters reference (only id, title, plainText)
      const chaptersData = chapters.map((ch) => ({
        id: ch.id,
        title: ch.title,
        plainText: ch.plainText ?? "",
      }));
      worker.postMessage({ type: "index", chapters: chaptersData });
      indexedChaptersRef.current = chapters;
    }

    worker.postMessage({ type: "query", id, query: q });
  }, [chapters]);

  const search = useCallback((q: string) => {
    setQuery(q);
    window.clearTimeout(searchTimerRef.current);
    searchTimerRef.current = window.setTimeout(() => runSearch(q), 350);
  }, [runSearch]);

  const jump = (result: SearchResult) => {
    onJump(result.chapterId, query);
    onClose();
  };

  const activeResultId = activeSearchResultId(results.length, activeIndex);

  if (!open) return null;

  return (
    <div className="search-panel-overlay" onClick={onClose}>
      <div
        className="search-panel"
        role="dialog"
        aria-modal="true"
        aria-label="全书搜索"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="search-panel-input-row">
          <Search size={16} className="search-icon" />
          <input
            ref={inputRef}
            className="search-panel-input"
            value={query}
            placeholder="在本书中搜索…"
            role="combobox"
            aria-label="在本书中搜索"
            aria-controls="search-results"
            aria-expanded={results.length > 0}
            aria-activedescendant={activeResultId}
            onChange={(e) => search(e.target.value)}
            onKeyDown={(e) => {
              const action = resolveSearchPanelKey(e.key, results.length, activeIndex);
              if (!action) {
                return;
              }

              if (action.preventDefault) {
                e.preventDefault();
              }

              if (action.type === "close") {
                onClose();
              } else if (action.type === "jump") {
                jump(results[action.nextIndex]);
              } else {
                setActiveIndex(action.nextIndex);
              }
            }}
          />
          <span className="search-count" role="status" aria-live="polite">
            {searchResultCountLabel(results.length)}
          </span>
          <button className="icon-button pressable" type="button" aria-label="关闭搜索" onClick={onClose}><X size={16} /></button>
        </div>
        {results.length > 0 && (
          <div id="search-results" className="search-results" role="listbox">
            {results.map((result, i) => (
              <button
                id={searchResultOptionId(i)}
                key={`${result.chapterId}-${result.matchOffset}`}
                className={`search-result-item ${i === activeIndex ? "active" : ""}`}
                type="button"
                role="option"
                aria-selected={i === activeIndex}
                onClick={() => jump(result)}
              >
                <span className="search-result-chapter">{result.chapterTitle}</span>
                <span className="search-result-snippet">
                  {result.snippet.slice(0, result.matchOffset)}
                  <mark>{result.snippet.slice(result.matchOffset, result.matchOffset + result.matchLength)}</mark>
                  {result.snippet.slice(result.matchOffset + result.matchLength)}
                </span>
              </button>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
