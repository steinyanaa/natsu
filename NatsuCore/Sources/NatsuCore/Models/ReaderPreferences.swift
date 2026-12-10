import Foundation

public struct ThemeCustomColors: Codable, Equatable, Hashable, Sendable {
    public var primary: String
    public var secondary: String
    public var tertiary: String
    public var surface: String

    public init(
        primary: String = "#35a7d8",
        secondary: String = "#ffc4d6",
        tertiary: String = "#ffe27a",
        surface: String = "#f7fcff"
    ) {
        self.primary = primary
        self.secondary = secondary
        self.tertiary = tertiary
        self.surface = surface
    }

    public static let `default` = ThemeCustomColors()

    private enum CodingKeys: String, CodingKey {
        case primary, secondary, tertiary, surface
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = ThemeCustomColors.default
        self.primary = (try? container.decodeIfPresent(String.self, forKey: .primary)) ?? defaults.primary
        self.secondary = (try? container.decodeIfPresent(String.self, forKey: .secondary)) ?? defaults.secondary
        self.tertiary = (try? container.decodeIfPresent(String.self, forKey: .tertiary)) ?? defaults.tertiary
        self.surface = (try? container.decodeIfPresent(String.self, forKey: .surface)) ?? defaults.surface
    }
}

public struct PartialThemeCustomColors: Codable, Equatable, Hashable, Sendable {
    public var primary: String?
    public var secondary: String?
    public var tertiary: String?
    public var surface: String?

    public init(primary: String? = nil, secondary: String? = nil, tertiary: String? = nil, surface: String? = nil) {
        self.primary = primary
        self.secondary = secondary
        self.tertiary = tertiary
        self.surface = surface
    }
}

public struct WellnessPreferences: Codable, Equatable, Hashable, Sendable {
    public var pomodoroEnabled: Bool
    public var pomodoroMinutes: Int
    public var eveningModeEnabled: Bool
    public var eveningModeStart: String
    public var eveningModeEnd: String
    public var showDailySummary: Bool

    public init(
        pomodoroEnabled: Bool = true,
        pomodoroMinutes: Int = 25,
        eveningModeEnabled: Bool = true,
        eveningModeStart: String = "20:00",
        eveningModeEnd: String = "06:00",
        showDailySummary: Bool = true
    ) {
        self.pomodoroEnabled = pomodoroEnabled
        self.pomodoroMinutes = pomodoroMinutes
        self.eveningModeEnabled = eveningModeEnabled
        self.eveningModeStart = eveningModeStart
        self.eveningModeEnd = eveningModeEnd
        self.showDailySummary = showDailySummary
    }

    public static let `default` = WellnessPreferences()

    private enum CodingKeys: String, CodingKey {
        case pomodoroEnabled
        case pomodoroMinutes
        case eveningModeEnabled
        case eveningModeStart
        case eveningModeEnd
        case showDailySummary
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = WellnessPreferences.default
        self.pomodoroEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .pomodoroEnabled)) ?? defaults.pomodoroEnabled
        self.pomodoroMinutes = (try? container.decodeIfPresent(Int.self, forKey: .pomodoroMinutes)) ?? defaults.pomodoroMinutes
        self.eveningModeEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .eveningModeEnabled)) ?? defaults.eveningModeEnabled
        self.eveningModeStart = (try? container.decodeIfPresent(String.self, forKey: .eveningModeStart)) ?? defaults.eveningModeStart
        self.eveningModeEnd = (try? container.decodeIfPresent(String.self, forKey: .eveningModeEnd)) ?? defaults.eveningModeEnd
        self.showDailySummary = (try? container.decodeIfPresent(Bool.self, forKey: .showDailySummary)) ?? defaults.showDailySummary
    }
}

public struct PartialWellnessPreferences: Codable, Equatable, Hashable, Sendable {
    public var pomodoroEnabled: Bool?
    public var pomodoroMinutes: Int?
    public var eveningModeEnabled: Bool?
    public var eveningModeStart: String?
    public var eveningModeEnd: String?
    public var showDailySummary: Bool?

