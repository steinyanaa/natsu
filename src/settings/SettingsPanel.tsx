import { ChevronRight } from "lucide-react";
import * as React from "react";
import { useId, useState } from "react";
import { IconButton } from "../components/IconButton";
import { SegmentedControl } from "../components/SegmentedControl";
import { useDialogFocus } from "../components/useDialogFocus";
import { contrastRatio } from "../designSystem";
import { createTranslator, type TranslationKey } from "../i18n";
import { PresetsRow } from "../onlineSources/PresetsRow";
import { OnlineSourceManager } from "../onlineSources/OnlineSourceManager";
import { readerFontStack } from "../reader/utils";
import { deriveCustomColorsForMode, isDefaultCustomColors, resolveThemeTokens } from "../themeEngine";
import { themeOptions } from "../themes";
import { defaultCustomSource, parseSourcePack } from "./sourcePack";
import { ChoiceList, CodeTextSetting, ColorSetting, RangeSetting, TextSetting, ToggleSetting } from "./SettingsControls";
import { settingsPanelDialogAttributes } from "./settingsPanelA11y";
import type {
  OnlineSource,
  OnlineSourceKind,
  OnlineSourceTestReport,
  ReaderFontFamily,
  ReaderPreferences,
  ThemeCustomColors,
  WellnessPreferences
} from "../types";

const defaultWellness: WellnessPreferences = {
  pomodoroEnabled: true,
  pomodoroMinutes: 25,
  eveningModeEnabled: true,
  eveningModeStart: "20:00",
  eveningModeEnd: "06:00",
  showDailySummary: true,
};

const fontFamilyOptions: Array<{ id: ReaderFontFamily; label: TranslationKey }> = [
  { id: "serif-cn", label: "fontSerifCn" },
  { id: "anthropic-sans", label: "fontAnthropicSans" },
  { id: "sans", label: "fontSans" },
  { id: "kai", label: "fontKai" },
  { id: "jp-serif", label: "fontJpSerif" },
  { id: "serif-en", label: "fontSerifEn" },
  { id: "custom", label: "fontCustom" }
];

