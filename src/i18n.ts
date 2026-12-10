import type { LanguageCode } from "./types";

export type TranslationKey =
  | "appName"
  | "library"
  | "recent"
  | "settings"
  | "import"
  | "search"
  | "all"
  | "novels"
  | "comics"
  | "pdf"
  | "grid"
  | "list"
  | "emptyTitle"
  | "emptyBody"
  | "continueReading"
  | "open"
  | "remove"
  | "back"
  | "bookmark"
  | "bookmarked"
  | "addBookmark"
  | "rename"
  | "deleteSelected"
  | "selectAll"
  | "clearSelection"
  | "bookmarkAdded"
  | "contents"
  | "appearance"
  | "theme"
  | "themeMode"
  | "themeSource"
  | "presetTheme"
  | "seedColor"
  | "customColors"
  | "primaryColor"
  | "secondaryColor"
  | "tertiaryColor"
  | "surfaceColor"
  | "contrastPreviewBody"
  | "contrastPreviewMuted"
  | "contrastPreviewButton"
  | "contrastStatusPass"
  | "contrastStatusWarn"
  | "resetCustomToMode"
  | "language"
  | "motion"
  | "readerMode"
  | "fontSize"
  | "lineHeight"
  | "columnWidth"
  | "fontFamily"
  | "customFont"
  | "fontPreview"
  | "imageScale"
  | "fitScreen"
  | "autoAlign"
  | "ramune"
  | "seaside"
  | "natsumatsuri"
  | "google-night"
  | "sourcePreset"
  | "sourceSeed"
  | "sourceCustom"
  | "modeSystem"
  | "modeLight"
  | "modeDark"
  | "fontSerifCn"
  | "fontAnthropicSans"
  | "fontSans"
  | "fontKai"
  | "fontJpSerif"
  | "fontSerifEn"
  | "fontCustom"
  | "zh"
  | "ja"
  | "en"
  | "fullMotion"
  | "gentleMotion"
  | "reducedMotion"
  | "scroll"
  | "paged"
  | "loading"
  | "loadError"
  | "unsupported"
  | "previous"
  | "next"
  | "zoomIn"
  | "zoomOut"
  | "page"
  | "brightness"
  | "progress"
  | "bookmarks"
  | "noBookmarks"
  | "noRecent"
  | "notes"
  | "closeNote"
  | "clearNotes"
  | "confirmRemove"
  | "cancel"
  | "editMetadata"
  | "saveChanges"
  | "titleLabel"
  | "authorLabel"
  | "dropToImport"
  | "sortBy"
  | "sortRecent"
  | "sortTitle"
  | "sortAuthor"
  | "sortProgress"
  | "sortSize"
  | "stats"
  | "thisWeek"
  | "totalMinutes"
  | "activeDays"
  | "noStats"
  | "exportData"
  | "importData"
  | "dataManagement"
  | "collections"
  | "newCollection"
  | "collectionName"
  | "noCollections"
  | "addToCollection"
  | "removeFromCollection"
  | "allBooks"
  | "batchDelete"
  | "commandPalette"
  | "switchBook"
  | "dailyGoal"
  | "minutesPerDay"
  | "streak"
  | "streakDays"
  | "todayProgress"
  | "goalReached"
  | "chapterOf"
  | "dropCap"
  | "presetSources"
  | "exportNotes"
  | "exportMarkdown"
  | "exportAnki"
  | "exportSuccess"
  | "refetchCover"
  | "weeklySpeed"
  | "charsPerMin"
  | "readingTrend"
  | "heatmapTitle"
  | "readerCrashed"
  | "retryReader"
  | "returnToLibrary"
  | "pdfPageRenderFailed"
  | "pdfPageImageOnly"
  | "statsRegionLabel"
  | "chartView"
  | "tableView"
  | "chartViewSwitcher"
  | "heatmapScrollRegion"
  | "heatmapAriaLabel"
  | "readingCurveAriaLabel"
  | "dateColumn"
  | "minutesColumn"
  | "activityLevelColumn"
  | "heatmapTier0"
  | "heatmapTier1"
  | "heatmapTier2"
  | "heatmapTier3"
  | "monthJan"
  | "monthFeb"
  | "monthMar"
  | "monthApr"
  | "monthMay"
  | "monthJun"
  | "monthJul"
  | "monthAug"
  | "monthSep"
  | "monthOct"
  | "monthNov"
  | "monthDec"
  | "close"
  | "selectionMenu"
  | "copySelection"
  | "highlightColors"
  | "highlightYellow"
  | "highlightGreen"
  | "highlightBlue"
  | "highlightPink"
  | "addNote"
  | "lookupDictionary"
  | "moreActions"
  | "ttsControls"
  | "ttsPlay"
  | "ttsPause"
  | "ttsPreviousSentence"
  | "ttsNextSentence"
  | "ttsRate"
  | "ttsVoice"
  | "ttsClose"
  | "readAloud"
  | "autoScroll"
  | "pauseAutoScroll"
  | "readingFocus"
  | "keyboardShortcuts"
  | "readerPaperPreset"
  | "sourceKind"
  | "removeSource"
  | "toggleSource"
  | "commandPaletteResults"
  | "searchOnlinePlaceholder"
  | "closeOnlineSearch";