    public init(
        pomodoroEnabled: Bool? = nil,
        pomodoroMinutes: Int? = nil,
        eveningModeEnabled: Bool? = nil,
        eveningModeStart: String? = nil,
        eveningModeEnd: String? = nil,
        showDailySummary: Bool? = nil
    ) {
        self.pomodoroEnabled = pomodoroEnabled
        self.pomodoroMinutes = pomodoroMinutes
        self.eveningModeEnabled = eveningModeEnabled
        self.eveningModeStart = eveningModeStart
        self.eveningModeEnd = eveningModeEnd
        self.showDailySummary = showDailySummary
    }
}

/// Partial representation of `ReaderPreferences` used for tolerant decoding,
/// per-book preference overrides, preference migration, and backup merging.
public struct PartialReaderPreferences: Codable, Equatable, Hashable, Sendable {
    public var theme: String?
    public var themeMode: String?
    public var themeSource: String?
    public var themeSeedColor: String?
    public var customColors: PartialThemeCustomColors?
    public var language: String?
    public var motion: String?
    public var readerMode: String?
    public var fontSize: Double?
    public var lineHeight: Double?
    public var columnWidth: Double?
    public var fontFamily: String?
    public var customFontStack: String?
    public var imageScale: Double?
    public var imageMode: String?
    public var autoAlign: Bool?
    public var reduceMotion: Bool?
    public var onlineSources: [OnlineSource]?
    public var onlineSourceUrl: String?
    public var pageTurnStyle: String?
    public var spread: String?
    public var tapToTurn: Bool?
    public var readerColorPreset: String?
    public var brightness: Double?
    public var pageMargin: String?
    public var justify: Bool?
    public var hyphenate: Bool?
    public var dropCap: Bool?
    public var readingFocus: Bool?
    public var comicFit: String?
    public var comicLayout: String?
    public var readingDirection: String?
    public var comicCoverSolo: Bool?
    public var mangaSnapToPage: Bool?
    public var preloadIntensity: String?
    public var pageTurnDistance: String?
    public var readerChromeDelayMs: Int?
    public var comicNightFilter: String?
    public var immersive: Bool?
    public var preferencesVersion: Int?
    public var dailyGoalMinutes: Int?
    public var dictionaryEnabled: Bool?
    public var autoScrollSpeed: Double?
    public var coverTheme: Bool?
    public var wellness: PartialWellnessPreferences?
    public var unknownFields: [String: JSONValue]

