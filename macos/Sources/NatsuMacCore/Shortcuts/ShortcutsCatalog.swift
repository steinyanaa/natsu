import Foundation

public enum ShortcutCategory: String, CaseIterable, Identifiable, Sendable {
    case navigation = "Navigation"
    case reading = "Reading"
    case viewAndDisplay = "View & Display"
    case windowsAndSearch = "Windows & Search"

    public var id: String { rawValue }
}

public struct ShortcutDescriptor: Identifiable, Equatable, Sendable {
    public var id: String
    public var category: ShortcutCategory
    public var keys: String
    public var title: String
    public var detail: String

    public init(
        id: String,
        category: ShortcutCategory,
        keys: String,
        title: String,
        detail: String
    ) {
        self.id = id
        self.category = category
        self.keys = keys
        self.title = title
        self.detail = detail
    }
}

/// Localized macOS-native shortcut catalog using standard Apple symbols (`⌘`, `⇧`, `⌥`, `⌃`).
/// Replaces hardcoded Chinese labels and mixed `Ctrl/⌘` strings.
public enum ShortcutsCatalog {
    public static func entries(for language: LanguageCode = .enUS) -> [ShortcutDescriptor] {
        switch language {
        case .enUS:
            return englishEntries
        case .jaJP:
            return japaneseEntries
        case .zhCN:
            return chineseEntries
        }
    }

    public static func grouped(for language: LanguageCode = .enUS) -> [(category: ShortcutCategory, items: [ShortcutDescriptor])] {
        let all = entries(for: language)
        return ShortcutCategory.allCases.compactMap { category in
            let items = all.filter { $0.category == category }
            return items.isEmpty ? nil : (category, items)
        }
    }

    private static let englishEntries: [ShortcutDescriptor] = [
        ShortcutDescriptor(id: "next-prev-page", category: .navigation, keys: "← / →", title: "Previous / Next Page", detail: "Respects LTR and RTL manga direction"),
        ShortcutDescriptor(id: "page-up-down", category: .navigation, keys: "⇞ / ⇟", title: "Page Up / Page Down", detail: "Advance or rewind one full page"),
        ShortcutDescriptor(id: "scroll-up-down", category: .navigation, keys: "↑ / ↓", title: "Scroll Up / Down", detail: "Smooth vertical scroll in scroll mode"),

        ShortcutDescriptor(id: "auto-scroll", category: .reading, keys: "Space", title: "Toggle Auto-Scroll", detail: "Start or pause continuous auto-scrolling"),
        ShortcutDescriptor(id: "auto-scroll-speed", category: .reading, keys: ", / .", title: "Auto-Scroll Speed", detail: "Decrease or increase scroll speed"),
        ShortcutDescriptor(id: "bookmark", category: .reading, keys: "⌘D", title: "Add Bookmark", detail: "Bookmark the current chapter or page"),
        ShortcutDescriptor(id: "read-aloud", category: .reading, keys: "⇧⌘R", title: "Read Aloud", detail: "Start or stop text-to-speech playback"),

        ShortcutDescriptor(id: "immersive", category: .viewAndDisplay, keys: "I", title: "Immersive Mode", detail: "Auto-hide reader toolbar chrome"),
        ShortcutDescriptor(id: "brightness", category: .viewAndDisplay, keys: "[ / ]", title: "Reading Brightness", detail: "Decrease or increase brightness by 5%"),
        ShortcutDescriptor(id: "inspector", category: .viewAndDisplay, keys: "⌥⌘I", title: "Toggle Inspector", detail: "Show or hide Contents, Bookmarks, and Notes"),
        ShortcutDescriptor(id: "sidebar", category: .viewAndDisplay, keys: "⌥⌘S", title: "Toggle Sidebar", detail: "Show or hide the Library sidebar"),

        ShortcutDescriptor(id: "quick-open", category: .windowsAndSearch, keys: "⌘K", title: "Quick Open Palette", detail: "Jump to any book, open window, or command"),
        ShortcutDescriptor(id: "find", category: .windowsAndSearch, keys: "⌘F", title: "Find in Book", detail: "Search across all chapters in the active reader"),
        ShortcutDescriptor(id: "import", category: .windowsAndSearch, keys: "⌘O", title: "Import Books…", detail: "Import EPUB, PDF, CBZ, MOBI, or TXT files"),
        ShortcutDescriptor(id: "settings", category: .windowsAndSearch, keys: "⌘,", title: "Settings…", detail: "Open the native tabbed Preferences window"),
        ShortcutDescriptor(id: "library-window", category: .windowsAndSearch, keys: "⌘0", title: "Show Library Window", detail: "Focus or open the primary Library window"),
        ShortcutDescriptor(id: "shortcuts", category: .windowsAndSearch, keys: "⌘/", title: "Keyboard Shortcuts", detail: "Show or hide this shortcut reference sheet"),
        ShortcutDescriptor(id: "dismiss", category: .windowsAndSearch, keys: "Esc", title: "Dismiss Overlay", detail: "Close Command Palette, search, or sheets")
    ]

