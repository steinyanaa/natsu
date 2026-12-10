import SwiftUI

/// Showcase view demonstrating Natsu's tiered Liquid Glass chrome matching the approved
/// Stitch reader mockup (floating toolbar, detached TOC sheet, Appearance popover with
/// Match Book Cover enabled, and bottom progress scrubber over serif prose).
public struct NatsuReaderGlassShowcase: View {
    private let configuration: NatsuThemeConfiguration

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    public init(configuration: NatsuThemeConfiguration = .init(
        preset: .natsumatsuri,
        coverTint: CoverTintExtractor.clampCoverTint(RGBAColor(hex: "#E59A46"), appearance: .dark),
        matchBookCover: true
    )) {
        self.configuration = configuration
    }

    public var body: some View {
        let tokens = configuration.resolvedTokens(colorScheme: colorScheme, contrast: contrast)

        ZStack {
            tokens.canvasBackground.swiftUIColor
                .ignoresSafeArea()

            // Center reading column
            VStack(alignment: .leading, spacing: 18) {
                Text("CHAPTER 4")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tokens.accent.swiftUIColor)
                Text("High Towers and Deep Wells")
                    .font(.system(size: 30, weight: .semibold, design: .serif))
                    .foregroundStyle(tokens.primaryInk.swiftUIColor)
                Text("The afternoon light had begun to slant across the veranda, casting long, quiet shadows from the pine branches onto the tatami. In the stillness, the only sound was the distant, rhythmic creak of a bicycle passing along the narrow lane beyond the garden wall.")
                    .font(.system(size: 18, design: .serif))
                    .lineSpacing(8)
                    .foregroundStyle(tokens.primaryInk.swiftUIColor)
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(.top, 40)

            // Layered Liquid Glass Chrome inside NatsuGlassContainer
            NatsuGlassContainer(spacing: 16) {
                VStack {
                    // Tier 2: Floating top toolbar capsule
                    NatsuReaderToolbarCapsule {
                        Image(systemName: "arrow.left")
                        Image(systemName: "book.pages")
                            .foregroundStyle(tokens.accent.swiftUIColor)
                        Image(systemName: "magnifyingglass")
                    } center: {
                        HStack(spacing: 6) {
                            Text("The Wind-Up Bird Chronicle")
                                .font(.headline)
                            Text("·")
                                .foregroundStyle(tokens.mutedInk.swiftUIColor)
                            Text("Chapter 4 · 38%")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(tokens.mutedInk.swiftUIColor)
                        }
                    } trailing: {
                        Image(systemName: "bookmark")
                        Image(systemName: "textformat.size")
                            .foregroundStyle(tokens.accent.swiftUIColor)
                        Image(systemName: "viewfinder")
                    }
                    .frame(maxWidth: 720)

                    Spacer()

                    HStack(alignment: .top) {
                        // Tier 3: Detached Table of Contents sheet
                        NatsuInspectorSheet {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Natsu").font(.headline)
                                    Text("Table of Contents")
                                        .font(.caption)
                                        .foregroundStyle(tokens.mutedInk.swiftUIColor)
                                }
                                Spacer()
                                Text("12 Chapters")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(tokens.accent.swiftUIColor)
                            }
                            Divider()
                            Text("Chapter 4: High Towers and Deep Wells")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(tokens.accent.swiftUIColor)
                        }
                        .frame(width: 240)

                        Spacer()

                        // Tier 3: Appearance settings popover
                        NatsuInspectorSheet {
                            Text("Theme")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(tokens.mutedInk.swiftUIColor)
                            HStack(spacing: 10) {
                                ForEach(NatsuThemePreset.allCases) { preset in
                                    Circle()
                                        .fill(preset.seedColor.swiftUIColor)
                                        .frame(width: 24, height: 24)
                                }
                            }
                            Toggle("Match Book Cover", isOn: .constant(configuration.matchBookCover))
                                .font(.subheadline)
                                .tint(tokens.accent.swiftUIColor)
                        }
                        .frame(width: 240)
                    }

                    Spacer()

                    // Tier 2: Floating bottom progress scrubber
                    NatsuFloatingCapsuleBar {
                        Text("p. 88")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(tokens.mutedInk.swiftUIColor)
                        Capsule()
                            .fill(tokens.accent.swiftUIColor)
                            .frame(width: 180, height: 4)
                        Text("38% · 4h 12m left")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(tokens.accent.swiftUIColor)
                    }
                }
                .padding(20)
            }
        }
        .natsuTheme(configuration)
    }
}

#Preview("Dark — Natsumatsuri + Cover Tint") {
    NatsuReaderGlassShowcase()
        .frame(width: 1180, height: 760)
        .preferredColorScheme(.dark)
}

#Preview("Light — Ramune") {
    NatsuReaderGlassShowcase(
        configuration: NatsuThemeConfiguration(preset: .ramune, coverTint: nil, matchBookCover: false)
    )
    .frame(width: 1180, height: 760)
    .preferredColorScheme(.light)
}

#Preview("Reduce Transparency — Dark Modal & Inspector") {
    NatsuReaderGlassShowcase()
        .frame(width: 1180, height: 760)
        .preferredColorScheme(.dark)
        .environment(\.accessibilityReduceTransparency, true)
}

#Preview("Increase Contrast — Dark & Light") {
    NatsuReaderGlassShowcase(
        configuration: NatsuThemeConfiguration(preset: .googleNight, coverTint: nil, matchBookCover: false)
    )
    .frame(width: 1180, height: 760)
    .preferredColorScheme(.dark)
    .environment(\.colorSchemeContrast, .increased)
}