    public init(
        theme: String? = nil,
        themeMode: String? = nil,
        themeSource: String? = nil,
        themeSeedColor: String? = nil,
        customColors: PartialThemeCustomColors? = nil,
        language: String? = nil,
        motion: String? = nil,
        readerMode: String? = nil,
        fontSize: Double? = nil,
        lineHeight: Double? = nil,
        columnWidth: Double? = nil,
        fontFamily: String? = nil,
        customFontStack: String? = nil,
        imageScale: Double? = nil,
        imageMode: String? = nil,
        autoAlign: Bool? = nil,
        reduceMotion: Bool? = nil,
        onlineSources: [OnlineSource]? = nil,
        onlineSourceUrl: String? = nil,
        pageTurnStyle: String? = nil,
        spread: String? = nil,
        tapToTurn: Bool? = nil,
        readerColorPreset: String? = nil,
        brightness: Double? = nil,
        pageMargin: String? = nil,
        justify: Bool? = nil,
        hyphenate: Bool? = nil,
        dropCap: Bool? = nil,
        readingFocus: Bool? = nil,
        comicFit: String? = nil,
        comicLayout: String? = nil,
        readingDirection: String? = nil,
        comicCoverSolo: Bool? = nil,
        mangaSnapToPage: Bool? = nil,
        preloadIntensity: String? = nil,
        pageTurnDistance: String? = nil,
        readerChromeDelayMs: Int? = nil,
        comicNightFilter: String? = nil,
        immersive: Bool? = nil,
        preferencesVersion: Int? = nil,
        dailyGoalMinutes: Int? = nil,
        dictionaryEnabled: Bool? = nil,
        autoScrollSpeed: Double? = nil,
        coverTheme: Bool? = nil,
        wellness: PartialWellnessPreferences? = nil,
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.theme = theme
        self.themeMode = themeMode
        self.themeSource = themeSource
        self.themeSeedColor = themeSeedColor
        self.customColors = customColors
        self.language = language
        self.motion = motion
        self.readerMode = readerMode
        self.fontSize = fontSize
        self.lineHeight = lineHeight
        self.columnWidth = columnWidth
        self.fontFamily = fontFamily
        self.customFontStack = customFontStack
        self.imageScale = imageScale
        self.imageMode = imageMode
        self.autoAlign = autoAlign
        self.reduceMotion = reduceMotion
        self.onlineSources = onlineSources
        self.onlineSourceUrl = onlineSourceUrl
        self.pageTurnStyle = pageTurnStyle
        self.spread = spread
        self.tapToTurn = tapToTurn
        self.readerColorPreset = readerColorPreset
        self.brightness = brightness
        self.pageMargin = pageMargin
        self.justify = justify
        self.hyphenate = hyphenate
        self.dropCap = dropCap
        self.readingFocus = readingFocus
        self.comicFit = comicFit
        self.comicLayout = comicLayout
        self.readingDirection = readingDirection
        self.comicCoverSolo = comicCoverSolo
        self.mangaSnapToPage = mangaSnapToPage
        self.preloadIntensity = preloadIntensity
        self.pageTurnDistance = pageTurnDistance
        self.readerChromeDelayMs = readerChromeDelayMs
        self.comicNightFilter = comicNightFilter
        self.immersive = immersive
        self.preferencesVersion = preferencesVersion
        self.dailyGoalMinutes = dailyGoalMinutes
        self.dictionaryEnabled = dictionaryEnabled
        self.autoScrollSpeed = autoScrollSpeed
        self.coverTheme = coverTheme
        self.wellness = wellness
        self.unknownFields = unknownFields
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case theme, themeMode, themeSource, themeSeedColor, customColors
        case language, motion, readerMode, fontSize, lineHeight, columnWidth
        case fontFamily, customFontStack, imageScale, imageMode, autoAlign, reduceMotion
        case onlineSources, onlineSourceUrl, pageTurnStyle, spread, tapToTurn
        case readerColorPreset, brightness, pageMargin, justify, hyphenate
        case dropCap, readingFocus, comicFit, comicLayout, readingDirection
        case comicCoverSolo, mangaSnapToPage, preloadIntensity, pageTurnDistance
        case readerChromeDelayMs, comicNightFilter, immersive, preferencesVersion
        case dailyGoalMinutes, dictionaryEnabled, autoScrollSpeed, coverTheme, wellness
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.theme = try? c.decodeIfPresent(String.self, forKey: .theme)
        self.themeMode = try? c.decodeIfPresent(String.self, forKey: .themeMode)
        self.themeSource = try? c.decodeIfPresent(String.self, forKey: .themeSource)
        self.themeSeedColor = try? c.decodeIfPresent(String.self, forKey: .themeSeedColor)
        self.customColors = try? c.decodeIfPresent(PartialThemeCustomColors.self, forKey: .customColors)
        self.language = try? c.decodeIfPresent(String.self, forKey: .language)
        self.motion = try? c.decodeIfPresent(String.self, forKey: .motion)
        self.readerMode = try? c.decodeIfPresent(String.self, forKey: .readerMode)
        self.fontSize = try? c.decodeIfPresent(Double.self, forKey: .fontSize)
        self.lineHeight = try? c.decodeIfPresent(Double.self, forKey: .lineHeight)
        self.columnWidth = try? c.decodeIfPresent(Double.self, forKey: .columnWidth)
        self.fontFamily = try? c.decodeIfPresent(String.self, forKey: .fontFamily)
        self.customFontStack = try? c.decodeIfPresent(String.self, forKey: .customFontStack)
        self.imageScale = try? c.decodeIfPresent(Double.self, forKey: .imageScale)
        self.imageMode = try? c.decodeIfPresent(String.self, forKey: .imageMode)
        self.autoAlign = try? c.decodeIfPresent(Bool.self, forKey: .autoAlign)
        self.reduceMotion = try? c.decodeIfPresent(Bool.self, forKey: .reduceMotion)
        self.onlineSources = try? c.decodeIfPresent([OnlineSource].self, forKey: .onlineSources)
        self.onlineSourceUrl = try? c.decodeIfPresent(String.self, forKey: .onlineSourceUrl)
        self.pageTurnStyle = try? c.decodeIfPresent(String.self, forKey: .pageTurnStyle)
        self.spread = try? c.decodeIfPresent(String.self, forKey: .spread)
        self.tapToTurn = try? c.decodeIfPresent(Bool.self, forKey: .tapToTurn)
        self.readerColorPreset = try? c.decodeIfPresent(String.self, forKey: .readerColorPreset)
        self.brightness = try? c.decodeIfPresent(Double.self, forKey: .brightness)
        self.pageMargin = try? c.decodeIfPresent(String.self, forKey: .pageMargin)
        self.justify = try? c.decodeIfPresent(Bool.self, forKey: .justify)
        self.hyphenate = try? c.decodeIfPresent(Bool.self, forKey: .hyphenate)
        self.dropCap = try? c.decodeIfPresent(Bool.self, forKey: .dropCap)
        self.readingFocus = try? c.decodeIfPresent(Bool.self, forKey: .readingFocus)
        self.comicFit = try? c.decodeIfPresent(String.self, forKey: .comicFit)
        self.comicLayout = try? c.decodeIfPresent(String.self, forKey: .comicLayout)
        self.readingDirection = try? c.decodeIfPresent(String.self, forKey: .readingDirection)
        self.comicCoverSolo = try? c.decodeIfPresent(Bool.self, forKey: .comicCoverSolo)
        self.mangaSnapToPage = try? c.decodeIfPresent(Bool.self, forKey: .mangaSnapToPage)
        self.preloadIntensity = try? c.decodeIfPresent(String.self, forKey: .preloadIntensity)
        self.pageTurnDistance = try? c.decodeIfPresent(String.self, forKey: .pageTurnDistance)
        self.readerChromeDelayMs = try? c.decodeIfPresent(Int.self, forKey: .readerChromeDelayMs)
        self.comicNightFilter = try? c.decodeIfPresent(String.self, forKey: .comicNightFilter)
        self.immersive = try? c.decodeIfPresent(Bool.self, forKey: .immersive)
        self.preferencesVersion = try? c.decodeIfPresent(Int.self, forKey: .preferencesVersion)
        self.dailyGoalMinutes = try? c.decodeIfPresent(Int.self, forKey: .dailyGoalMinutes)
        self.dictionaryEnabled = try? c.decodeIfPresent(Bool.self, forKey: .dictionaryEnabled)
        self.autoScrollSpeed = try? c.decodeIfPresent(Double.self, forKey: .autoScrollSpeed)
        self.coverTheme = try? c.decodeIfPresent(Bool.self, forKey: .coverTheme)
        self.wellness = try? c.decodeIfPresent(PartialWellnessPreferences.self, forKey: .wellness)
        self.unknownFields = decodeUnknownFields(
            from: decoder,
            knownKeys: Set(CodingKeys.allCases.map(\.rawValue))
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(theme, forKey: .theme)
        try c.encodeIfPresent(themeMode, forKey: .themeMode)
        try c.encodeIfPresent(themeSource, forKey: .themeSource)
        try c.encodeIfPresent(themeSeedColor, forKey: .themeSeedColor)
        try c.encodeIfPresent(customColors, forKey: .customColors)
        try c.encodeIfPresent(language, forKey: .language)
        try c.encodeIfPresent(motion, forKey: .motion)
        try c.encodeIfPresent(readerMode, forKey: .readerMode)
        try c.encodeIfPresent(fontSize, forKey: .fontSize)
        try c.encodeIfPresent(lineHeight, forKey: .lineHeight)
        try c.encodeIfPresent(columnWidth, forKey: .columnWidth)
        try c.encodeIfPresent(fontFamily, forKey: .fontFamily)
        try c.encodeIfPresent(customFontStack, forKey: .customFontStack)
        try c.encodeIfPresent(imageScale, forKey: .imageScale)
        try c.encodeIfPresent(imageMode, forKey: .imageMode)
        try c.encodeIfPresent(autoAlign, forKey: .autoAlign)
        try c.encodeIfPresent(reduceMotion, forKey: .reduceMotion)
        try c.encodeIfPresent(onlineSources, forKey: .onlineSources)
        try c.encodeIfPresent(onlineSourceUrl, forKey: .onlineSourceUrl)
        try c.encodeIfPresent(pageTurnStyle, forKey: .pageTurnStyle)
        try c.encodeIfPresent(spread, forKey: .spread)
        try c.encodeIfPresent(tapToTurn, forKey: .tapToTurn)
        try c.encodeIfPresent(readerColorPreset, forKey: .readerColorPreset)
        try c.encodeIfPresent(brightness, forKey: .brightness)
        try c.encodeIfPresent(pageMargin, forKey: .pageMargin)
        try c.encodeIfPresent(justify, forKey: .justify)
        try c.encodeIfPresent(hyphenate, forKey: .hyphenate)
        try c.encodeIfPresent(dropCap, forKey: .dropCap)
        try c.encodeIfPresent(readingFocus, forKey: .readingFocus)
        try c.encodeIfPresent(comicFit, forKey: .comicFit)
        try c.encodeIfPresent(comicLayout, forKey: .comicLayout)
        try c.encodeIfPresent(readingDirection, forKey: .readingDirection)
        try c.encodeIfPresent(comicCoverSolo, forKey: .comicCoverSolo)
        try c.encodeIfPresent(mangaSnapToPage, forKey: .mangaSnapToPage)
        try c.encodeIfPresent(preloadIntensity, forKey: .preloadIntensity)
        try c.encodeIfPresent(pageTurnDistance, forKey: .pageTurnDistance)
        try c.encodeIfPresent(readerChromeDelayMs, forKey: .readerChromeDelayMs)
        try c.encodeIfPresent(comicNightFilter, forKey: .comicNightFilter)
        try c.encodeIfPresent(immersive, forKey: .immersive)
        try c.encodeIfPresent(preferencesVersion, forKey: .preferencesVersion)
        try c.encodeIfPresent(dailyGoalMinutes, forKey: .dailyGoalMinutes)
        try c.encodeIfPresent(dictionaryEnabled, forKey: .dictionaryEnabled)
        try c.encodeIfPresent(autoScrollSpeed, forKey: .autoScrollSpeed)
        try c.encodeIfPresent(coverTheme, forKey: .coverTheme)
        try c.encodeIfPresent(wellness, forKey: .wellness)
        try encodeUnknownFields(unknownFields, to: encoder)
    }
}

public struct ReaderPreferences: Codable, Equatable, Hashable, Sendable {
    public var theme: String
    public var themeMode: String
    public var themeSource: String
    public var themeSeedColor: String
    public var customColors: ThemeCustomColors
    public var language: String
    public var motion: String
    public var readerMode: String
    public var fontSize: Double
    public var lineHeight: Double
    public var columnWidth: Double
    public var fontFamily: String
    public var customFontStack: String
    public var imageScale: Double
    public var imageMode: String
    public var autoAlign: Bool
    public var reduceMotion: Bool
    public var onlineSources: [OnlineSource]
    public var pageTurnStyle: String
    public var spread: String
    public var tapToTurn: Bool
    public var readerColorPreset: String
    public var brightness: Double
    public var pageMargin: String
    public var justify: Bool
    public var hyphenate: Bool
    public var dropCap: Bool
    public var readingFocus: Bool
    public var comicFit: String
    public var comicLayout: String
    public var readingDirection: String
    public var comicCoverSolo: Bool
    public var mangaSnapToPage: Bool
    public var preloadIntensity: String?
    public var pageTurnDistance: String?
    public var readerChromeDelayMs: Int?
    public var comicNightFilter: String?
    public var immersive: Bool
    public var preferencesVersion: Int
    public var dailyGoalMinutes: Int
    public var dictionaryEnabled: Bool
    public var autoScrollSpeed: Double
    public var coverTheme: Bool
    public var wellness: WellnessPreferences
    public var unknownFields: [String: JSONValue]

