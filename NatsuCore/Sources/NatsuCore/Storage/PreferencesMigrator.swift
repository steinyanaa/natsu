import Foundation

/// Upgrades stored preferences through version 6 rules and normalizes online sources,
/// matching `electron/services/store.ts:L128-L285`.
public enum PreferencesMigrator {
    public static let currentVersion = 6

    public static func systemLanguage(localeIdentifier: String = Locale.current.identifier) -> String {
        let lower = localeIdentifier.lowercased()
        if lower.hasPrefix("ja") {
            return "ja-JP"
        }
        if lower.hasPrefix("en") {
            return "en-US"
        }
        return "zh-CN"
    }

    public static func migrate(_ prefs: PartialReaderPreferences) -> PartialReaderPreferences {
        let version = prefs.preferencesVersion ?? 1
        var migrated = prefs

        // v1 -> v2: fill tapToTurn, pageTurnStyle, spread
        if version < 2 {
            if migrated.tapToTurn == nil { migrated.tapToTurn = true }
            if migrated.pageTurnStyle == nil { migrated.pageTurnStyle = "slide" }
            if migrated.spread == nil { migrated.spread = "auto" }
        }

        // v2 -> v3: fill readerColorPreset, brightness, pageMargin, justify, hyphenate
        if version < 3 {
            if migrated.readerColorPreset == nil { migrated.readerColorPreset = "default" }
            if migrated.brightness == nil { migrated.brightness = 1 }
            if migrated.pageMargin == nil { migrated.pageMargin = "normal" }
            if migrated.justify == nil { migrated.justify = false }
            if migrated.hyphenate == nil { migrated.hyphenate = false }
        }

        // v3 -> v6: fill typography, comic, goal, and wellness defaults
        if version < 6 {
            if migrated.dropCap == nil { migrated.dropCap = true }
            if migrated.readingFocus == nil { migrated.readingFocus = false }
            if migrated.comicFit == nil { migrated.comicFit = "width" }
            if migrated.comicLayout == nil { migrated.comicLayout = "single" }
            if migrated.readingDirection == nil { migrated.readingDirection = "ltr" }
            if migrated.comicCoverSolo == nil { migrated.comicCoverSolo = true }
            if migrated.mangaSnapToPage == nil { migrated.mangaSnapToPage = true }
            if migrated.immersive == nil { migrated.immersive = false }
            if migrated.dailyGoalMinutes == nil { migrated.dailyGoalMinutes = 30 }
            if migrated.dictionaryEnabled == nil { migrated.dictionaryEnabled = true }
            if migrated.autoScrollSpeed == nil { migrated.autoScrollSpeed = 40 }
            if migrated.coverTheme == nil { migrated.coverTheme = true }
            migrated.wellness = PartialWellnessPreferences(
                pomodoroEnabled: migrated.wellness?.pomodoroEnabled ?? true,
                pomodoroMinutes: migrated.wellness?.pomodoroMinutes ?? 25,
                eveningModeEnabled: migrated.wellness?.eveningModeEnabled ?? true,
                eveningModeStart: migrated.wellness?.eveningModeStart ?? "20:00",
                eveningModeEnd: migrated.wellness?.eveningModeEnd ?? "06:00",
                showDailySummary: migrated.wellness?.showDailySummary ?? true
            )
        }

        migrated.preferencesVersion = currentVersion
        return migrated
    }

    public static func normalizeOnlineSources(
        _ input: [OnlineSource]?,
        legacyOnlineSourceUrl: String? = nil
    ) -> [OnlineSource] {
        var sources: [OnlineSource] = []

        if let input {
            for item in input {
                let kind = item.kind
                let trimmedId = item.id.trimmingCharacters(in: .whitespacesAndNewlines)
                let id = trimmedId.isEmpty ? "source-\(sources.count + 1)" : trimmedId

                let trimmedName = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let name: String
                if !trimmedName.isEmpty {
                    name = trimmedName
                } else if kind == .gutenberg {
                    name = "Project Gutenberg"
                } else {
                    name = "Custom Source \(sources.count + 1)"
                }

                let rawValue = item.value
                if kind != .gutenberg && rawValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    continue
                }

                let migratedValue = migrateStaleZLibraryConfigIfNeeded(
                    kind: kind,
                    rawValue: rawValue,
                    sourceName: name
                )

                sources.append(OnlineSource(
                    id: id,
                    name: name,
                    enabled: item.enabled,
                    kind: kind,
                    value: kind == .gutenberg ? "" : migratedValue,
                    unknownFields: item.unknownFields
                ))
            }
        }

