import Foundation

public enum ThemeName: String, Codable, CaseIterable, Identifiable, Sendable {
    case ramune
    case seaside
    case natsumatsuri
    case googleNight = "google-night"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ramune: return "Ramune"
        case .seaside: return "Seaside"
        case .natsumatsuri: return "Natsumatsuri"
        case .googleNight: return "Night Sky"
        }
    }

    public var seedHex: String {
        switch self {
        case .ramune: return "#35A7D8"
        case .seaside: return "#2C9C87"
        case .natsumatsuri: return "#FFB64D"
        case .googleNight: return "#8AB4F8"
        }
    }
}

public enum ThemeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

public enum ThemeSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case preset
    case seed
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .preset: return "Preset"
        case .seed: return "Seed Color"
        case .custom: return "Custom"
        }
    }
}

public enum LanguageCode: String, Codable, CaseIterable, Identifiable, Sendable {
    case enUS = "en-US"
    case jaJP = "ja-JP"
    case zhCN = "zh-CN"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .enUS: return "English"
        case .jaJP: return "日本語"
        case .zhCN: return "简体中文"
        }
    }
}

public enum MotionMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case full
    case gentle
    case reduced

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .full: return "Full"
        case .gentle: return "Gentle"
        case .reduced: return "Reduced"
        }
    }
}

public enum ReaderMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case scroll
    case paged

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .scroll: return "Scroll"
        case .paged: return "Paged"
        }
    }
}

public enum PageTurnStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case slide
    case fade
    case curl
    case none

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .slide: return "Slide"
        case .fade: return "Fade"
        case .curl: return "Page Curl"
        case .none: return "None"
        }
    }
}

public enum ReaderColorPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case `default`
    case paper
    case quiet
    case gray
    case night

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .default: return "Default"
        case .paper: return "Paper"
        case .quiet: return "Quiet"
        case .gray: return "Gray"
        case .night: return "Night"
        }
    }
}

public enum PageMargin: String, Codable, CaseIterable, Identifiable, Sendable {
    case narrow
    case normal
    case wide

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .narrow: return "Narrow"
        case .normal: return "Standard"
        case .wide: return "Wide"
        }
    }
}

public enum ReaderFontFamily: String, Codable, CaseIterable, Identifiable, Sendable {
    case serifCN = "serif-cn"
    case anthropicSans = "anthropic-sans"
    case sans
    case kai
    case jpSerif = "jp-serif"
    case serifEN = "serif-en"
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .serifCN: return "Song Serif (CN)"
        case .anthropicSans: return "Anthropic Sans"
        case .sans: return "System Sans"
        case .kai: return "Kaiti"
        case .jpSerif: return "Mincho (JP)"
        case .serifEN: return "Literata / New York"
        case .custom: return "Custom"
        }
    }
}

public enum ReaderImageMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case manual
    case fitScreen = "fit-screen"

    public var id: String { rawValue }
}

public enum ComicFitMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case width
    case height
    case page
    case original
    case manual

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .width: return "Fit Width"
        case .height: return "Fit Height"
        case .page: return "Fit Page"
        case .original: return "Original"
        case .manual: return "Manual"
        }
    }
}

public enum ComicLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case single
    case double
    case webtoon

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .single: return "Single Page"
        case .double: return "Double Spread"
        case .webtoon: return "Webtoon"
        }
    }
}

public enum ReadingDirection: String, Codable, CaseIterable, Identifiable, Sendable {
    case ltr
    case rtl

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ltr: return "Left to Right"
        case .rtl: return "Right to Left (Manga)"
        }
    }
}

public enum ReaderPreloadIntensity: String, Codable, CaseIterable, Identifiable, Sendable {
    case low
    case balanced
    case high

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .low: return "Low Memory"
        case .balanced: return "Balanced"
        case .high: return "Smoother"
        }
    }
}

public enum ReaderPageTurnDistance: String, Codable, CaseIterable, Identifiable, Sendable {
    case compact
    case normal
    case full

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .compact: return "Compact"
        case .normal: return "Normal"
        case .full: return "Full Screen"
        }
    }
}

public enum ComicNightFilter: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case sepia
    case dim
    case invert

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: return "Off"
        case .sepia: return "Warm Sepia"
        case .dim: return "Dim"
        case .invert: return "Invert"
        }
    }
}

public enum OnlineSourceKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case gutenberg
    case url
    case json
    case html
    case rss

    public var id: String { rawValue }

    public var displayName: String {
        rawValue.uppercased()
    }
}