const zh: Record<TranslationKey, string> = {
  appName: "Natsu",
  library: "书架",
  recent: "最近",
  settings: "设置",
  import: "导入",
  search: "搜索书名、格式",
  all: "全部",
  novels: "小说",
  comics: "漫画",
  pdf: "PDF",
  grid: "网格",
  list: "列表",
  emptyTitle: "把书放进这个夏天",
  emptyBody: "支持 EPUB、TXT、MOBI、PDF、CBZ 和 CBR。本地导入，本地阅读。",
  continueReading: "继续阅读",
  open: "打开",
  remove: "移除",
  back: "返回",
  bookmark: "书签",
  bookmarked: "已加书签",
  addBookmark: "添加书签",
  rename: "重命名",
  deleteSelected: "删除所选",
  selectAll: "全选",
  clearSelection: "取消选择",
  bookmarkAdded: "已添加书签",
  contents: "目录",
  appearance: "外观",
  theme: "主题",
  themeMode: "主题模式",
  themeSource: "配色来源",
  presetTheme: "预设主题",
  seedColor: "Seed Color",
  customColors: "自定义颜色",
  primaryColor: "Primary",
  secondaryColor: "Secondary",
  tertiaryColor: "Tertiary",
  surfaceColor: "Surface",
  contrastPreviewBody: "正文示例",
  contrastPreviewMuted: "辅助说明",
  contrastPreviewButton: "主按钮",
  contrastStatusPass: "AA 对比度正常",
  contrastStatusWarn: "对比度偏低",
  resetCustomToMode: "重置为当前模式",
  language: "语言",
  motion: "动效",
  readerMode: "阅读模式",
  fontSize: "字号",
  lineHeight: "行距",
  columnWidth: "栏宽",
  fontFamily: "字体",
  customFont: "自定义字体栈",
  fontPreview: "字体预览：夏日、青春、物语、Reading",
  imageScale: "插图大小",
  fitScreen: "自适应屏幕",
  autoAlign: "自动对齐",
  ramune: "波子汽水",
  seaside: "海边薄荷",
  natsumatsuri: "夏祭夜",
  "google-night": "Google 暗夜",
  sourcePreset: "预设",
  sourceSeed: "Seed",
  sourceCustom: "自定义",
  modeSystem: "跟随系统",
  modeLight: "亮色",
  modeDark: "暗色",
  fontSerifCn: "文学宋体",
  fontAnthropicSans: "Anthropic Sans",
  fontSans: "系统黑体",
  fontKai: "楷体",
  fontJpSerif: "日文明朝",
  fontSerifEn: "英文衬线",
  fontCustom: "自定义",
  zh: "中文",
  ja: "日本語",
  en: "English",
  fullMotion: "完整",
  gentleMotion: "柔和",
  reducedMotion: "减少",
  scroll: "连续",
  paged: "分页",
  loading: "加载中",
  loadError: "文件加载失败",
  unsupported: "这个文件暂时无法解析，可能已加密或格式损坏。",
  previous: "上一页",
  next: "下一页",
  zoomIn: "放大",
  zoomOut: "缩小",
  page: "页",
  brightness: "亮度",
  progress: "进度",
  bookmarks: "书签",
  noBookmarks: "还没有书签",
  noRecent: "还没有最近阅读",
  notes: "注释",
  closeNote: "关闭注释",
  clearNotes: "清空",
  confirmRemove: "确认移除",
  cancel: "取消",
  editMetadata: "编辑书籍信息",
  saveChanges: "保存",
  titleLabel: "书名",
  authorLabel: "作者",
  dropToImport: "松开以导入",
  sortBy: "排序",
  sortRecent: "最近",
  sortTitle: "书名",
  sortAuthor: "作者",
  sortProgress: "进度",
  sortSize: "大小",
  stats: "统计",
  thisWeek: "本周",
  totalMinutes: "总分钟",
  activeDays: "活跃天数",
  noStats: "还没有阅读记录",
  exportData: "导出数据",
  importData: "导入数据",
  dataManagement: "数据管理",
  collections: "收藏夹",
  newCollection: "新建收藏夹",
  collectionName: "收藏夹名称",
  noCollections: "还没有收藏夹",
  addToCollection: "加入收藏夹",
  removeFromCollection: "从收藏夹移除",
  allBooks: "全部书籍",
  batchDelete: "批量删除",
  commandPalette: "快速切换书籍",
  switchBook: "切换书籍",
  dailyGoal: "每日阅读目标",
  minutesPerDay: "分钟 / 天",
  streak: "连续打卡",
  streakDays: "天",
  todayProgress: "今日进度",
  goalReached: "达成目标 🎉",
  chapterOf: "章节",
  dropCap: "首字下沉",
  presetSources: "预设书源",
  exportNotes: "导出笔记",
  exportMarkdown: "Markdown 笔记",
  exportAnki: "Anki 闪卡 (TSV)",
  exportSuccess: "已导出",
  refetchCover: "重新抓取封面",
  weeklySpeed: "本周均速",
  charsPerMin: "字/分钟",
  readingTrend: "近 30 天",
  heatmapTitle: "阅读热力",
  readerCrashed: "阅读器刚刚走神了",
  retryReader: "重试当前书",
  returnToLibrary: "返回书架",
  pdfPageRenderFailed: "这一页暂时无法渲染",
  pdfPageImageOnly: "此页为图片内容，暂无可选文字",
  statsRegionLabel: "阅读统计",
  chartView: "图表",
  tableView: "表格",
  chartViewSwitcher: "视图切换",
  heatmapScrollRegion: "阅读热力滚动区域",
  heatmapAriaLabel: "过去一年阅读热力图",
  readingCurveAriaLabel: "近 30 天阅读时长趋势图",
  dateColumn: "日期",
  minutesColumn: "分钟",
  activityLevelColumn: "活跃等级",
  heatmapTier0: "0分钟",
  heatmapTier1: "1-15分钟",
  heatmapTier2: "16-45分钟",
  heatmapTier3: "46+分钟",
  monthJan: "1月",
  monthFeb: "2月",
  monthMar: "3月",
  monthApr: "4月",
  monthMay: "5月",
  monthJun: "6月",
  monthJul: "7月",
  monthAug: "8月",
  monthSep: "9月",
  monthOct: "10月",
  monthNov: "11月",
  monthDec: "12月",
  close: "关闭",
  selectionMenu: "文本操作",
  copySelection: "复制选中文本",
  highlightColors: "高亮颜色",
  highlightYellow: "黄色高亮",
  highlightGreen: "绿色高亮",
  highlightBlue: "蓝色高亮",
  highlightPink: "粉色高亮",
  addNote: "添加批注",
  lookupDictionary: "查词典",
  moreActions: "更多",
  ttsControls: "朗读控制",
  ttsPlay: "开始朗读",
  ttsPause: "暂停朗读",
  ttsPreviousSentence: "上一句",
  ttsNextSentence: "下一句",
  ttsRate: "朗读语速",
  ttsVoice: "朗读语音",
  ttsClose: "关闭朗读",
  readAloud: "朗读本章",
  autoScroll: "自动滚动",
  pauseAutoScroll: "暂停自动滚动",
  readingFocus: "阅读焦点",
  keyboardShortcuts: "快捷键",
  readerPaperPreset: "阅读纸色",
  sourceKind: "书源类型",
  removeSource: "移除书源",
  toggleSource: "启用书源",
  commandPaletteResults: "匹配的书籍",
  searchOnlinePlaceholder: "在线搜索书名或作者",
  closeOnlineSearch: "关闭在线搜索",
};

