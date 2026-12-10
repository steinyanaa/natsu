import AppKit
import SwiftUI
import UniformTypeIdentifiers
import NatsuMacCore

/// Native tabbed macOS Settings scene (`Cmd+,`), replacing the 753-line slide-over drawer.
/// Organized into 7 native tabs: Appearance, Reading, Typography, Manga & PDF,
/// Online Sources, Wellness, and Data.
struct SettingsSceneView: View {
    @Bindable var store: NatsuStore

    @State private var draftSourceName: String = ""
    @State private var draftSourceKind: OnlineSourceKind = .url
    @State private var draftSourceValue: String = ""
    @State private var dataStatusMessage: String?

    var body: some View {
        TabView {
            appearanceTab
                .tabItem {
                    Label("Appearance", systemImage: "paintbrush")
                }

            readingTab
                .tabItem {
                    Label("Reading", systemImage: "book")
                }

            typographyTab
                .tabItem {
                    Label("Typography", systemImage: "textformat")
                }

            mangaAndPDFTab
                .tabItem {
                    Label("Manga & PDF", systemImage: "photo.on.rectangle.angled")
                }

            onlineSourcesTab
                .tabItem {
                    Label("Online Sources", systemImage: "globe")
                }

            wellnessTab
                .tabItem {
                    Label("Wellness", systemImage: "heart.text.square")
                }

            dataTab
                .tabItem {
                    Label("Data", systemImage: "externaldrive")
                }
        }
        .frame(width: 640, height: 480)
    }

    // MARK: - 1. Appearance