    public init(
        theme: String = "ramune",
        themeMode: String = "system",
        themeSource: String = "preset",
        themeSeedColor: String = "#35a7d8",
        customColors: ThemeCustomColors = .default,
        language: String = PreferencesMigrator.systemLanguage(),
        motion: String = "full",
        readerMode: String = "scroll",
        fontSize: Double = 18,
        lineHeight: Double = 1.82,
        columnWidth: Double = 760,
        fontFamily: String = "serif-cn",
        customFontStack: String = "",
        imageScale: Double = 82,
        imageMode: String = "manual",
        autoAlign: Bool = true,
        reduceMotion: Bool = false,
        onlineSources: [OnlineSource] = [.defaultGutenberg()],
        pageTurnStyle: String = "slide",
        spread: String = "auto",
        tapToTurn: Bool = true,
        readerColorPreset: String = "default",
        brightness: Double = 1,
        pageMargin: String = "normal",
        justify: Bool = false,
        hyphenate: Bool = false,
        dropCap: Bool = true,
        readingFocus: Bool = false,
        comicFit: String = "width",
        comicLayout: String = "single",
        readingDirection: String = "ltr",
        comicCoverSolo: Bool = true,
        mangaSnapToPage: Bool = true,
        preloadIntensity: String? = nil,
        pageTurnDistance: String? = nil,
        readerChromeDelayMs: Int? = nil,
        comicNightFilter: String? = nil,
        immersive: Bool = false,
        preferencesVersion: Int = 6,
        dailyGoalMinutes: Int = 30,
        dictionaryEnabled: Bool = true,
        autoScrollSpeed: Double = 40,
        coverTheme: Bool = true,
        wellness: WellnessPreferences = .default,
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.theme = theme
        self.themeMode = themeMode
        self.themeSource = themeSource
        self.themeSeedColor = themeSeedColor
        self.customColors = customColors
        self.language = language
        self.motion = motion
        self.readerMode = readerMode
        self.fontSize = fontSize
        self.lineHeight = lineHeight
        self.columnWidth = columnWidth
        self.fontFamily = fontFamily
        self.customFontStack = customFontStack
        self.imageScale = imageScale
        self.imageMode = imageMode
        self.autoAlign = autoAlign
        self.reduceMotion = reduceMotion
        self.onlineSources = onlineSources
        self.pageTurnStyle = pageTurnStyle
        self.spread = spread
        self.tapToTurn = tapToTurn
        self.readerColorPreset = readerColorPreset
        self.brightness = brightness
        self.pageMargin = pageMargin
        self.justify = justify
        self.hyphenate = hyphenate
        self.dropCap = dropCap
        self.readingFocus = readingFocus
        self.comicFit = comicFit
        self.comicLayout = comicLayout
        self.readingDirection = readingDirection
        self.comicCoverSolo = comicCoverSolo
        self.mangaSnapToPage = mangaSnapToPage
        self.preloadIntensity = preloadIntensity
        self.pageTurnDistance = pageTurnDistance
        self.readerChromeDelayMs = readerChromeDelayMs
        self.comicNightFilter = comicNightFilter
        self.immersive = immersive
        self.preferencesVersion = preferencesVersion
        self.dailyGoalMinutes = dailyGoalMinutes
        self.dictionaryEnabled = dictionaryEnabled
        self.autoScrollSpeed = autoScrollSpeed
        self.coverTheme = coverTheme
        self.wellness = wellness
        self.unknownFields = unknownFields
    }