public struct OnlineSource: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var enabled: Bool
    public var kind: OnlineSourceKind
    public var value: String

    public init(
        id: String = UUID().uuidString,
        name: String,
        enabled: Bool = true,
        kind: OnlineSourceKind,
        value: String
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.kind = kind
        self.value = value
    }
}

public struct ThemeCustomColors: Codable, Equatable, Hashable, Sendable {
    public var primary: String
    public var secondary: String
    public var tertiary: String
    public var surface: String

    public init(
        primary: String = "#0058BC",
        secondary: String = "#605E58",
        tertiary: String = "#4C5E6A",
        surface: String = "#F8F9FF"
    ) {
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
}

public struct ReaderPreferences: Codable, Equatable, Hashable, Sendable {
    public var theme: ThemeName
    public var themeMode: ThemeMode
    public var themeSource: ThemeSource
    public var themeSeedColor: String
    public var customColors: ThemeCustomColors
    public var language: LanguageCode
    public var motion: MotionMode
    public var readerMode: ReaderMode
    public var fontSize: Double
    public var lineHeight: Double
    public var columnWidth: Double
    public var fontFamily: ReaderFontFamily
    public var customFontStack: String
    public var imageScale: Double
    public var imageMode: ReaderImageMode
    public var autoAlign: Bool
    public var reduceMotion: Bool
    public var onlineSources: [OnlineSource]
    public var pageTurnStyle: PageTurnStyle
    public var tapToTurn: Bool
    public var readerColorPreset: ReaderColorPreset
    public var brightness: Double
    public var pageMargin: PageMargin
    public var justify: Bool
    public var hyphenate: Bool
    public var dropCap: Bool
    public var readingFocus: Bool
    public var comicFit: ComicFitMode
    public var comicLayout: ComicLayout
    public var readingDirection: ReadingDirection
    public var comicCoverSolo: Bool
    public var mangaSnapToPage: Bool
    public var preloadIntensity: ReaderPreloadIntensity
    public var pageTurnDistance: ReaderPageTurnDistance
    public var readerChromeDelayMs: Int
    public var comicNightFilter: ComicNightFilter
    public var immersive: Bool
    public var dailyGoalMinutes: Int
    public var dictionaryEnabled: Bool
    public var autoScrollSpeed: Double
    public var coverTheme: Bool
    public var wellness: WellnessPreferences

    public init(
        theme: ThemeName = .ramune,
        themeMode: ThemeMode = .system,
        themeSource: ThemeSource = .preset,
        themeSeedColor: String = "#0058BC",
        customColors: ThemeCustomColors = ThemeCustomColors(),
        language: LanguageCode = .enUS,
        motion: MotionMode = .full,
        readerMode: ReaderMode = .paged,
        fontSize: Double = 17,
        lineHeight: Double = 1.65,
        columnWidth: Double = 680,
        fontFamily: ReaderFontFamily = .serifEN,
        customFontStack: String = "",
        imageScale: Double = 100,
        imageMode: ReaderImageMode = .fitScreen,
        autoAlign: Bool = true,
        reduceMotion: Bool = false,
        onlineSources: [OnlineSource] = [
            OnlineSource(
                id: "gutenberg",
                name: "Project Gutenberg",
                enabled: true,
                kind: .gutenberg,
                value: "https://gutendex.com/books"
            )
        ],
        pageTurnStyle: PageTurnStyle = .slide,
        tapToTurn: Bool = true,
        readerColorPreset: ReaderColorPreset = .paper,
        brightness: Double = 1.0,
        pageMargin: PageMargin = .normal,
        justify: Bool = true,
        hyphenate: Bool = true,
        dropCap: Bool = true,
        readingFocus: Bool = false,
        comicFit: ComicFitMode = .page,
        comicLayout: ComicLayout = .single,
        readingDirection: ReadingDirection = .ltr,
        comicCoverSolo: Bool = true,
        mangaSnapToPage: Bool = true,
        preloadIntensity: ReaderPreloadIntensity = .balanced,
        pageTurnDistance: ReaderPageTurnDistance = .normal,
        readerChromeDelayMs: Int = 2400,
        comicNightFilter: ComicNightFilter = .off,
        immersive: Bool = false,
        dailyGoalMinutes: Int = 30,
        dictionaryEnabled: Bool = true,
        autoScrollSpeed: Double = 40,
        coverTheme: Bool = true,
        wellness: WellnessPreferences = WellnessPreferences()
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
        self.dailyGoalMinutes = dailyGoalMinutes
        self.dictionaryEnabled = dictionaryEnabled
        self.autoScrollSpeed = autoScrollSpeed
        self.coverTheme = coverTheme
        self.wellness = wellness
    }
}
