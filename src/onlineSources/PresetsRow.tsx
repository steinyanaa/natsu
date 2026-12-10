import type * as React from "react";
import { useId, useState } from "react";
import { Check, Plus } from "lucide-react";
import type { BookSourcePreset, OnlineSource } from "../types";
import { BOOK_SOURCE_PRESETS } from "./presets";

function defaultId(): string {
  return `preset-${Date.now()}`;
}

export function PresetsRow({
  currentSources,
  onAdd
}: {
  currentSources: OnlineSource[];
  onAdd: (source: OnlineSource) => void;
}) {
  const [promptId, setPromptId] = useState<string | null>(null);
  const [urlDraft, setUrlDraft] = useState("");
  const mirrorUrlId = useId();

  const isActive = (preset: BookSourcePreset) =>
    currentSources.some((s) => s.id === preset.id || (s.name === preset.name && s.kind === preset.kind));

  const handleChipClick = (preset: BookSourcePreset) => {
    if (isActive(preset)) return;
    if (preset.requiresUserUrl) {
      setPromptId(preset.id);
      setUrlDraft("");
    } else {
      onAdd({
        id: preset.id,
        name: preset.name,
        enabled: true,
        kind: preset.kind,
        value: preset.value
      });
    }
  };

  const confirmUrl = (preset: BookSourcePreset) => {
    if (!urlDraft.trim()) return;
    const baseUrl = urlDraft.trim().replace(/\/$/, "");

    let kind = preset.kind;
    let value: string;

    if (preset.id === "zlibrary") {
      // Z-library has a JS-PoW anti-bot challenge that sets a cookie via
      // an in-page proof-of-work loop and then reloads. We need renderJs:true
      // to run that JS in an Electron BrowserWindow and waitForSelector to
      // wait for the real results page to appear after the reload.
      //
      // The result list uses <z-bookcard> custom elements whose attributes
      // directly carry the download URL (`download="/dl/abc"`), file format
      // (`extension="epub"`), and title/author live in [slot="title"] /
      // [slot="author"] children. The /dl/ URL has no file extension, so
      // we read the format from the `extension` attribute via formatAttr.
      kind = "html";
      value = JSON.stringify({
        adapter: "html",
        searchUrl: `${baseUrl}/s/{query}`,
        baseUrl,
        renderJs: true,
        waitForSelector: "z-bookcard",
        timeout: 20000,
        delay: 500,
        itemSelector: "z-bookcard",
        titleSelector: '[slot="title"]',
        authorSelector: '[slot="author"]',
        downloadSelector: "z-bookcard",
        downloadAttr: "download",
        formatAttr: "extension",
        coverSelector: "img",
        coverAttr: "data-src,src",
        sourceName: preset.name,
        headers: {
          "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
        }
      });
    } else {
      value = baseUrl;
    }

    onAdd({
      id: defaultId(),
      name: preset.name,
      enabled: true,
      kind,
      value
    });
    setPromptId(null);
    setUrlDraft("");
  };

  return (
    <div className="presets-row">
      <p className="presets-label">预设书源</p>
      <div className="presets-chips" role="group" aria-label="预设书源">
        {BOOK_SOURCE_PRESETS.map((preset) => {
          const active = isActive(preset);
          return (
            <button
              key={preset.id}
              type="button"
              title={preset.description}
              className={`preset-chip${active ? " active" : ""}`}
              aria-pressed={active}
              onClick={() => handleChipClick(preset)}
            >
              {active ? <Check size={13} aria-hidden="true" /> : <Plus size={13} aria-hidden="true" />}
              {preset.name}
            </button>
          );
        })}
      </div>
      {promptId && (() => {
        const preset = BOOK_SOURCE_PRESETS.find((p) => p.id === promptId)!;
        return (
          <div className="preset-url-prompt">
            <label htmlFor={mirrorUrlId} className="preset-url-hint">
              {preset.description} — 请粘贴镜像地址：
            </label>
            <div className="preset-url-row">
              <input
                id={mirrorUrlId}
                className="source-input"
                placeholder="https://..."
                value={urlDraft}
                onChange={(e) => setUrlDraft(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === "Enter") confirmUrl(preset);
                  if (e.key === "Escape") setPromptId(null);
                }}
                autoFocus
              />
              <button type="button" className="btn-primary small" onClick={() => confirmUrl(preset)}>
                添加
              </button>
              <button type="button" className="btn-ghost small" onClick={() => setPromptId(null)}>
                取消
              </button>
            </div>
          </div>
        );
      })()}
    </div>
  );
}
