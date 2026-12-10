# Natsu for macOS (SwiftUI Multi-Window Scene Shell)

Native macOS SwiftUI client for **Natsu**, built with adaptive Liquid Glass surfaces, multi-window reading with automatic macOS window tabbing, a complete native macOS menu bar, tabbed `Settings` (`⌘,`), single-source-of-truth shortcut routing, Finder `open-file` integration, and a floating `⌘K` Quick Open Command Palette.

## Architecture

- **`NatsuApp`** (`Sources/NatsuMac/NatsuApp.swift`): Multi-scene SwiftUI `App` defining:
  - Primary Library `WindowGroup("Natsu", id: SceneID.library)`
  - Data-driven Reader `WindowGroup("Reader", for: BookRecord.ID.self)`
  - Native `Settings` scene (`⌘,`)
  - `NatsuAppDelegate` (`applicationShouldTerminateAfterLastWindowClosed -> false`, `NSWindow.allowsAutomaticWindowTabbing = true`, and Finder `application(_:open:)`)
- **`NatsuStore` & `WindowFocusCoordinator`** (`Sources/NatsuMacCore/Store/NatsuStore.swift`): Shared `@Observable` store synchronizing books, reading progress, bookmarks, highlights, collections, stats, and preferences across all open windows. Focusing an already-open `BookRecord.ID` brings its existing `NSWindow` / tab to front instead of creating duplicates.
- **`LibraryWindowView`** (`Sources/NatsuMac/Library/LibraryWindowView.swift`): `NavigationSplitView` with Liquid Glass sidebar (`Library`, `Recent`, `Stats`, `Collections`, `+ New Collection`), unified macOS toolbar (format filters, `.searchable`, sort menu, grid/list toggle, `Online`, `Import`), Continue Reading banner, and drag-and-drop import.
- **`ReaderWindowView`** (`Sources/NatsuMac/Reader/ReaderWindowView.swift`): Independent Reader window with native macOS toolbar (automatically clearing traffic lights), immersive mode auto-hide (`.toolbarVisibility`), collapsible `.inspector` (`Contents`, `Bookmarks`, `Notes`), in-book search (`⌘F`), and `ReaderEngineProtocol` integration.
- **`SettingsSceneView`** (`Sources/NatsuMac/Settings/SettingsSceneView.swift`): Native 7-tab `Settings` window (`Appearance`, `Reading`, `Typography`, `Manga & PDF`, `Online Sources`, `Wellness`, `Data`).
- **`NatsuCommands` & `ShortcutRouter`**: Complete macOS menu bar (`Natsu`, `File`, `Edit`, `View`, `Reader`, `Bookmarks`, `Window`, `Help`) wired through `@FocusedValue` and a single-source-of-truth `ShortcutRouter` with localized macOS symbol shortcuts (`⌘`, `⇧`, `⌥`).
- **`CommandPaletteView`** (`Sources/NatsuMac/Overlays/CommandPaletteView.swift`): Floating Liquid Glass `⌘K` Quick Open palette accessible from both Library and Reader windows.

## Building & Testing on macOS

Requires macOS 15+ and Xcode 16+ (adopts native `.glassEffect` Liquid Glass automatically on macOS 26+ SDKs with adaptive material fallback on macOS 15).

```bash
cd macos
swift test
swift run NatsuMac
```