    public static func `default`(language: String = PreferencesMigrator.systemLanguage()) -> ReaderPreferences {
        ReaderPreferences(language: language)
    }

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case theme, themeMode, themeSource, themeSeedColor, customColors
        case language, motion, readerMode, fontSize, lineHeight, columnWidth
        case fontFamily, customFontStack, imageScale, imageMode, autoAlign, reduceMotion
        case onlineSources, pageTurnStyle, spread, tapToTurn
        case readerColorPreset, brightness, pageMargin, justify, hyphenate
        case dropCap, readingFocus, comicFit, comicLayout, readingDirection
        case comicCoverSolo, mangaSnapToPage, preloadIntensity, pageTurnDistance
        case readerChromeDelayMs, comicNightFilter, immersive, preferencesVersion
        case dailyGoalMinutes, dictionaryEnabled, autoScrollSpeed, coverTheme, wellness
    }

    public init(from decoder: Decoder) throws {
        let partial = try PartialReaderPreferences(from: decoder)
        self = PreferencesMigrator.normalize(PreferencesMigrator.migrate(partial))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(theme, forKey: .theme)
        try c.encode(themeMode, forKey: .themeMode)
        try c.encode(themeSource, forKey: .themeSource)
        try c.encode(themeSeedColor, forKey: .themeSeedColor)
        try c.encode(customColors, forKey: .customColors)
        try c.encode(language, forKey: .language)
        try c.encode(motion, forKey: .motion)
        try c.encode(readerMode, forKey: .readerMode)
        try c.encode(fontSize, forKey: .fontSize)
        try c.encode(lineHeight, forKey: .lineHeight)
        try c.encode(columnWidth, forKey: .columnWidth)
        try c.encode(fontFamily, forKey: .fontFamily)
        try c.encode(customFontStack, forKey: .customFontStack)
        try c.encode(imageScale, forKey: .imageScale)
        try c.encode(imageMode, forKey: .imageMode)
        try c.encode(autoAlign, forKey: .autoAlign)
        try c.encode(reduceMotion, forKey: .reduceMotion)
        try c.encode(onlineSources, forKey: .onlineSources)
        try c.encode(pageTurnStyle, forKey: .pageTurnStyle)
        try c.encode(spread, forKey: .spread)
        try c.encode(tapToTurn, forKey: .tapToTurn)
        try c.encode(readerColorPreset, forKey: .readerColorPreset)
        try c.encode(brightness, forKey: .brightness)
        try c.encode(pageMargin, forKey: .pageMargin)
        try c.encode(justify, forKey: .justify)
        try c.encode(hyphenate, forKey: .hyphenate)
        try c.encode(dropCap, forKey: .dropCap)
        try c.encode(readingFocus, forKey: .readingFocus)
        try c.encode(comicFit, forKey: .comicFit)
        try c.encode(comicLayout, forKey: .comicLayout)
        try c.encode(readingDirection, forKey: .readingDirection)
        try c.encode(comicCoverSolo, forKey: .comicCoverSolo)
        try c.encode(mangaSnapToPage, forKey: .mangaSnapToPage)
        try c.encodeIfPresent(preloadIntensity, forKey: .preloadIntensity)
        try c.encodeIfPresent(pageTurnDistance, forKey: .pageTurnDistance)
        try c.encodeIfPresent(readerChromeDelayMs, forKey: .readerChromeDelayMs)
        try c.encodeIfPresent(comicNightFilter, forKey: .comicNightFilter)
        try c.encode(immersive, forKey: .immersive)
        try c.encode(preferencesVersion, forKey: .preferencesVersion)
        try c.encode(dailyGoalMinutes, forKey: .dailyGoalMinutes)
        try c.encode(dictionaryEnabled, forKey: .dictionaryEnabled)
        try c.encode(autoScrollSpeed, forKey: .autoScrollSpeed)
        try c.encode(coverTheme, forKey: .coverTheme)
        try c.encode(wellness, forKey: .wellness)
        try encodeUnknownFields(unknownFields, to: encoder)
    }

