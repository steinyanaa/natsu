import NatsuCore
import SwiftUI

/// Applies macOS 26 Liquid Glass (`.glassEffect()`) when available, falling back cleanly
/// to `.ultraThinMaterial` with a subtle specular highlight border on macOS 14–15.
public struct LiquidGlassSurfaceModifier: ViewModifier {
    public let cornerRadius: CGFloat

    public init(cornerRadius: CGFloat = 16) {
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            fallbackGlass(content)
        }
        #else
        fallbackGlass(content)
        #endif
    }

    private func fallbackGlass(_ content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }
}

public extension View {
    func liquidGlassSurface(cornerRadius: CGFloat = 16) -> some View {
        modifier(LiquidGlassSurfaceModifier(cornerRadius: cornerRadius))
    }
}

/// Liquid Glass hover popover for EPUB footnotes, even when targets live in unmounted chapters.
public struct NoteHoverPopoverView: View {
    public let overlay: NoteOverlay
    public let onDismiss: () -> Void
    public let onPin: () -> Void

    public init(overlay: NoteOverlay, onDismiss: @escaping () -> Void, onPin: @escaping () -> Void) {
        self.overlay = overlay
        self.onDismiss = onDismiss
        self.onPin = onPin
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Footnote")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(action: onPin) {
                    Image(systemName: "pin")
                }
                .buttonStyle(.borderless)
                .help("Pin footnote")

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help("Close footnote")
            }

            if let html = overlay.html {
                Text(EpubSanitizer.stripTags(html).trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.callout)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(14)
        .frame(maxWidth: 380, alignment: .leading)
        .liquidGlassSurface(cornerRadius: 14)
    }
}

/// Liquid Glass pinned footnote drawer displaying user-pinned notes alongside the reader.
public struct PinnedNotesDrawerView: View {
    public let notes: [PinnedNote]
    public let onRemove: (String) -> Void
    public let onJumpToTarget: (String) -> Void

    public init(
        notes: [PinnedNote],
        onRemove: @escaping (String) -> Void,
        onJumpToTarget: @escaping (String) -> Void
    ) {
        self.notes = notes
        self.onRemove = onRemove
        self.onJumpToTarget = onJumpToTarget
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Pinned Notes (\(notes.count))", systemImage: "pin.fill")
                    .font(.headline)
                Spacer()
            }

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(notes) { note in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Button(note.label) {
                                    onJumpToTarget(note.targetId)
                                }
                                .buttonStyle(.link)
                                .font(.subheadline.weight(.semibold))

                                Spacer()

                                Button {
                                    onRemove(note.targetId)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.borderless)
                            }

                            if let html = note.html {
                                Text(EpubSanitizer.stripTags(html).trimmingCharacters(in: .whitespacesAndNewlines))
                                    .font(.callout)
                                    .textSelection(.enabled)
                            } else {
                                Text("Loading note...")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(10)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 300)
        .liquidGlassSurface(cornerRadius: 16)
    }
}

/// Floating Liquid Glass reader toolbar supporting typography, manga EPUB spreads, and PDF fit modes.
public struct ReaderLiquidGlassToolbar: View {
    public let title: String
    public let format: BookFormat
    public let isMangaEpub: Bool
    @Binding public var preferences: ReaderPreferences
    @Binding public var pdfManualScale: Double
    @Binding public var comicManualScale: Double
    @Binding public var showToc: Bool
    public let progressLabel: String

    public init(
        title: String,
        format: BookFormat,
        isMangaEpub: Bool,
        preferences: Binding<ReaderPreferences>,
        pdfManualScale: Binding<Double>,
        comicManualScale: Binding<Double> = .constant(1.0),
        showToc: Binding<Bool>,
        progressLabel: String
    ) {
        self.title = title
        self.format = format
        self.isMangaEpub = isMangaEpub
        self._preferences = preferences
        self._pdfManualScale = pdfManualScale
        self._comicManualScale = comicManualScale
        self._showToc = showToc
        self.progressLabel = progressLabel
    }