export function SettingsPanel({
  open,
  preferences,
  t,
  onClose,
  onChange
}: {
  open: boolean;
  preferences: ReaderPreferences;
  t: ReturnType<typeof createTranslator>;
  onClose: () => void;
  onChange: (preferences: Partial<ReaderPreferences>) => void;
}) {
  const [systemPrefersDark, setSystemPrefersDark] = useState(() =>
    typeof window !== "undefined" && typeof window.matchMedia === "function"
      ? window.matchMedia("(prefers-color-scheme: dark)").matches
      : false
  );

  React.useEffect(() => {
    if (typeof window === "undefined" || typeof window.matchMedia !== "function") {
      return;
    }
    const media = window.matchMedia("(prefers-color-scheme: dark)");
    const handleChange = () => setSystemPrefersDark(media.matches);
    handleChange();
    media.addEventListener("change", handleChange);
    return () => media.removeEventListener("change", handleChange);
  }, []);

  const updateCustomColor = (key: keyof ThemeCustomColors, value: string) => {
    onChange({
      themeSource: "custom",
      customColors: {
        ...preferences.customColors,
        [key]: value
      }
    });
  };

  const handleThemeSourceChange = (nextSource: ReaderPreferences["themeSource"]) => {
    if (
      nextSource === "custom" &&
      preferences.themeSource !== "custom" &&
      isDefaultCustomColors(preferences.customColors)
    ) {
      onChange({
        themeSource: "custom",
        customColors: deriveCustomColorsForMode(preferences, systemPrefersDark)
      });
      return;
    }
    onChange({ themeSource: nextSource });
  };

  const resetCustomColorsToMode = () => {
    onChange({
      themeSource: "custom",
      customColors: deriveCustomColorsForMode(
        { ...preferences, themeSource: "preset" },
        systemPrefersDark
      )
    });
  };

  const customPreview = React.useMemo(() => {
    const { tokens } = resolveThemeTokens(
      { ...preferences, themeSource: "custom" },
      systemPrefersDark
    );
    const bodyContrast = contrastRatio(tokens.primaryInk, tokens.paperSurface);
    const mutedContrast = contrastRatio(tokens.mutedInk, tokens.paperSurface);
    const buttonContrast = contrastRatio(tokens.onAccent, tokens.accent);
    const passesAA = bodyContrast >= 4.5 && mutedContrast >= 4.5 && buttonContrast >= 4.5;
    return { tokens, passesAA };
  }, [preferences, systemPrefersDark]);
  const [draftSourceName, setDraftSourceName] = useState("");
  const [draftSourceValue, setDraftSourceValue] = useState("");
  const [draftSourceKind, setDraftSourceKind] = useState<OnlineSourceKind>("url");
  const [sourcePackDraft, setSourcePackDraft] = useState("");
  const [sourcePackMessage, setSourcePackMessage] = useState("");
  const [sourcePackIsError, setSourcePackIsError] = useState(false);
  const [sourceTestQuery, setSourceTestQuery] = useState("村上春树");
  const [sourceTestReport, setSourceTestReport] = useState<OnlineSourceTestReport | undefined>();
  const [sourceTestLoadingId, setSourceTestLoadingId] = useState<string | undefined>();
  const panelRef = React.useRef<HTMLElement | null>(null);
  const closeButtonRef = React.useRef<HTMLButtonElement | null>(null);
  const dailyGoalId = useId();
  const dailyGoalUnitId = useId();

  useDialogFocus({
    open,
    containerRef: panelRef,
    initialFocusRef: closeButtonRef,
    onClose
  });

  const updateSource = (sourceId: string, patch: Partial<OnlineSource>) => {
    onChange({
      onlineSources: preferences.onlineSources.map((source) =>
        source.id === sourceId ? { ...source, ...patch } : source
      )
    });
  };

  const removeSource = (sourceId: string) => {
    onChange({
      onlineSources: preferences.onlineSources.filter(
        (source) => source.id !== sourceId || source.kind === "gutenberg"
      )
    });
  };

  const addSource = () => {
    if (!draftSourceValue.trim()) {
      return;
    }

    const nextSource: OnlineSource = {
      ...defaultCustomSource(preferences.onlineSources.length),
      name: draftSourceName.trim() || `Custom Source ${preferences.onlineSources.length}`,
      kind: draftSourceKind,
      value: draftSourceValue.trim()
    };

    onChange({
      onlineSources: [...preferences.onlineSources, nextSource]
    });
    setDraftSourceName("");
    setDraftSourceValue("");
    setDraftSourceKind("url");
  };

  const importSourcePack = () => {
    try {
      const importedSources = parseSourcePack(sourcePackDraft);
      if (!importedSources.length) {
        setSourcePackIsError(true);
        setSourcePackMessage("没有识别到可导入的书源。");
        return;
      }

      const existingKeys = new Set(
        preferences.onlineSources.map((source) => `${source.kind}:${source.name}:${source.value}`)
      );
      const dedupedSources = importedSources.filter((source) => {
        const key = `${source.kind}:${source.name}:${source.value}`;
        if (existingKeys.has(key)) {
          return false;
        }
        existingKeys.add(key);
        return true;
      });

      if (!dedupedSources.length) {
        setSourcePackIsError(true);
        setSourcePackMessage("这些书源已经存在。");
        return;
      }

      onChange({
        onlineSources: [...preferences.onlineSources, ...dedupedSources]
      });
      setSourcePackDraft("");
      setSourcePackIsError(false);
      setSourcePackMessage(`已导入 ${dedupedSources.length} 个书源。`);
    } catch {
      setSourcePackIsError(true);
      setSourcePackMessage("JSON 格式不正确，请检查逗号、引号和括号。");
    }
  };

  const testSource = async (source: OnlineSource) => {
    setSourceTestLoadingId(source.id);
    setSourceTestReport(undefined);
    try {
      const report = await Promise.race([
        window.readerApi.testOnlineSource(sourceTestQuery || "test", source),
        new Promise<OnlineSourceTestReport>((resolve) =>
          window.setTimeout(
            () =>
              resolve({
                ok: false,
                sourceName: source.name,
                kind: source.kind,
                fetched: false,
                renderedJs: source.value.includes('"renderJs": true') || source.value.includes('"renderJs":true'),
                itemCount: 0,
                items: [],
                message: "测试超时：页面加载或详情页解析太慢。可降低 timeout/delay/maxPages，或关闭 renderJs 再试。"
              }),
            45000
          )
        )
      ]);
      setSourceTestReport(report);
    } finally {
      setSourceTestLoadingId(undefined);
    }
  };

  return (
    <>
      <div
        className={`settings-scrim ${open ? "open" : ""}`}
        aria-hidden="true"
        onClick={onClose}
      />
      <aside
        id="settings-panel"
        ref={panelRef}
        className={`settings-panel ${open ? "open" : ""}`}
        {...settingsPanelDialogAttributes(open, "settings-panel-title")}
      >
      <div className="panel-header">
        <div>
          <p className="eyebrow">{t("appearance")}</p>
          <h2 id="settings-panel-title">{t("settings")}</h2>
        </div>
        <IconButton ref={closeButtonRef} className="icon-button pressable" onClick={onClose} label={t("back")}>
          <ChevronRight size={19} />
        </IconButton>
      </div>

      <SettingSection label="外观" />

      {/* Apple 风格阅读器纸色预设 */}
      <SettingGroup label={t("readerPaperPreset")}>
        <div className="reader-preset-row" role="group" aria-label={t("readerPaperPreset")}>
          {(["default", "paper", "quiet", "gray", "night"] as const).map((preset) => {
            const colors: Record<string, { bg: string; label: string }> = {
              default: { bg: "var(--reader-bg)", label: "默认" },
              paper:   { bg: "#fbf0d9", label: "纸黄" },
              quiet:   { bg: "#f7f4ee", label: "米白" },
              gray:    { bg: "#2b2b2b", label: "夜灰" },
              night:   { bg: "#000000", label: "极夜" },
            };
            const { bg, label } = colors[preset];
            const selected = preferences.readerColorPreset === preset;
            return (
              <button
                key={preset}
                type="button"
                className={`reader-preset-dot ${selected ? "active" : ""}`}
                style={{ background: bg }}
                title={label}
                onClick={() => onChange({ readerColorPreset: preset })}
                aria-label={label}
                aria-pressed={selected}
              />
            );
          })}
        </div>
      </SettingGroup>

      <SettingGroup label="阅读亮度">
        <RangeSetting
          label="亮度"
          value={Math.round(preferences.brightness * 100)}
          min={40}
          max={100}
          unit="%"
          onChange={(v) => onChange({ brightness: v / 100 })}
        />
      </SettingGroup>

      <SettingGroup label={t("themeMode")} headingId="setting-group-theme-mode">
        <SegmentedControl
          value={preferences.themeMode}
          ariaLabelledBy="setting-group-theme-mode"
          options={[
            ["system", t("modeSystem")],
            ["light", t("modeLight")],
            ["dark", t("modeDark")]
          ]}
          onChange={(themeMode) => onChange({ themeMode: themeMode as ReaderPreferences["themeMode"] })}
        />
      </SettingGroup>

      <SettingGroup label={t("themeSource")} headingId="setting-group-theme-source">
        <SegmentedControl
          value={preferences.themeSource}
          ariaLabelledBy="setting-group-theme-source"
          options={[
            ["preset", t("sourcePreset")],
            ["seed", t("sourceSeed")],
            ["custom", t("sourceCustom")]
          ]}
          onChange={(themeSource) => handleThemeSourceChange(themeSource as ReaderPreferences["themeSource"])}
        />
      </SettingGroup>

      <SettingGroup label="按封面配色">
        <ToggleSetting
          label="阅读时用封面主色染色"
          checked={preferences.coverTheme ?? true}
          onChange={(coverTheme) => onChange({ coverTheme })}
        />
      </SettingGroup>

      <SettingGroup label={t("theme")}>
        <div className="theme-grid" role="group" aria-label={t("theme")}>
          {themeOptions.map((theme) => {
            const selected = preferences.theme === theme.id;
            return (
              <button
                key={theme.id}
                type="button"
                className={`theme-option ${selected ? "active" : ""}`}
                aria-pressed={selected}
                onClick={() =>
                  onChange({
                    theme: theme.id,
                    themeSource: "preset",
                    themeSeedColor: theme.seed
                  })
                }
              >
                <span aria-hidden="true">
                  {theme.swatches.map((swatch) => (
                    <i key={swatch} style={{ background: swatch }} />
                  ))}
                </span>
                {t(theme.id)}
              </button>
            );
          })}
        </div>
      </SettingGroup>

      <SettingGroup label={t("seedColor")}>
        <ColorSetting
          label={t("seedColor")}
          value={preferences.themeSeedColor}
          onChange={(themeSeedColor) => onChange({ themeSource: "seed", themeSeedColor })}
        />
      </SettingGroup>

      <SettingGroup label={t("customColors")}>
        <div
          className={`contrast-preview-card ${customPreview.tokens.isDark ? "is-dark" : "is-light"}`}
          style={{
            background: customPreview.tokens.paperSurface,
            borderColor: customPreview.tokens.hairlineSeparator,
            color: customPreview.tokens.primaryInk
          }}
        >
          <div className="contrast-preview-head">
            <div className="contrast-preview-copy">
              <p className="contrast-preview-body" style={{ color: customPreview.tokens.primaryInk }}>
                {t("contrastPreviewBody")}
              </p>
              <p className="contrast-preview-muted" style={{ color: customPreview.tokens.mutedInk }}>
                {t("contrastPreviewMuted")}
              </p>
            </div>
            <span className={`contrast-preview-badge ${customPreview.passesAA ? "pass" : "warn"}`}>
              {t(customPreview.passesAA ? "contrastStatusPass" : "contrastStatusWarn")}
            </span>
          </div>
          <div className="contrast-preview-actions">
            <span
              className="contrast-preview-cta"
              style={{
                background: customPreview.tokens.accent,
                color: customPreview.tokens.onAccent
              }}
            >
              {t("contrastPreviewButton")}
            </span>
            <button
              type="button"
              className="contrast-preview-reset pressable"
              style={{
                borderColor: customPreview.tokens.hairlineSeparator,
                color: customPreview.tokens.mutedInk,
                background: customPreview.tokens.elevatedOverlay
              }}
              onClick={resetCustomColorsToMode}
            >
              {t("resetCustomToMode")}
            </button>
          </div>
        </div>
        <ColorSetting
          label={t("primaryColor")}
          value={preferences.customColors.primary}
          onChange={(value) => updateCustomColor("primary", value)}
        />
        <ColorSetting
          label={t("secondaryColor")}
          value={preferences.customColors.secondary}
          onChange={(value) => updateCustomColor("secondary", value)}
        />
        <ColorSetting
          label={t("tertiaryColor")}
          value={preferences.customColors.tertiary}
          onChange={(value) => updateCustomColor("tertiary", value)}
        />
        <ColorSetting
          label={t("surfaceColor")}
          value={preferences.customColors.surface}
          onChange={(value) => updateCustomColor("surface", value)}
        />
      </SettingGroup>

      <SettingGroup label={t("language")} headingId="setting-group-language">
        <SegmentedControl
          value={preferences.language}
          ariaLabelledBy="setting-group-language"
          options={[
            ["zh-CN", t("zh")],
            ["ja-JP", t("ja")],
            ["en-US", t("en")]
          ]}
          onChange={(language) => onChange({ language: language as ReaderPreferences["language"] })}
        />
      </SettingGroup>

      <SettingGroup label={t("motion")} headingId="setting-group-motion">
        <SegmentedControl
          value={preferences.motion}
          ariaLabelledBy="setting-group-motion"
          options={[
            ["full", t("fullMotion")],
            ["gentle", t("gentleMotion")],
            ["reduced", t("reducedMotion")]
          ]}
          onChange={(motion) =>
            onChange({
              motion: motion as ReaderPreferences["motion"],
              reduceMotion: motion === "reduced"
            })
          }
        />
      </SettingGroup>

      <SettingSection label="翻页" />

      <SettingGroup label={t("readerMode")} headingId="setting-group-reader-mode">
        <SegmentedControl
          value={preferences.readerMode}
          ariaLabelledBy="setting-group-reader-mode"
          options={[
            ["scroll", t("scroll")],
            ["paged", t("paged")]
          ]}
          onChange={(readerMode) => onChange({ readerMode: readerMode as ReaderPreferences["readerMode"] })}
        />
      </SettingGroup>

      <SettingGroup label="翻页动效" headingId="setting-group-page-turn-style">
        <SegmentedControl
          value={preferences.pageTurnStyle ?? "slide"}
          ariaLabelledBy="setting-group-page-turn-style"
          options={[["slide", "滑动"], ["fade", "淡入"], ["curl", "卷曲"], ["none", "无"]]}
          onChange={(v) => onChange({ pageTurnStyle: v as ReaderPreferences["pageTurnStyle"] })}
        />
      </SettingGroup>

      <SettingGroup label="快捷键">
        <ToggleSetting
          label="启用单键快捷键（空格、I、[、]、,、.、?）"
          checked={preferences.singleKeyShortcuts ?? true}
          onChange={(singleKeyShortcuts) => onChange({ singleKeyShortcuts })}
        />
      </SettingGroup>

      <SettingGroup label="Reading feel">
        <ChoiceList
          ariaLabel="Reading feel"
          value={preferences.pageTurnDistance ?? "normal"}
          options={[
            ["compact", "Compact"],
            ["normal", "Normal"],
            ["full", "Full screen"]
          ]}
          onChange={(pageTurnDistance) =>
            onChange({ pageTurnDistance: pageTurnDistance as ReaderPreferences["pageTurnDistance"] })
          }
        />
        <RangeSetting
          label="Toolbar hide"
          value={preferences.readerChromeDelayMs ?? 2400}
          min={1200}
          max={6000}
          step={200}
          unit=" ms"
          onChange={(readerChromeDelayMs) => onChange({ readerChromeDelayMs })}
        />
      </SettingGroup>

      <TextSetting
        label="在线书源 JSON 端点"
        value=""
        placeholder="https://example.com/search?q={query}"
        onChange={() => undefined}
      />

      <CodeTextSetting
        label="Online source adapter"
        value=""
        placeholder={`https://example.com/search?q={query}\nor paste a JSON adapter config`}
        help={
          `URL mode:\nhttps://example.com/search?q={query}\n\nJSON mode:\n{\n  "adapter": "json",\n  "sourceName": "My Source",\n  "searchUrl": "https://example.com/api/search?keyword={query}",\n  "resultPath": "data.items",\n  "headers": { "Authorization": "Bearer token" },\n  "mappings": {\n    "id": "id",\n    "title": "title",\n    "author": "author.name",\n    "downloadUrl": "links.epub",\n    "format": "format",\n    "coverUrl": "cover"\n  }\n}`
        }
        onChange={() => undefined}
      />

      <SettingSection label="网络" />

      <PresetsRow
        currentSources={preferences.onlineSources}
        onAdd={(source) => {
          onChange({
            onlineSources: [...preferences.onlineSources, source]
          });
        }}
      />

      <OnlineSourceManager
        sources={preferences.onlineSources}
        t={t}
        draftName={draftSourceName}
        draftValue={draftSourceValue}
        draftKind={draftSourceKind}
        onDraftNameChange={setDraftSourceName}
        onDraftValueChange={setDraftSourceValue}
        onDraftKindChange={setDraftSourceKind}
        onSourceChange={updateSource}
        onSourceRemove={removeSource}
        onSourceAdd={addSource}
        sourcePackDraft={sourcePackDraft}
        sourcePackMessage={sourcePackMessage}
        sourcePackIsError={sourcePackIsError}
        onSourcePackDraftChange={(value) => {
          setSourcePackDraft(value);
          setSourcePackMessage("");
          setSourcePackIsError(false);
        }}
        onSourcePackImport={importSourcePack}
        testQuery={sourceTestQuery}
        testReport={sourceTestReport}
        testingSourceId={sourceTestLoadingId}
        onTestQueryChange={setSourceTestQuery}
        onSourceTest={testSource}
      />

      <SettingSection label="排版" />

      <SettingGroup label={t("fontFamily")}>
        <ChoiceList
          ariaLabel={t("fontFamily")}
          value={preferences.fontFamily}
          options={fontFamilyOptions.map((option): [string, string] => [option.id, t(option.label)])}
          onChange={(fontFamily) => onChange({ fontFamily: fontFamily as ReaderFontFamily })}
        />
        <p className="font-preview" style={{ fontFamily: readerFontStack(preferences) }}>
          {t("fontPreview")}
        </p>
      </SettingGroup>

      <TextSetting
        label={t("customFont")}
        value={preferences.customFontStack}
        placeholder="Yu Mincho, MS Mincho, SimSun"
        onChange={(customFontStack) => onChange({ fontFamily: "custom", customFontStack })}
      />

      <RangeSetting
        label={t("fontSize")}
        value={preferences.fontSize}
        min={14}
        max={28}
        unit="px"
        onChange={(fontSize) => onChange({ fontSize })}
      />
      <RangeSetting
        label={t("lineHeight")}
        value={preferences.lineHeight}
        min={1.35}
        max={2.2}
        step={0.05}
        onChange={(lineHeight) => onChange({ lineHeight })}
      />
      <RangeSetting
        label={t("columnWidth")}
        value={preferences.columnWidth}
        min={560}
        max={980}
        step={20}
        unit="px"
        onChange={(columnWidth) => onChange({ columnWidth })}
      />
      <SettingGroup label="页边距" headingId="setting-group-page-margin">
        <SegmentedControl
          value={preferences.pageMargin}
          ariaLabelledBy="setting-group-page-margin"
          options={[
            ["narrow", "紧凑"],
            ["normal", "标准"],
            ["wide", "宽松"]
          ]}
          onChange={(pageMargin) => onChange({ pageMargin: pageMargin as ReaderPreferences["pageMargin"] })}
        />
      </SettingGroup>

      <SettingGroup label="排版">
        <ToggleSetting
          label="两端对齐"
          checked={preferences.justify}
          onChange={(justify) => onChange({ justify })}
        />
        <ToggleSetting
          label="自动断词"
          checked={preferences.hyphenate}
          onChange={(hyphenate) => onChange({ hyphenate })}
        />
        <ToggleSetting
          label="首字下沉"
          checked={preferences.dropCap ?? true}
          onChange={(dropCap) => onChange({ dropCap })}
        />
        <ToggleSetting
          label="阅读焦点"
          checked={preferences.readingFocus ?? false}
          onChange={(readingFocus) => onChange({ readingFocus })}
        />
      </SettingGroup>

      <SettingGroup label="自动滚动">
        <RangeSetting
          label="滚动速度"
          value={preferences.autoScrollSpeed ?? 40}
          min={10}
          max={200}
          step={10}
          unit=" px/s"
          onChange={(autoScrollSpeed) => onChange({ autoScrollSpeed })}
        />
      </SettingGroup>

      <RangeSetting
        label={t("imageScale")}
        value={preferences.imageScale}
        min={50}
        max={140}
        step={2}
        unit="%"
        disabled={preferences.imageMode === "fit-screen"}
        onChange={(imageScale) => onChange({ imageScale })}
      />
      <ToggleSetting
        label={t("fitScreen")}
        checked={preferences.imageMode === "fit-screen"}
        onChange={(checked) => onChange({ imageMode: checked ? "fit-screen" : "manual" })}
      />
      <ToggleSetting
        label={t("autoAlign")}
        checked={preferences.autoAlign}
        onChange={(autoAlign) => onChange({ autoAlign })}
      />

      <SettingGroup label="漫画 / PDF 适配" headingId="setting-group-comic-fit">
        <SegmentedControl
          value={preferences.comicFit}
          ariaLabelledBy="setting-group-comic-fit"
          options={[
            ["width", "宽"],
            ["height", "高"],
            ["page", "页"],
            ["original", "原"],
            ["manual", "手动"]
          ]}
          onChange={(comicFit) => onChange({ comicFit: comicFit as ReaderPreferences["comicFit"] })}
        />
      </SettingGroup>
      <SettingGroup label="漫画布局" headingId="setting-group-comic-layout">
        <SegmentedControl
          value={preferences.comicLayout}
          ariaLabelledBy="setting-group-comic-layout"
          options={[
            ["single", "单页"],
            ["double", "双页"],
            ["webtoon", "条漫"]
          ]}
          onChange={(comicLayout) => onChange({ comicLayout: comicLayout as ReaderPreferences["comicLayout"] })}
        />
        <ToggleSetting
          label="按键翻页后自动对齐到下一页"
          checked={preferences.mangaSnapToPage}
          onChange={(mangaSnapToPage) => onChange({ mangaSnapToPage })}
        />

        <ChoiceList
          ariaLabel="Preload intensity"
          value={preferences.preloadIntensity ?? "balanced"}
          options={[
            ["low", "Low memory"],
            ["balanced", "Balanced"],
            ["high", "Smoother"]
          ]}
          onChange={(preloadIntensity) =>
            onChange({ preloadIntensity: preloadIntensity as ReaderPreferences["preloadIntensity"] })
          }
        />
      </SettingGroup>
      <SettingGroup label="阅读方向" headingId="setting-group-reading-direction">
        <SegmentedControl
          value={preferences.readingDirection}
          ariaLabelledBy="setting-group-reading-direction"
          options={[
            ["ltr", "从左到右"],
            ["rtl", "从右到左（日漫）"]
          ]}
          onChange={(readingDirection) =>
            onChange({ readingDirection: readingDirection as ReaderPreferences["readingDirection"] })
          }
        />
      </SettingGroup>
      <ToggleSetting
        label="首页单独占位（双页对齐封面）"
        checked={preferences.comicCoverSolo}
        onChange={(comicCoverSolo) => onChange({ comicCoverSolo })}
      />
      <SettingGroup label="漫画夜间滤镜" headingId="setting-group-comic-night-filter">
        <SegmentedControl
          value={preferences.comicNightFilter ?? "off"}
          ariaLabelledBy="setting-group-comic-night-filter"
          options={[
            ["off", "关"],
            ["sepia", "暖色"],
            ["dim", "调暗"],
            ["invert", "反色"]
          ]}
          onChange={(comicNightFilter) =>
            onChange({ comicNightFilter: comicNightFilter as ReaderPreferences["comicNightFilter"] })
          }
        />
      </SettingGroup>
      <ToggleSetting
        label="沉浸模式（隐藏所有界面）"
        checked={preferences.immersive}
        onChange={(immersive) => onChange({ immersive })}
      />

      <SettingSection label={t("dailyGoal")} />

      <SettingGroup label={t("dailyGoal")}>
        <div className="setting-row">
          <label htmlFor={dailyGoalId} className="setting-label">{t("dailyGoal")}</label>
          <div className="setting-control">
            <input
              id={dailyGoalId}
              aria-describedby={dailyGoalUnitId}
              type="number"
              className="setting-number-input"
              min={1}
              max={480}
              value={preferences.dailyGoalMinutes ?? 30}
              onChange={(e) => {
                const v = Math.max(1, Math.min(480, parseInt(e.target.value, 10) || 30));
                onChange({ dailyGoalMinutes: v });
              }}
            />
            <span id={dailyGoalUnitId} className="setting-unit">{t("minutesPerDay")}</span>
          </div>
        </div>
      </SettingGroup>

      <SettingSection label="阅读节律" />

      {/* 阅读节律 */}
      <SettingGroup label="阅读节律">
        <ToggleSetting
          label="番茄提醒"
          checked={preferences.wellness?.pomodoroEnabled ?? true}
          onChange={(v) => onChange({ wellness: { ...(preferences.wellness ?? defaultWellness), pomodoroEnabled: v } })}
        />
        {preferences.wellness?.pomodoroEnabled && (
          <label className="setting-row">
            <span>提醒间隔（分钟）</span>
            <input
              type="number"
              min={5}
              max={120}
              value={preferences.wellness?.pomodoroMinutes ?? 25}
              onChange={(e) => onChange({ wellness: { ...(preferences.wellness ?? defaultWellness), pomodoroMinutes: +e.target.value } })}
              className="setting-number-input"
            />
          </label>
        )}
        <ToggleSetting
          label="夜间护眼"
          checked={preferences.wellness?.eveningModeEnabled ?? true}
          onChange={(v) => onChange({ wellness: { ...(preferences.wellness ?? defaultWellness), eveningModeEnabled: v } })}
        />
        <ToggleSetting
          label="每日结算卡"
          checked={preferences.wellness?.showDailySummary ?? true}
          onChange={(v) => onChange({ wellness: { ...(preferences.wellness ?? defaultWellness), showDailySummary: v } })}
        />
      </SettingGroup>

      <SettingSection label={t("dataManagement")} />

      <SettingGroup label={t("dataManagement")}>
        <div className="data-management-row">
          <button
            className="soft-button pressable stretch-button"
            type="button"
            onClick={() => void window.readerApi.exportData()}
          >
            <span>{t("exportData")}</span>
          </button>
          <button
            className="soft-button pressable stretch-button"
            type="button"
            onClick={() => void window.readerApi.importData()}
          >
            <span>{t("importData")}</span>
          </button>
        </div>
        <p className="setting-help-text">导出书签、高亮和阅读记录为 JSON；导入时按文件哈希合并，本地文件路径不受影响。</p>
      </SettingGroup>

      </aside>
    </>
  );
}

function SettingGroup({
  label,
  headingId,
  children
}: {
  label: string;
  headingId?: string;
  children: React.ReactNode;
}) {
  return (
    <section className="setting-group">
      <h3 id={headingId}>{label}</h3>
      {children}
    </section>
  );
}

function SettingSection({ label }: { label: string }) {
  return <p className="settings-section-label">{label}</p>;
}