        if !sources.contains(where: { $0.kind == .gutenberg }) {
            sources.insert(.defaultGutenberg(), at: 0)
        }

        if !sources.contains(where: { $0.kind != .gutenberg }),
           let legacy = legacyOnlineSourceUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
           !legacy.isEmpty {
            sources.append(OnlineSource(
                id: "legacy-custom",
                name: "Custom Source",
                enabled: true,
                kind: legacy.hasPrefix("{") ? .json : .url,
                value: legacy
            ))
        }

        return sources
    }

    public static func normalize(
        _ partial: PartialReaderPreferences?,
        defaultLanguage: String = PreferencesMigrator.systemLanguage()
    ) -> ReaderPreferences {
        let defaults = ReaderPreferences.default(language: defaultLanguage)
        guard let p = partial else {
            return defaults
        }

        let customColors = ThemeCustomColors(
            primary: p.customColors?.primary ?? defaults.customColors.primary,
            secondary: p.customColors?.secondary ?? defaults.customColors.secondary,
            tertiary: p.customColors?.tertiary ?? defaults.customColors.tertiary,
            surface: p.customColors?.surface ?? defaults.customColors.surface
        )

        let wellness = WellnessPreferences(
            pomodoroEnabled: p.wellness?.pomodoroEnabled ?? defaults.wellness.pomodoroEnabled,
            pomodoroMinutes: p.wellness?.pomodoroMinutes ?? defaults.wellness.pomodoroMinutes,
            eveningModeEnabled: p.wellness?.eveningModeEnabled ?? defaults.wellness.eveningModeEnabled,
            eveningModeStart: p.wellness?.eveningModeStart ?? defaults.wellness.eveningModeStart,
            eveningModeEnd: p.wellness?.eveningModeEnd ?? defaults.wellness.eveningModeEnd,
            showDailySummary: p.wellness?.showDailySummary ?? defaults.wellness.showDailySummary
        )

        return ReaderPreferences(
            theme: p.theme ?? defaults.theme,
            themeMode: p.themeMode ?? defaults.themeMode,
            themeSource: p.themeSource ?? defaults.themeSource,
            themeSeedColor: p.themeSeedColor ?? defaults.themeSeedColor,
            customColors: customColors,
            language: p.language ?? defaults.language,
            motion: p.motion ?? defaults.motion,
            readerMode: p.readerMode ?? defaults.readerMode,
            fontSize: p.fontSize ?? defaults.fontSize,
            lineHeight: p.lineHeight ?? defaults.lineHeight,
            columnWidth: p.columnWidth ?? defaults.columnWidth,
            fontFamily: p.fontFamily ?? defaults.fontFamily,
            customFontStack: p.customFontStack ?? defaults.customFontStack,
            imageScale: p.imageScale ?? defaults.imageScale,
            imageMode: p.imageMode ?? defaults.imageMode,
            autoAlign: p.autoAlign ?? defaults.autoAlign,
            reduceMotion: p.reduceMotion ?? defaults.reduceMotion,
            onlineSources: normalizeOnlineSources(p.onlineSources, legacyOnlineSourceUrl: p.onlineSourceUrl),
            pageTurnStyle: p.pageTurnStyle ?? defaults.pageTurnStyle,
            spread: p.spread ?? defaults.spread,
            tapToTurn: p.tapToTurn ?? defaults.tapToTurn,
            readerColorPreset: p.readerColorPreset ?? defaults.readerColorPreset,
            brightness: p.brightness ?? defaults.brightness,
            pageMargin: p.pageMargin ?? defaults.pageMargin,
            justify: p.justify ?? defaults.justify,
            hyphenate: p.hyphenate ?? defaults.hyphenate,
            dropCap: p.dropCap ?? defaults.dropCap,
            readingFocus: p.readingFocus ?? defaults.readingFocus,
            comicFit: p.comicFit ?? defaults.comicFit,
            comicLayout: p.comicLayout ?? defaults.comicLayout,
            readingDirection: p.readingDirection ?? defaults.readingDirection,
            comicCoverSolo: p.comicCoverSolo ?? defaults.comicCoverSolo,
            mangaSnapToPage: p.mangaSnapToPage ?? defaults.mangaSnapToPage,
            preloadIntensity: p.preloadIntensity ?? defaults.preloadIntensity,
            pageTurnDistance: p.pageTurnDistance ?? defaults.pageTurnDistance,
            readerChromeDelayMs: p.readerChromeDelayMs ?? defaults.readerChromeDelayMs,
            comicNightFilter: p.comicNightFilter ?? defaults.comicNightFilter,
            immersive: p.immersive ?? defaults.immersive,
            preferencesVersion: p.preferencesVersion ?? currentVersion,
            dailyGoalMinutes: p.dailyGoalMinutes ?? defaults.dailyGoalMinutes,
            dictionaryEnabled: p.dictionaryEnabled ?? defaults.dictionaryEnabled,
            autoScrollSpeed: p.autoScrollSpeed ?? defaults.autoScrollSpeed,
            coverTheme: p.coverTheme ?? defaults.coverTheme,
            wellness: wellness,
            unknownFields: p.unknownFields
        )
    }

    public static func overlay(
        base: ReaderPreferences,
        incoming: PartialReaderPreferences
    ) -> PartialReaderPreferences {
        var merged = base.toPartial()
        if let v = incoming.theme { merged.theme = v }
        if let v = incoming.themeMode { merged.themeMode = v }
        if let v = incoming.themeSource { merged.themeSource = v }
        if let v = incoming.themeSeedColor { merged.themeSeedColor = v }
        if let c = incoming.customColors {
            merged.customColors = PartialThemeCustomColors(
                primary: c.primary ?? merged.customColors?.primary,
                secondary: c.secondary ?? merged.customColors?.secondary,
                tertiary: c.tertiary ?? merged.customColors?.tertiary,
                surface: c.surface ?? merged.customColors?.surface
            )
        }
        if let v = incoming.language { merged.language = v }
        if let v = incoming.motion { merged.motion = v }
        if let v = incoming.readerMode { merged.readerMode = v }
        if let v = incoming.fontSize { merged.fontSize = v }
        if let v = incoming.lineHeight { merged.lineHeight = v }
        if let v = incoming.columnWidth { merged.columnWidth = v }
        if let v = incoming.fontFamily { merged.fontFamily = v }
        if let v = incoming.customFontStack { merged.customFontStack = v }
        if let v = incoming.imageScale { merged.imageScale = v }
        if let v = incoming.imageMode { merged.imageMode = v }
        if let v = incoming.autoAlign { merged.autoAlign = v }
        if let v = incoming.reduceMotion { merged.reduceMotion = v }
        if let v = incoming.onlineSources { merged.onlineSources = v }
        if let v = incoming.onlineSourceUrl { merged.onlineSourceUrl = v }
        if let v = incoming.pageTurnStyle { merged.pageTurnStyle = v }
        if let v = incoming.spread { merged.spread = v }
        if let v = incoming.tapToTurn { merged.tapToTurn = v }
        if let v = incoming.readerColorPreset { merged.readerColorPreset = v }
        if let v = incoming.brightness { merged.brightness = v }
        if let v = incoming.pageMargin { merged.pageMargin = v }
        if let v = incoming.justify { merged.justify = v }
        if let v = incoming.hyphenate { merged.hyphenate = v }
        if let v = incoming.dropCap { merged.dropCap = v }
        if let v = incoming.readingFocus { merged.readingFocus = v }
        if let v = incoming.comicFit { merged.comicFit = v }
        if let v = incoming.comicLayout { merged.comicLayout = v }
        if let v = incoming.readingDirection { merged.readingDirection = v }
        if let v = incoming.comicCoverSolo { merged.comicCoverSolo = v }
        if let v = incoming.mangaSnapToPage { merged.mangaSnapToPage = v }
        if let v = incoming.preloadIntensity { merged.preloadIntensity = v }
        if let v = incoming.pageTurnDistance { merged.pageTurnDistance = v }
        if let v = incoming.readerChromeDelayMs { merged.readerChromeDelayMs = v }
        if let v = incoming.comicNightFilter { merged.comicNightFilter = v }
        if let v = incoming.immersive { merged.immersive = v }
        if let v = incoming.preferencesVersion { merged.preferencesVersion = v }
        if let v = incoming.dailyGoalMinutes { merged.dailyGoalMinutes = v }
        if let v = incoming.dictionaryEnabled { merged.dictionaryEnabled = v }
        if let v = incoming.autoScrollSpeed { merged.autoScrollSpeed = v }
        if let v = incoming.coverTheme { merged.coverTheme = v }
        if let w = incoming.wellness {
            merged.wellness = PartialWellnessPreferences(
                pomodoroEnabled: w.pomodoroEnabled ?? merged.wellness?.pomodoroEnabled,
                pomodoroMinutes: w.pomodoroMinutes ?? merged.wellness?.pomodoroMinutes,
                eveningModeEnabled: w.eveningModeEnabled ?? merged.wellness?.eveningModeEnabled,
                eveningModeStart: w.eveningModeStart ?? merged.wellness?.eveningModeStart,
                eveningModeEnd: w.eveningModeEnd ?? merged.wellness?.eveningModeEnd,
                showDailySummary: w.showDailySummary ?? merged.wellness?.showDailySummary
            )
        }
        for (key, value) in incoming.unknownFields {
            merged.unknownFields[key] = value
        }
        return merged
    }

    private static func migrateStaleZLibraryConfigIfNeeded(
        kind: OnlineSourceKind,
        rawValue: String,
        sourceName: String
    ) -> String {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard kind == .html, trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8) else {
            return rawValue
        }
        guard let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return rawValue
        }
        let searchUrl = (parsed["searchUrl"] as? String) ?? ""
        let titleSelector = parsed["titleSelector"] as? String
        guard (searchUrl.contains("z-library") || searchUrl.contains("zlibrary")),
              titleSelector != "[slot=\"title\"]" else {
            return rawValue
        }

        let baseUrl: String
        if let explicitBase = parsed["baseUrl"] as? String {
            baseUrl = explicitBase
        } else {
            baseUrl = searchUrl.replacingOccurrences(
                of: "/s/\\{query\\}.*",
                with: "",
                options: .regularExpression
            ).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let updated: [String: Any] = [
            "adapter": "html",
            "searchUrl": "\(baseUrl)/s/{query}",
            "baseUrl": baseUrl,
            "renderJs": true,
            "waitForSelector": "z-bookcard",
            "timeout": 20000,
            "delay": 500,
            "itemSelector": "z-bookcard",
            "titleSelector": "[slot=\"title\"]",
            "authorSelector": "[slot=\"author\"]",
            "downloadSelector": "z-bookcard",
            "downloadAttr": "download",
            "formatAttr": "extension",
            "coverSelector": "img",
            "coverAttr": "data-src,src",
            "sourceName": sourceName,
            "headers": [
                "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
            ]
        ]

        guard let encoded = try? JSONSerialization.data(withJSONObject: updated, options: [.sortedKeys]),
              let string = String(data: encoded, encoding: .utf8) else {
            return rawValue
        }
        return string
    }
}