    private static let japaneseEntries: [ShortcutDescriptor] = [
        ShortcutDescriptor(id: "next-prev-page", category: .navigation, keys: "← / →", title: "前 / 次のページ", detail: "左綴じ・右綴じ（漫画）に対応"),
        ShortcutDescriptor(id: "page-up-down", category: .navigation, keys: "⇞ / ⇟", title: "Page Up / Page Down", detail: "1ページ分スクロール"),
        ShortcutDescriptor(id: "scroll-up-down", category: .navigation, keys: "↑ / ↓", title: "上下スクロール", detail: "スクロールモードで移動"),

        ShortcutDescriptor(id: "auto-scroll", category: .reading, keys: "Space", title: "自動スクロール切替", detail: "自動スクロールの開始・停止"),
        ShortcutDescriptor(id: "auto-scroll-speed", category: .reading, keys: ", / .", title: "自動スクロール速度", detail: "速度を下げる / 上げる"),
        ShortcutDescriptor(id: "bookmark", category: .reading, keys: "⌘D", title: "ブックマーク追加", detail: "現在の位置をブックマーク"),
        ShortcutDescriptor(id: "read-aloud", category: .reading, keys: "⇧⌘R", title: "読み上げ", detail: "音声読み上げの開始・停止"),

        ShortcutDescriptor(id: "immersive", category: .viewAndDisplay, keys: "I", title: "没入モード", detail: "ツールバーを自動で隠す"),
        ShortcutDescriptor(id: "brightness", category: .viewAndDisplay, keys: "[ / ]", title: "明るさ調整", detail: "明るさを5%下げる / 上げる"),
        ShortcutDescriptor(id: "inspector", category: .viewAndDisplay, keys: "⌥⌘I", title: "インスペクタ表示切替", detail: "目次・ブックマーク・メモの表示"),
        ShortcutDescriptor(id: "sidebar", category: .viewAndDisplay, keys: "⌥⌘S", title: "サイドバー表示切替", detail: "ライブラリサイドバーの表示"),

        ShortcutDescriptor(id: "quick-open", category: .windowsAndSearch, keys: "⌘K", title: "クイックオープン", detail: "本・開いているウィンドウ・コマンドを検索"),
        ShortcutDescriptor(id: "find", category: .windowsAndSearch, keys: "⌘F", title: "本の中を検索", detail: "全章からテキストを検索"),
        ShortcutDescriptor(id: "import", category: .windowsAndSearch, keys: "⌘O", title: "本を読み込む…", detail: "EPUB / PDF / CBZ / MOBI / TXT を追加"),
        ShortcutDescriptor(id: "settings", category: .windowsAndSearch, keys: "⌘,", title: "設定…", detail: "環境設定ウィンドウを開く"),
        ShortcutDescriptor(id: "library-window", category: .windowsAndSearch, keys: "⌘0", title: "ライブラリを表示", detail: "ライブラリウィンドウに切り替え"),
        ShortcutDescriptor(id: "shortcuts", category: .windowsAndSearch, keys: "⌘/", title: "キーボードショートカット", detail: "この一覧を表示 / 隠す"),
        ShortcutDescriptor(id: "dismiss", category: .windowsAndSearch, keys: "Esc", title: "閉じる", detail: "パレットや検索バーを閉じる")
    ]

