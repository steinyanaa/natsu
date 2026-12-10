<div align="center">

<img src="build/icon.png" width="96" alt="Natsu Logo" />

# Natsu 夏

**A Material 3 desktop reader for manga, light novels, and e-books**  
**基于 Material 3 的桌面漫画、轻小说与电子书阅读器**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Electron](https://img.shields.io/badge/Electron-41-47848F?logo=electron&logoColor=white)](https://www.electronjs.org/)
[![React](https://img.shields.io/badge/React-19-61DAFB?logo=react&logoColor=white)](https://react.dev/)
[![TypeScript](https://img.shields.io/badge/TypeScript-6-3178C6?logo=typescript&logoColor=white)](https://www.typescriptlang.org/)
[![Platform](https://img.shields.io/badge/Platform-Windows-0078D4?logo=windows&logoColor=white)](https://github.com/steinyanaa/natsu/releases)

[Download / 下载](#download--下载) · [Features / 功能](#features--功能) · [Usage / 使用指南](#usage-guide--使用指南) · [Development / 开发](#development--开发)

</div>

---

## Latest release / 最新版本

**v1.7.1** focuses on reader smoothness, cleaner architecture, and a more polished continuation flow:

- **Adaptive comic/PDF preloading** - the render and preload windows now respond to scroll speed and the new preload intensity setting, keeping fast page turns responsive without permanently holding too much memory.
- **Shared smoothness architecture** - scroll velocity sampling and preload profile selection live in focused helpers/hooks instead of being duplicated across Comic and PDF panes.
- **More stable anchors** - page/chapter anchors now update independently from percent-only progress, so resize, font, panel, and layout changes keep the reader closer to the same position.
- **Reading feel controls** - Settings adds page-turn distance, toolbar auto-hide delay, and preload intensity controls.
- **Continue card** - the library surfaces the most recent book with progress for faster resume.

Earlier, **v1.7.0** was the manga/PDF lazy loading, snapping, thumbnail seek, and storage slim-down release.

See [CHANGELOG.md](CHANGELOG.md) for the full history.

## Download / 下载

Go to [Releases](https://github.com/steinyanaa/natsu/releases) and download the latest `Natsu-x.x.x.exe` portable executable. No installation is required — double-click and read.

前往 [Releases](https://github.com/steinyanaa/natsu/releases) 下载最新的 `Natsu-x.x.x.exe` 便携版可执行文件，无需安装，双击即用。

> Requirements / 系统要求：Windows 10 / 11 (x64)

---

## Features / 功能

### Format support / 格式支持

| Format | Description |
| --- | --- |
| EPUB | Reflow text and fixed-layout manga pages / 回流文本与固定版式漫画 |
| MOBI / AZW3 | Kindle-style e-books / Kindle 电子书格式 |
| TXT | Plain text novels / 纯文本小说 |
| PDF | Streamed virtual-page rendering (HTTP Range) / 流式虚拟页渲染（按需取页） |
| CBZ / CBR / ZIP / RAR | Manga archives, lazy page decode / 漫画压缩包，逐页懒解压 |

### Library management / 书架管理

- **Drag-and-drop import** — drop files onto the library window to import them instantly.
- **Collections** — create named collections from the side rail; click to filter the shelf to that collection; tag books into multiple collections.
- **Batch operations** — `Ctrl+Click` to multi-select tiles; floating bar for bulk delete.
- **Shelf sort** — sort by recent activity, title, author, reading progress, or file size.
- **Metadata editing** — edit the title and author of any imported book via the pencil icon.
- **Delete confirmation** — a dialog prevents accidental deletion of bookmarks and progress.
- **Data backup** — export all bookmarks, highlights, and reading sessions as JSON; import back on any machine.

### Reading experience / 阅读体验

- Apple Books-style reader shell with frosted-glass toolbar.
- Tap-zone navigation: left/right sides turn pages, center toggles controls.
- Keyboard shortcuts for page turning, search, brightness, immersive mode, and help (`?`).
- Full-book search, bookmarks, persistent highlights, annotations, and notes panel.
- Accessible full-book search dialog with stable keyboard navigation and live result count.
- **Reading focus / 阅读焦点** — optional center-paragraph focus mode for long-form text and EPUB reading.
- Reader recovery panel, safer EPUB/PDF fallbacks, and undoable bookmark deletion.
- TTS read-aloud bar with speed and voice selection.
- **Page-turn animations** — slide, fade, **卷曲 (page curl)**, or none; respects system reduced-motion.
- **Anthropic Sans font option** — Inter Variable placeholder (OFL licensed), selectable in Settings → 字体.
- **Apple Books-style 3D cover hover** — perspective + rotateY animation on the shelf; respects reduced-motion.
- **Open-book FLIP transition** — GPU-composited clip-path expand animation when opening a book.
- **Drop-cap chapter openings** — 3-line first-letter drop cap with centred, decorated chapter title for EPUB.
- **Chapter scrubber** — interactive progress bar at the bottom of the reader; chapter-dot markers, hover titles, drag-to-seek, keyboard accessible (arrow keys ±1 chapter, Home/End).
- Reader color presets (default, paper, quiet, gray, night), brightness overlay, page margins, justified text.
- **Command palette** (`Ctrl+K`) — fuzzy-search and open any book without leaving the reader.
- **Chapter position indicator** — `current / total` chapter count in the toolbar.

### Built-in dictionary / 内置词典

- Select any text in the reader and tap the 🔍 button to look up the word.
- Offline-first: 200-entry CC-CEDICT Chinese dictionary bundled at `public/dictionaries/`; falls back to an online search for unknown words.
- CC-BY-SA 3.0 attribution included.

### Reading wellness / 阅读节律

- **Pomodoro reminder** — notifies you to take a break after your configured interval (default 25 min).
- **Evening warm overlay** — a faint warm tint reduces blue-light exposure after 20:00; configurable in Settings.
- **Daily summary card** — closing the reader after ≥ 5 minutes shows reading time, book progress, and streak.
- All features toggleable in **Settings → 阅读节律**.

### Reading stats & goals / 阅读统计 & 目标

- **Weekly stats** — bar chart of reading time per book for the past 7 days.
- **Daily goal** — set a target minutes-per-day; a circular progress ring tracks today's progress.
- **Streak counter** — consecutive days meeting the goal, shown with a 🔥 badge.

### Manga and EPUB manga / 漫画与 EPUB 漫画

- **Lazy page decode / 逐页懒解压** — only pages near the viewport are extracted from the archive; far pages are released. Opening a 500-page CBZ shows the first screen immediately instead of waiting for the whole book, and memory tracks the viewport, not the book length.
- **Real-height virtualization / 真实高度虚拟化** — measured per-page heights feed an offset model (binary-searched), so the scrollbar and seen pages no longer jump as images load.
- **Page snapping & full-screen turns / 逐页吸附与整屏翻页** — single/double layouts snap to page tops; keyboard, tap, and swipe advance a full screenful. Gated by the snap-to-page toggle; webtoon stays continuous.
- **Cross-page spread detection / 跨页大图识别** — landscape pages are detected on decode and kept solo in double layout, so two-page artwork is never split.
- **Page seek bar with thumbnail preview / 页码跳页条 + 缩略图预览** — drag the bottom bar to jump to any page; hovering shows a lazily-decoded thumbnail of that page. A `current / total` page HUD flashes briefly on each turn.
- **Night filters / 夜间滤镜** — sepia, dim, or invert for comic & PDF pages (invert keeps coloured art roughly true via hue-rotate).
- Single-page, double-page, and webtoon layouts; left-to-right / right-to-left reading direction; double-page cover-solo for correct spread pairing.
- Fixed double-page EPUB manga: paired pages share equal height, rendering together in one spread.
- Webtoon mode removes chapter gaps and image baseline whitespace.

---

## Usage guide / 使用指南

### Import books / 导入书籍

1. Click **Import** in the toolbar, or **drag files** onto the library window.
2. Select EPUB / MOBI / AZW3 / TXT / PDF / CBZ / CBR / ZIP / RAR files.
3. Open the book from the library grid.

### Organize with collections / 收藏夹管理

1. Click the **+** icon at the bottom of the side rail to create a collection.
2. On any book tile, click the **Tag** icon to add it to one or more collections.
3. Click a collection name in the side rail to filter the shelf to that collection.

### Batch delete / 批量删除

1. Hold `Ctrl` and click book tiles to select them (highlighted border + check badge).
2. A floating bar appears — click **Delete selected** and confirm.

### Reading goal / 阅读目标

1. Open **Settings** and find **每日阅读目标**.
2. Set your target minutes per day.
3. Switch to the **Stats** tab to see today's progress ring and streak.

### Command palette / 命令面板

- Press `Ctrl+K` from anywhere in the app.
- Type to fuzzy-search books; use `↑↓` to navigate, `Enter` to open, `Esc` to close.

### Reader controls / 阅读界面操作

| Action | Shortcut / Area |
| --- | --- |
| Previous / next page | Arrow keys, PageUp/PageDown, or left/right tap zones |
| Search | `Ctrl + F` |
| Quick book switch | `Ctrl + K` |
| Close panels | `Esc` |
| Toggle shortcut help | `?` |
| Immersive mode | `I` |
| Brightness down/up | `[` / `]` |
| Open settings | Toolbar settings button |

### Z-Library 账户登录 / Z-Library login

1. 在 Settings → Online Sources 中，找到 zlibrary 书源卡片，点击**"管理"**按钮展开管理面板。
2. 点击**"🔑 登录账户"**，将弹出 Z-Library 真实登录窗口。
3. 在窗口内正常填写邮箱和密码并提交，登录成功后窗口自动关闭。
4. 管理面板将显示你的邮箱和今日下载余量（免费账户 10 次/天；Premium 无限制）。
5. 登录状态在重启 App 后保持，无需重复登录。
6. 如需切换镜像地址，在管理面板底部的输入框修改后点击**"保存"**即可。

> 游客每日可下载 5 次，登录免费账户可提升至 10 次。

### EPUB manga settings / EPUB 漫画设置

Open **Settings → 漫画布局**:

- **单页 / Single**: one page per snap point.
- **双页 / Double**: spread view; cover can stay solo so later pages pair correctly.
- **条漫 / Webtoon**: full-width continuous image flow.
- **按键翻页后自动对齐到下一页**: turn this off if keyboard page turning feels jittery.

---

## Development / 开发

### Prerequisites / 前提条件

| Tool | Version |
| --- | --- |
| Node.js | >= 20 |
| npm | >= 10 |

### Quick start / 快速开始

```bash
git clone https://github.com/steinyanaa/natsu.git
cd natsu
npm install
npm run dev
```

### Scripts / 常用命令

| Command | What it does / 作用 |
| --- | --- |
| `npm run dev` | Vite dev server + Electron with hot reload / 开发模式（热重载） |
| `npm run typecheck` | Type-check both renderer and Electron tsconfigs / 双 tsconfig 类型检查 |
| `npm run test:unit` | Run the Vitest unit suite / 运行 Vitest 单元测试 |
| `npm run verify` | Run `typecheck` and `test:unit` / 运行类型检查与单元测试 |
| `npm run build` | Build renderer + Electron main process / 构建渲染层与主进程 |
| `npm run build:ci` | Run `verify` and `build` (full CI check) / 运行完整 CI 检查与构建 |
| `npm run dist` | Build **and** package the Windows portable `.exe` / 构建并打包便携版 |

Packaged output is written to `release/`. 打包产物输出到 `release/`。

### Testing / 测试

Unit tests run on [Vitest](https://vitest.dev/) and cover the pure logic on both sides of the process boundary — back-end services (store, library, scraper DOM/custom adapters) and an IPC-registration contract test, plus front-end parsers and reader helpers (EPUB path resolution, comic spread grouping, chapter-height estimation, text decoding, reading-speed sampling).

单元测试基于 Vitest，覆盖进程两侧的纯逻辑：后端服务（store / library / 爬虫 DOM 与自定义适配器）与 IPC 注册契约测试，以及前端解析器与阅读器工具函数（EPUB 路径解析、漫画跨页分组、章节高度估算、文本解码、阅读速度采样）。

```bash
npm run test:unit
```

### CI & PR Auto-Merge / 持续集成与 PR 自动合并

The repository includes a GitHub Actions workflow at [`.github/workflows/ci.yml`](.github/workflows/ci.yml):

- **Verify (`verify`)**: Runs `npm run typecheck`, `npm run test:unit`, and `npm run build` on pushes to `master` and on `pull_request` events (`opened`, `synchronize`, `reopened`, `ready_for_review`). Draft PRs are skipped until marked ready for review.
- **Auto-merge (`auto-merge`)**: Runs after `Verify` passes on non-draft, same-repository PRs (fork PRs are verified without attempting auto-merge). It enables GitHub squash auto-merge via `gh pr merge --auto --squash` (or squash-merges directly if all merge requirements are already satisfied).

仓库内置了 GitHub Actions 工作流 [`.github/workflows/ci.yml`](.github/workflows/ci.yml)：`Verify` 在推送到 `master` 及 PR 就绪/更新时运行类型检查、单元测试与构建（自动跳过草稿 PR）；校验通过后，`Auto-merge` 会为非草稿且同仓库的 PR 启用 squash 自动合并（来自 fork 的 PR 仅执行校验，不尝试自动合并）。

#### Required GitHub repository settings / 所需的 GitHub 仓库设置

1. **Enable auto-merge & squash merging** — **Settings → General → Pull Requests**: check **Allow squash merging** and **Allow auto-merge** (optionally enable **Automatically delete head branches**).
2. **Configure branch protection / ruleset on `master`** — **Settings → Branches** (or **Settings → Rules → Rulesets**): require status checks to pass before merging and add **`Verify`** as a required status check (plus required approvals if you want auto-merge to wait for code review).
3. **Actions / `GITHUB_TOKEN` permissions** — **Settings → Actions → General → Workflow permissions**: ensure repository/organization policies allow workflows to use job-level write permissions. The workflow defaults to `contents: read` and grants `contents: write` and `pull-requests: write` only to the `auto-merge` job.

### Project structure / 项目结构

The codebase is split by domain on both sides of the Electron boundary. 主进程与渲染层均按领域拆分。

```text
natsu/
├─ electron/                  # Main process (split by domain)
│  ├─ main.ts                 # App lifecycle wiring only
│  ├─ ipc/                    # IPC channel definitions + per-domain handlers
│  │  └─ handlers/            #   library / online / preferences / covers / system / zlib
│  ├─ preload/                # contextBridge groups → flat window.readerApi
│  ├─ services/               # store / library / covers / protocol / online-import
│  │  ├─ scraper/             #   gutenberg / json / html / rss / custom adapters + dispatcher
│  │  └─ zlib/                #   Z-Library session + account
│  └─ window/                 # BrowserWindow creation + lifecycle
├─ src/                       # Renderer (React 19)
│  ├─ app/                    # Top-level hooks (useLibrary, useEpubCovers, useOnlineSearch, …)
│  ├─ bookshelf/              # Shelf grid, filters, dialogs
│  ├─ reader/                 # Reader shell, format panes, reader hooks + pure helpers
│  ├─ readers/                # EPUB / MOBI / TXT / comic parsers
│  ├─ onlineSources/          # Online source manager, presets, Z-Library panel
│  ├─ settings/               # Settings drawer + controls
│  ├─ stats/ · wellness/      # Reading stats, goals, and wellness widgets
│  ├─ components/             # Shared UI (dialogs, command palette, controls)
│  └─ types.ts                # Shared TypeScript types
├─ build/                     # App icons
├─ public/                    # Static assets (dictionaries, fonts)
└─ package.json
```

Modules follow a *split-by-domain, test-the-pure-logic* convention: stateful React components delegate to focused hooks, and side-effect-free helpers (path/MIME resolution, layout math, text decoding) live in their own files with matching `*.test.ts`.

模块遵循「按领域拆分、纯逻辑可测」的约定：有状态的 React 组件委托给聚焦的 hook，无副作用的工具函数（路径/MIME 解析、布局计算、文本解码）独立成文件并配套 `*.test.ts`。

---

## License / 许可

This project is licensed under the [MIT License](LICENSE).