    public func toPartial() -> PartialReaderPreferences {
        PartialReaderPreferences(
            theme: theme,
            themeMode: themeMode,
            themeSource: themeSource,
            themeSeedColor: themeSeedColor,
            customColors: PartialThemeCustomColors(
                primary: customColors.primary,
                secondary: customColors.secondary,
                tertiary: customColors.tertiary,
                surface: customColors.surface
            ),
            language: language,
            motion: motion,
            readerMode: readerMode,
            fontSize: fontSize,
            lineHeight: lineHeight,
            columnWidth: columnWidth,
            fontFamily: fontFamily,
            customFontStack: customFontStack,
            imageScale: imageScale,
            imageMode: imageMode,
            autoAlign: autoAlign,
            reduceMotion: reduceMotion,
            onlineSources: onlineSources,
            pageTurnStyle: pageTurnStyle,
            spread: spread,
            tapToTurn: tapToTurn,
            readerColorPreset: readerColorPreset,
            brightness: brightness,
            pageMargin: pageMargin,
            justify: justify,
            hyphenate: hyphenate,
            dropCap: dropCap,
            readingFocus: readingFocus,
            comicFit: comicFit,
            comicLayout: comicLayout,
            readingDirection: readingDirection,
            comicCoverSolo: comicCoverSolo,
            mangaSnapToPage: mangaSnapToPage,
            preloadIntensity: preloadIntensity,
            pageTurnDistance: pageTurnDistance,
            readerChromeDelayMs: readerChromeDelayMs,
            comicNightFilter: comicNightFilter,
            immersive: immersive,
            preferencesVersion: preferencesVersion,
            dailyGoalMinutes: dailyGoalMinutes,
            dictionaryEnabled: dictionaryEnabled,
            autoScrollSpeed: autoScrollSpeed,
            coverTheme: coverTheme,
            wellness: PartialWellnessPreferences(
                pomodoroEnabled: wellness.pomodoroEnabled,
                pomodoroMinutes: wellness.pomodoroMinutes,
                eveningModeEnabled: wellness.eveningModeEnabled,
                eveningModeStart: wellness.eveningModeStart,
                eveningModeEnd: wellness.eveningModeEnd,
                showDailySummary: wellness.showDailySummary
            ),
            unknownFields: unknownFields
        )
    }
}