    private static let chineseEntries: [ShortcutDescriptor] = [
        ShortcutDescriptor(id: "next-prev-page", category: .navigation, keys: "← / →", title: "上一页 / 下一页", detail: "自动适配从左到右与日漫从右到左方向"),
        ShortcutDescriptor(id: "page-up-down", category: .navigation, keys: "⇞ / ⇟", title: "向上翻页 / 向下翻页", detail: "按整页前进或后退"),
        ShortcutDescriptor(id: "scroll-up-down", category: .navigation, keys: "↑ / ↓", title: "上下滚动", detail: "滚动模式下平滑移动"),

        ShortcutDescriptor(id: "auto-scroll", category: .reading, keys: "Space", title: "切换自动滚动", detail: "开始或暂停自动滚动"),
        ShortcutDescriptor(id: "auto-scroll-speed", category: .reading, keys: ", / .", title: "调整滚动速度", detail: "降低或提高自动滚动速度"),
        ShortcutDescriptor(id: "bookmark", category: .reading, keys: "⌘D", title: "添加书签", detail: "收藏当前章节或页码"),
        ShortcutDescriptor(id: "read-aloud", category: .reading, keys: "⇧⌘R", title: "朗读", detail: "开始或停止语音朗读"),

        ShortcutDescriptor(id: "immersive", category: .viewAndDisplay, keys: "I", title: "沉浸模式", detail: "自动隐藏阅读器工具栏"),
        ShortcutDescriptor(id: "brightness", category: .viewAndDisplay, keys: "[ / ]", title: "阅读亮度", detail: "亮度 -5% / +5%"),
        ShortcutDescriptor(id: "inspector", category: .viewAndDisplay, keys: "⌥⌘I", title: "切换检查器", detail: "显示或隐藏目录、书签与笔记"),
        ShortcutDescriptor(id: "sidebar", category: .viewAndDisplay, keys: "⌥⌘S", title: "切换侧边栏", detail: "显示或隐藏书架侧边栏"),

        ShortcutDescriptor(id: "quick-open", category: .windowsAndSearch, keys: "⌘K", title: "快速打开", detail: "跳转到任意书籍、已打开窗口或命令"),
        ShortcutDescriptor(id: "find", category: .windowsAndSearch, keys: "⌘F", title: "全书搜索", detail: "在当前书籍的所有章节中搜索"),
        ShortcutDescriptor(id: "import", category: .windowsAndSearch, keys: "⌘O", title: "导入书籍…", detail: "导入 EPUB、PDF、CBZ、MOBI 或 TXT"),
        ShortcutDescriptor(id: "settings", category: .windowsAndSearch, keys: "⌘,", title: "设置…", detail: "打开原生标签页设置窗口"),
        ShortcutDescriptor(id: "library-window", category: .windowsAndSearch, keys: "⌘0", title: "显示书架窗口", detail: "聚焦或打开主书架窗口"),
        ShortcutDescriptor(id: "shortcuts", category: .windowsAndSearch, keys: "⌘/", title: "快捷键列表", detail: "显示或隐藏快捷键参考面板"),
        ShortcutDescriptor(id: "dismiss", category: .windowsAndSearch, keys: "Esc", title: "关闭浮层", detail: "关闭命令面板、搜索栏或弹窗")
    ]
}