    private var appearanceTab: some View {
        Form {
            Section("Window & Theme") {
                Picker("Appearance", selection: $store.preferences.themeMode) {
                    ForEach(ThemeMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Color Source", selection: $store.preferences.themeSource) {
                    ForEach(ThemeSource.allCases) { source in
                        Text(source.displayName).tag(source)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Theme Preset", selection: $store.preferences.theme) {
                    ForEach(ThemeName.allCases) { theme in
                        Text(theme.displayName).tag(theme)
                    }
                }

                Toggle("Tint Reader Accent from Book Cover", isOn: $store.preferences.coverTheme)
            }

            Section("Reader Paper & Brightness") {
                Picker("Paper Preset", selection: $store.preferences.readerColorPreset) {
                    ForEach(ReaderColorPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .pickerStyle(.segmented)

                HStack {
                    Text("Reading Brightness")
                    Slider(value: $store.preferences.brightness, in: 0.4...1.0, step: 0.05)
                    Text("\(Int((store.preferences.brightness * 100).rounded()))%")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
            }

            Section("Language & Motion") {
                Picker("Language", selection: $store.preferences.language) {
                    ForEach(LanguageCode.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }

                Picker("Motion", selection: $store.preferences.motion) {
                    ForEach(MotionMode.allCases) { motion in
                        Text(motion.displayName).tag(motion)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: store.preferences.motion) { _, newValue in
                    store.preferences.reduceMotion = (newValue == .reduced)
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 2. Reading

    private var readingTab: some View {
        Form {
            Section("Page Turning") {
                Picker("Reader Mode", selection: $store.preferences.readerMode) {
                    ForEach(ReaderMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Page-Turn Animation", selection: $store.preferences.pageTurnStyle) {
                    ForEach(PageTurnStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }

                Picker("Page-Turn Distance", selection: $store.preferences.pageTurnDistance) {
                    ForEach(ReaderPageTurnDistance.allCases) { distance in
                        Text(distance.displayName).tag(distance)
                    }
                }

                Toggle("Tap Zones to Turn Pages", isOn: $store.preferences.tapToTurn)
                Toggle("Built-in Dictionary Lookup", isOn: $store.preferences.dictionaryEnabled)
            }

            Section("Toolbar & Auto-Scroll") {
                Toggle("Start in Immersive Mode", isOn: $store.preferences.immersive)

                HStack {
                    Text("Toolbar Auto-Hide Delay")
                    Slider(
                        value: Binding(
                            get: { Double(store.preferences.readerChromeDelayMs) },
                            set: { store.preferences.readerChromeDelayMs = Int($0) }
                        ),
                        in: 1200...6000,
                        step: 200
                    )
                    Text("\(store.preferences.readerChromeDelayMs) ms")
                        .monospacedDigit()
                        .frame(width: 64, alignment: .trailing)
                }

                HStack {
                    Text("Auto-Scroll Speed")
                    Slider(value: $store.preferences.autoScrollSpeed, in: 10...200, step: 10)
                    Text("\(Int(store.preferences.autoScrollSpeed)) px/s")
                        .monospacedDigit()
                        .frame(width: 64, alignment: .trailing)
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 3. Typography

    private var typographyTab: some View {
        Form {
            Section("Font") {
                Picker("Font Family", selection: $store.preferences.fontFamily) {
                    ForEach(ReaderFontFamily.allCases) { font in
                        Text(font.displayName).tag(font)
                    }
                }

                if store.preferences.fontFamily == .custom {
                    TextField("Custom Font Stack", text: $store.preferences.customFontStack, prompt: Text("Yu Mincho, Literata, Songti SC"))
                }

                HStack {
                    Text("Font Size")
                    Slider(value: $store.preferences.fontSize, in: 14...28, step: 1)
                    Text("\(Int(store.preferences.fontSize)) pt")
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                }

                HStack {
                    Text("Line Height")
                    Slider(value: $store.preferences.lineHeight, in: 1.35...2.2, step: 0.05)
                    Text(String(format: "%.2f", store.preferences.lineHeight))
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                }

                HStack {
                    Text("Column Width")
                    Slider(value: $store.preferences.columnWidth, in: 560...980, step: 20)
                    Text("\(Int(store.preferences.columnWidth)) px")
                        .monospacedDigit()
                        .frame(width: 56, alignment: .trailing)
                }
            }

            Section("Layout & Refinement") {
                Picker("Page Margins", selection: $store.preferences.pageMargin) {
                    ForEach(PageMargin.allCases) { margin in
                        Text(margin.displayName).tag(margin)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("Justified Text", isOn: $store.preferences.justify)
                Toggle("Automatic Hyphenation", isOn: $store.preferences.hyphenate)
                Toggle("Drop-Cap Chapter Openings", isOn: $store.preferences.dropCap)
                Toggle("Center-Paragraph Reading Focus", isOn: $store.preferences.readingFocus)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 4. Manga & PDF

    private var mangaAndPDFTab: some View {
        Form {
            Section("Layout & Direction") {
                Picker("Comic Layout", selection: $store.preferences.comicLayout) {
                    ForEach(ComicLayout.allCases) { layout in
                        Text(layout.displayName).tag(layout)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Reading Direction", selection: $store.preferences.readingDirection) {
                    ForEach(ReadingDirection.allCases) { dir in
                        Text(dir.displayName).tag(dir)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Comic / PDF Fit", selection: $store.preferences.comicFit) {
                    ForEach(ComicFitMode.allCases) { fit in
                        Text(fit.displayName).tag(fit)
                    }
                }

                Toggle("Keep Cover Solo in Double-Page Spread", isOn: $store.preferences.comicCoverSolo)
                Toggle("Snap to Page Top on Key Turn", isOn: $store.preferences.mangaSnapToPage)
            }

            Section("Performance & Night Filter") {
                Picker("Preload Intensity", selection: $store.preferences.preloadIntensity) {
                    ForEach(ReaderPreloadIntensity.allCases) { intensity in
                        Text(intensity.displayName).tag(intensity)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Comic / PDF Night Filter", selection: $store.preferences.comicNightFilter) {
                    ForEach(ComicNightFilter.allCases) { filter in
                        Text(filter.displayName).tag(filter)
                    }
                }
                .pickerStyle(.segmented)

                HStack {
                    Text("Manual Image Scale")
                    Slider(value: $store.preferences.imageScale, in: 50...140, step: 2)
                        .disabled(store.preferences.imageMode == .fitScreen)
                    Text("\(Int(store.preferences.imageScale))%")
                        .monospacedDigit()
                        .frame(width: 48, alignment: .trailing)
                }

                Toggle("Fit Images to Screen", isOn: Binding(
                    get: { store.preferences.imageMode == .fitScreen },
                    set: { store.preferences.imageMode = $0 ? .fitScreen : .manual }
                ))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 5. Online Sources

    private var onlineSourcesTab: some View {
        Form {
            Section("Configured Sources") {
                ForEach($store.preferences.onlineSources) { $source in
                    HStack {
                        Toggle(isOn: $source.enabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(source.name)
                                    .fontWeight(.medium)
                                Text(source.value)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        Text(source.kind.displayName)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if source.kind != .gutenberg {
                            Button(role: .destructive) {
                                store.preferences.onlineSources.removeAll { $0.id == source.id }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }

            Section("Add Custom Source") {
                TextField("Source Name", text: $draftSourceName, prompt: Text("My Book Feed"))
                Picker("Adapter Kind", selection: $draftSourceKind) {
                    ForEach(OnlineSourceKind.allCases.filter { $0 != .gutenberg }) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                TextField("Endpoint URL or JSON Config", text: $draftSourceValue, prompt: Text("https://example.com/search?q={query}"))
                Button("Add Source") {
                    let trimmedValue = draftSourceValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedValue.isEmpty else { return }
                    let name = draftSourceName.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.preferences.onlineSources.append(
                        OnlineSource(
                            name: name.isEmpty ? "Custom Source" : name,
                            enabled: true,
                            kind: draftSourceKind,
                            value: trimmedValue
                        )
                    )
                    draftSourceName = ""
                    draftSourceValue = ""
                }
                .disabled(draftSourceValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 6. Wellness

    private var wellnessTab: some View {
        Form {
            Section("Daily Reading Goal") {
                Stepper(
                    value: $store.preferences.dailyGoalMinutes,
                    in: 5...480,
                    step: 5
                ) {
                    HStack {
                        Text("Daily Target")
                        Spacer()
                        Text("\(store.preferences.dailyGoalMinutes) minutes / day")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }

            Section("Reading Rhythm") {
                Toggle("Pomodoro Break Reminder", isOn: $store.preferences.wellness.pomodoroEnabled)

                if store.preferences.wellness.pomodoroEnabled {
                    Stepper(
                        value: $store.preferences.wellness.pomodoroMinutes,
                        in: 5...120,
                        step: 5
                    ) {
                        HStack {
                            Text("Reminder Interval")
                            Spacer()
                            Text("\(store.preferences.wellness.pomodoroMinutes) minutes")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }

                Toggle("Evening Warm Comfort Overlay", isOn: $store.preferences.wellness.eveningModeEnabled)

                if store.preferences.wellness.eveningModeEnabled {
                    HStack {
                        Text("Schedule")
                        Spacer()
                        TextField("Start", text: $store.preferences.wellness.eveningModeStart)
                            .frame(width: 72)
                        Text("to")
                            .foregroundStyle(.secondary)
                        TextField("End", text: $store.preferences.wellness.eveningModeEnd)
                            .frame(width: 72)
                    }
                }

                Toggle("Show Daily Summary Card on Close", isOn: $store.preferences.wellness.showDailySummary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - 7. Data

    private var dataTab: some View {
        Form {
            Section("Backup & Restore") {
                Text("Export all bookmarks, highlights, collections, preferences, and reading sessions as JSON. Importing merges records by book hash without modifying local file paths.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    Button("Export Backup JSON…") {
                        exportBackup()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(NatsuThemeTokens.brandBlue)

                    Button("Import Backup JSON…") {
                        importBackup()
                    }
                }

                if let dataStatusMessage {
                    Text(dataStatusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Reset") {
                Button("Restore Default Preferences", role: .destructive) {
                    store.preferences = ReaderPreferences()
                    dataStatusMessage = "Preferences restored to defaults."
                }
            }
        }
        .formStyle(.grouped)
    }

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "natsu-backup.json"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try store.exportBackupJSON()
                try data.write(to: url, options: .atomic)
                dataStatusMessage = "Exported backup to \(url.lastPathComponent)."
            } catch {
                dataStatusMessage = "Export failed: \(error.localizedDescription)"
            }
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                try store.importBackupJSON(data)
                dataStatusMessage = "Merged backup from \(url.lastPathComponent)."
            } catch {
                dataStatusMessage = "Import failed: \(error.localizedDescription)"
            }
        }
    }
}