const ja: Record<TranslationKey, string> = {
  appName: "Natsu",
  library: "本棚",
  recent: "最近",
  settings: "設定",
  import: "読み込む",
  search: "タイトル・形式を検索",
  all: "すべて",
  novels: "小説",
  comics: "漫画",
  pdf: "PDF",
  grid: "グリッド",
  list: "リスト",
  emptyTitle: "夏の本棚をつくる",
  emptyBody: "EPUB、TXT、MOBI、PDF、CBZ、CBR に対応。ローカルで読めます。",
  continueReading: "続きを読む",
  open: "開く",
  remove: "削除",
  back: "戻る",
  bookmark: "しおり",
  bookmarked: "しおり済み",
  addBookmark: "しおりを追加",
  rename: "名前変更",
  deleteSelected: "選択を削除",
  selectAll: "すべて選択",
  clearSelection: "選択解除",
  bookmarkAdded: "しおりを追加しました",
  contents: "目次",
  appearance: "外観",
  theme: "テーマ",
  themeMode: "テーマモード",
  themeSource: "配色ソース",
  presetTheme: "プリセット",
  seedColor: "Seed Color",
  customColors: "カスタムカラー",
  primaryColor: "Primary",
  secondaryColor: "Secondary",
  tertiaryColor: "Tertiary",
  surfaceColor: "Surface",
  contrastPreviewBody: "本文サンプル",
  contrastPreviewMuted: "補足テキスト",
  contrastPreviewButton: "メインボタン",
  contrastStatusPass: "AA コントラスト適合",
  contrastStatusWarn: "コントラスト不足",
  resetCustomToMode: "現在のモードにリセット",
  language: "言語",
  motion: "動き",
  readerMode: "読書モード",
  fontSize: "文字サイズ",
  lineHeight: "行間",
  columnWidth: "本文幅",
  fontFamily: "フォント",
  customFont: "カスタムフォント",
  fontPreview: "プレビュー：夏日、青春、物語、Reading",
  imageScale: "挿絵サイズ",
  fitScreen: "画面に合わせる",
  autoAlign: "自動整列",
  ramune: "ラムネ",
  seaside: "海辺ミント",
  natsumatsuri: "夏祭りの夜",
  "google-night": "Google ナイト",
  sourcePreset: "プリセット",
  sourceSeed: "Seed",
  sourceCustom: "カスタム",
  modeSystem: "システム",
  modeLight: "ライト",
  modeDark: "ダーク",
  fontSerifCn: "中文セリフ",
  fontAnthropicSans: "Anthropic Sans",
  fontSans: "システムゴシック",
  fontKai: "楷書",
  fontJpSerif: "明朝",
  fontSerifEn: "欧文セリフ",
  fontCustom: "カスタム",
  zh: "中文",
  ja: "日本語",
  en: "English",
  fullMotion: "楽しい",
  gentleMotion: "やさしい",
  reducedMotion: "少なめ",
  scroll: "スクロール",
  paged: "ページ",
  loading: "読み込み中",
  loadError: "ファイルを読み込めません",
  unsupported: "暗号化または破損のため、この形式を解析できません。",
  previous: "前へ",
  next: "次へ",
  zoomIn: "拡大",
  zoomOut: "縮小",
  page: "ページ",
  brightness: "明るさ",
  progress: "進捗",
  bookmarks: "しおり",
  noBookmarks: "しおりはまだありません",
  noRecent: "最近読んだ本はまだありません",
  notes: "注釈",
  closeNote: "注釈を閉じる",
  clearNotes: "クリア",
  confirmRemove: "削除確認",
  cancel: "キャンセル",
  editMetadata: "書籍情報を編集",
  saveChanges: "保存",
  titleLabel: "タイトル",
  authorLabel: "著者",
  dropToImport: "ドロップして読み込む",
  sortBy: "並び替え",
  sortRecent: "最近",
  sortTitle: "タイトル",
  sortAuthor: "著者",
  sortProgress: "進捗",
  sortSize: "サイズ",
  stats: "統計",
  thisWeek: "今週",
  totalMinutes: "合計分",
  activeDays: "活動日数",
  noStats: "読書記録はまだありません",
  exportData: "データをエクスポート",
  importData: "データをインポート",
  dataManagement: "データ管理",
  collections: "コレクション",
  newCollection: "新規コレクション",
  collectionName: "コレクション名",
  noCollections: "コレクションがありません",
  addToCollection: "コレクションに追加",
  removeFromCollection: "コレクションから削除",
  allBooks: "すべての本",
  batchDelete: "一括削除",
  commandPalette: "本をすばやく切り替え",
  switchBook: "本を切り替え",
  dailyGoal: "毎日の読書目標",
  minutesPerDay: "分 / 日",
  streak: "連続記録",
  streakDays: "日",
  todayProgress: "今日の進捗",
  goalReached: "目標達成 🎉",
  chapterOf: "章",
  dropCap: "ドロップキャップ",
  presetSources: "プリセット書源",
  exportNotes: "ノートエクスポート",
  exportMarkdown: "Markdown",
  exportAnki: "Anki フラッシュカード (TSV)",
  exportSuccess: "エクスポート完了",
  refetchCover: "表紙を再取得",
  weeklySpeed: "今週の平均速度",
  charsPerMin: "文字/分",
  readingTrend: "過去30日",
  heatmapTitle: "読書ヒートマップ",
  readerCrashed: "リーダーで問題が発生しました",
  retryReader: "この本を再試行",
  returnToLibrary: "本棚に戻る",
  pdfPageRenderFailed: "このページを表示できません",
  pdfPageImageOnly: "画像のみのページ（選択可能なテキストなし）",
  statsRegionLabel: "読書統計",
  chartView: "グラフ",
  tableView: "表",
  chartViewSwitcher: "表示切替",
  heatmapScrollRegion: "読書ヒートマップのスクロール領域",
  heatmapAriaLabel: "過去1年間の読書ヒートマップ",
  readingCurveAriaLabel: "過去30日間の読書時間推移グラフ",
  dateColumn: "日付",
  minutesColumn: "分",
  activityLevelColumn: "活動レベル",
  heatmapTier0: "0分",
  heatmapTier1: "1〜15分",
  heatmapTier2: "16〜45分",
  heatmapTier3: "46分以上",
  monthJan: "1月",
  monthFeb: "2月",
  monthMar: "3月",
  monthApr: "4月",
  monthMay: "5月",
  monthJun: "6月",
  monthJul: "7月",
  monthAug: "8月",
  monthSep: "9月",
  monthOct: "10月",
  monthNov: "11月",
  monthDec: "12月",
  close: "閉じる",
  selectionMenu: "選択メニュー",
  copySelection: "選択テキストをコピー",
  highlightColors: "ハイライト色",
  highlightYellow: "黄色のハイライト",
  highlightGreen: "緑色のハイライト",
  highlightBlue: "青色のハイライト",
  highlightPink: "ピンクのハイライト",
  addNote: "メモを追加",
  lookupDictionary: "辞書で調べる",
  moreActions: "もっと見る",
  ttsControls: "読み上げコントロール",
  ttsPlay: "読み上げを再生",
  ttsPause: "読み上げを一時停止",
  ttsPreviousSentence: "前の文",
  ttsNextSentence: "次の文",
  ttsRate: "読み上げ速度",
  ttsVoice: "読み上げ音声",
  ttsClose: "読み上げを閉じる",
  readAloud: "この章を読み上げ",
  autoScroll: "自動スクロール",
  pauseAutoScroll: "自動スクロールを一時停止",
  readingFocus: "リーディングフォーカス",
  keyboardShortcuts: "キーボードショートカット",
  readerPaperPreset: "紙の色プリセット",
  sourceKind: "ソース種別",
  removeSource: "ソースを削除",
  toggleSource: "ソースを切り替え",
  commandPaletteResults: "一致する本",
  searchOnlinePlaceholder: "オンラインでタイトル・著者を検索",
  closeOnlineSearch: "オンライン検索を閉じる",
};