    public var body: some View {
        HStack(spacing: 12) {
            if format != .pdf && format.category != .comic {
                Button {
                    showToc.toggle()
                } label: {
                    Image(systemName: "list.bullet")
                }
                .buttonStyle(.borderless)
                .help("Table of Contents")
            }

            Text(title)
                .font(.headline)
                .lineLimit(1)

            Spacer()

            if format.category == .comic {
                comicArchiveControls
            } else if format == .pdf {
                pdfControls
            } else if isMangaEpub {
                mangaEpubControls
            } else {
                textControls
            }

            Text(progressLabel)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .liquidGlassSurface(cornerRadius: 16)
    }

    private var textControls: some View {
        HStack(spacing: 10) {
            Picker("Mode", selection: $preferences.readerMode) {
                Text("Scroll").tag(ReaderMode.scroll)
                Text("Paged").tag(ReaderMode.paged)
            }
            .pickerStyle(.segmented)
            .frame(width: 130)

            Button {
                preferences.fontSize = max(12, preferences.fontSize - 1)
            } label: {
                Text("A-")
            }
            .buttonStyle(.borderless)

            Button {
                preferences.fontSize = min(36, preferences.fontSize + 1)
            } label: {
                Text("A+")
            }
            .buttonStyle(.borderless)
        }
    }

    private var mangaEpubControls: some View {
        HStack(spacing: 10) {
            Picker("Layout", selection: $preferences.comicLayout) {
                Text("Single").tag(ComicLayout.single)
                Text("Double").tag(ComicLayout.double)
                Text("Webtoon").tag(ComicLayout.webtoon)
            }
            .pickerStyle(.segmented)
            .frame(width: 190)

            Toggle("Cover Solo", isOn: $preferences.comicCoverSolo)
                .toggleStyle(.checkbox)

            Toggle("Snap", isOn: $preferences.mangaSnapToPage)
                .toggleStyle(.checkbox)

            Picker("Dir", selection: $preferences.readingDirection) {
                Text("LTR").tag(ReadingDirection.ltr)
                Text("RTL").tag(ReadingDirection.rtl)
            }
            .pickerStyle(.segmented)
            .frame(width: 90)
        }
    }

    private var comicArchiveControls: some View {
        HStack(spacing: 10) {
            Picker("Layout", selection: $preferences.comicLayout) {
                Text("Single").tag(ComicLayout.single)
                Text("Double").tag(ComicLayout.double)
                Text("Webtoon").tag(ComicLayout.webtoon)
            }
            .pickerStyle(.segmented)
            .frame(width: 185)

            Picker("Fit", selection: $preferences.comicFit) {
                Text("Width").tag(ComicFitMode.width)
                Text("Height").tag(ComicFitMode.height)
                Text("Page").tag(ComicFitMode.page)
                Text("100%").tag(ComicFitMode.original)
                Text("Manual").tag(ComicFitMode.manual)
            }
            .pickerStyle(.segmented)
            .frame(width: 260)

            if preferences.comicFit == .manual {
                Button {
                    comicManualScale = ComicFitCalculator.clampManualScale(
                        comicManualScale - ComicFitCalculator.manualScaleStep
                    )
                } label: {
                    Image(systemName: "minus.magnifyingglass")
                }
                .buttonStyle(.borderless)

                Text("\(Int(round(comicManualScale * 100)))%")
                    .font(.caption.monospacedDigit())

                Button {
                    comicManualScale = ComicFitCalculator.clampManualScale(
                        comicManualScale + ComicFitCalculator.manualScaleStep
                    )
                } label: {
                    Image(systemName: "plus.magnifyingglass")
                }
                .buttonStyle(.borderless)
            }

            Picker("Dir", selection: $preferences.readingDirection) {
                Text("LTR").tag(ReadingDirection.ltr)
                Text("RTL").tag(ReadingDirection.rtl)
            }
            .pickerStyle(.segmented)
            .frame(width: 84)

            Picker("Filter", selection: $preferences.comicNightFilter) {
                Text("Off").tag(ComicNightFilter.off)
                Text("Sepia").tag(ComicNightFilter.sepia)
                Text("Dim").tag(ComicNightFilter.dim)
                Text("Invert").tag(ComicNightFilter.invert)
            }
            .pickerStyle(.menu)
            .frame(width: 86)

            if preferences.comicLayout == .double {
                Toggle("Cover Solo", isOn: $preferences.comicCoverSolo)
                    .toggleStyle(.checkbox)
            }

            if preferences.comicLayout != .webtoon && preferences.comicFit != .manual {
                Toggle("Snap", isOn: $preferences.mangaSnapToPage)
                    .toggleStyle(.checkbox)
            }
        }
    }

    private var pdfControls: some View {
        HStack(spacing: 10) {
            Picker("Fit", selection: $preferences.comicFit) {
                Text("Width").tag(ComicFitMode.width)
                Text("Height").tag(ComicFitMode.height)
                Text("Page").tag(ComicFitMode.page)
                Text("100%").tag(ComicFitMode.original)
                Text("Manual").tag(ComicFitMode.manual)
            }
            .pickerStyle(.segmented)
            .frame(width: 280)

            if preferences.comicFit == .manual {
                Button {
                    pdfManualScale = max(PdfFitCalculator.manualScaleMin, pdfManualScale - 0.1)
                } label: {
                    Image(systemName: "minus.magnifyingglass")
                }
                .buttonStyle(.borderless)

                Text("\(Int(round(pdfManualScale * 100)))%")
                    .font(.caption.monospacedDigit())

                Button {
                    pdfManualScale = min(PdfFitCalculator.manualScaleMax, pdfManualScale + 0.1)
                } label: {
                    Image(systemName: "plus.magnifyingglass")
                }
                .buttonStyle(.borderless)
            }
        }
    }
}