const en: Record<TranslationKey, string> = {
  appName: "Natsu",
  library: "Library",
  recent: "Recent",
  settings: "Settings",
  import: "Import",
  search: "Search title or format",
  all: "All",
  novels: "Novels",
  comics: "Comics",
  pdf: "PDF",
  grid: "Grid",
  list: "List",
  emptyTitle: "Bring books into summer",
  emptyBody: "Read EPUB, TXT, MOBI, PDF, CBZ and CBR locally.",
  continueReading: "Continue",
  open: "Open",
  remove: "Remove",
  back: "Back",
  bookmark: "Bookmark",
  bookmarked: "Bookmarked",
  addBookmark: "Add bookmark",
  rename: "Rename",
  deleteSelected: "Delete selected",
  selectAll: "Select all",
  clearSelection: "Clear selection",
  bookmarkAdded: "Bookmark added",
  contents: "Contents",
  appearance: "Appearance",
  theme: "Theme",
  themeMode: "Theme mode",
  themeSource: "Color source",
  presetTheme: "Preset theme",
  seedColor: "Seed Color",
  customColors: "Custom colors",
  primaryColor: "Primary",
  secondaryColor: "Secondary",
  tertiaryColor: "Tertiary",
  surfaceColor: "Surface",
  contrastPreviewBody: "Body text sample",
  contrastPreviewMuted: "Muted caption",
  contrastPreviewButton: "Primary button",
  contrastStatusPass: "AA Contrast OK",
  contrastStatusWarn: "Low contrast",
  resetCustomToMode: "Reset to mode",
  language: "Language",
  motion: "Motion",
  readerMode: "Reading mode",
  fontSize: "Font size",
  lineHeight: "Line height",
  columnWidth: "Text width",
  fontFamily: "Font",
  customFont: "Custom font stack",
  fontPreview: "Preview: 夏日, 青春, 物語, Reading",
  imageScale: "Image size",
  fitScreen: "Fit screen",
  autoAlign: "Auto align",
  ramune: "Ramune Blue",
  seaside: "Seaside Mint",
  natsumatsuri: "Natsumatsuri",
  "google-night": "Google Night",
  sourcePreset: "Preset",
  sourceSeed: "Seed",
  sourceCustom: "Custom",
  modeSystem: "System",
  modeLight: "Light",
  modeDark: "Dark",
  fontSerifCn: "Literary serif",
  fontAnthropicSans: "Anthropic Sans",
  fontSans: "System sans",
  fontKai: "Kai style",
  fontJpSerif: "JP Mincho",
  fontSerifEn: "English serif",
  fontCustom: "Custom",
  zh: "中文",
  ja: "日本語",
  en: "English",
  fullMotion: "Full",
  gentleMotion: "Gentle",
  reducedMotion: "Reduced",
  scroll: "Scroll",
  paged: "Paged",
  loading: "Loading",
  loadError: "Could not load file",
  unsupported: "This file cannot be parsed. It may be encrypted or damaged.",
  previous: "Previous",
  next: "Next",
  zoomIn: "Zoom in",
  zoomOut: "Zoom out",
  page: "Page",
  brightness: "Brightness",
  progress: "Progress",
  bookmarks: "Bookmarks",
  noBookmarks: "No bookmarks yet",
  noRecent: "No recent books yet",
  notes: "Notes",
  closeNote: "Close note",
  clearNotes: "Clear",
  confirmRemove: "Confirm removal",
  cancel: "Cancel",
  editMetadata: "Edit book info",
  saveChanges: "Save",
  titleLabel: "Title",
  authorLabel: "Author",
  dropToImport: "Drop to import",
  sortBy: "Sort",
  sortRecent: "Recent",
  sortTitle: "Title",
  sortAuthor: "Author",
  sortProgress: "Progress",
  sortSize: "Size",
  stats: "Stats",
  thisWeek: "This week",
  totalMinutes: "Total min",
  activeDays: "Active days",
  noStats: "No reading sessions yet",
  exportData: "Export data",
  importData: "Import data",
  dataManagement: "Data management",
  collections: "Collections",
  newCollection: "New collection",
  collectionName: "Collection name",
  noCollections: "No collections yet",
  addToCollection: "Add to collection",
  removeFromCollection: "Remove from collection",
  allBooks: "All books",
  batchDelete: "Delete selected",
  commandPalette: "Quick book switch",
  switchBook: "Switch book",
  dailyGoal: "Daily reading goal",
  minutesPerDay: "min / day",
  streak: "Streak",
  streakDays: "days",
  todayProgress: "Today",
  goalReached: "Goal reached 🎉",
  chapterOf: "Chapter",
  dropCap: "Drop Cap",
  presetSources: "Preset Sources",
  exportNotes: "Export Notes",
  exportMarkdown: "Markdown Notes",
  exportAnki: "Anki Flashcards (TSV)",
  exportSuccess: "Exported",
  refetchCover: "Re-fetch Cover",
  weeklySpeed: "Weekly Avg Speed",
  charsPerMin: "chars/min",
  readingTrend: "Last 30 Days",
  heatmapTitle: "Reading Heat Map",
  readerCrashed: "The reader hit a snag",
  retryReader: "Retry this book",
  returnToLibrary: "Return to library",
  pdfPageRenderFailed: "This page could not be rendered",
  pdfPageImageOnly: "Image-only page without selectable text",
  statsRegionLabel: "Reading statistics",
  chartView: "Chart",
  tableView: "Table",
  chartViewSwitcher: "View mode",
  heatmapScrollRegion: "Reading heat map scrollable region",
  heatmapAriaLabel: "Reading heat map over the past year",
  readingCurveAriaLabel: "Reading trend over the last 30 days",
  dateColumn: "Date",
  minutesColumn: "Minutes",
  activityLevelColumn: "Activity level",
  heatmapTier0: "0 min",
  heatmapTier1: "1–15 min",
  heatmapTier2: "16–45 min",
  heatmapTier3: "46+ min",
  monthJan: "Jan",
  monthFeb: "Feb",
  monthMar: "Mar",
  monthApr: "Apr",
  monthMay: "May",
  monthJun: "Jun",
  monthJul: "Jul",
  monthAug: "Aug",
  monthSep: "Sep",
  monthOct: "Oct",
  monthNov: "Nov",
  monthDec: "Dec",
  close: "Close",
  selectionMenu: "Selection actions",
  copySelection: "Copy selected text",
  highlightColors: "Highlight colors",
  highlightYellow: "Yellow highlight",
  highlightGreen: "Green highlight",
  highlightBlue: "Blue highlight",
  highlightPink: "Pink highlight",
  addNote: "Add note",
  lookupDictionary: "Look up in dictionary",
  moreActions: "More",
  ttsControls: "Read aloud controls",
  ttsPlay: "Play read aloud",
  ttsPause: "Pause read aloud",
  ttsPreviousSentence: "Previous sentence",
  ttsNextSentence: "Next sentence",
  ttsRate: "Speech rate",
  ttsVoice: "Speech voice",
  ttsClose: "Close read aloud",
  readAloud: "Read chapter aloud",
  autoScroll: "Auto scroll",
  pauseAutoScroll: "Pause auto scroll",
  readingFocus: "Reading focus",
  keyboardShortcuts: "Keyboard shortcuts",
  readerPaperPreset: "Paper color preset",
  sourceKind: "Source type",
  removeSource: "Remove source",
  toggleSource: "Toggle source",
  commandPaletteResults: "Matching books",
  searchOnlinePlaceholder: "Search title or author online",
  closeOnlineSearch: "Close online search",
};

const dictionaries = {
  "zh-CN": zh,
  "ja-JP": ja,
  "en-US": en
};

export function createTranslator(language: LanguageCode) {
  const dictionary = dictionaries[language] ?? dictionaries["zh-CN"];
  return (key: TranslationKey) => dictionary[key] ?? key;
}
