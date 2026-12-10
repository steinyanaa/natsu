import SwiftUI

/// Environment configuration carrying the active Natsu theme preset and optional cover tint.
public struct NatsuThemeConfiguration: Equatable, Sendable {
    public var preset: NatsuThemePreset
    public var coverTint: ClampedCoverTint?
    public var matchBookCover: Bool

    public init(
        preset: NatsuThemePreset = .natsumatsuri,
        coverTint: ClampedCoverTint? = nil,
        matchBookCover: Bool = false
    ) {
        self.preset = preset
        self.coverTint = coverTint
        self.matchBookCover = matchBookCover
    }

    /// Resolves `NatsuColorTokens` for the active color scheme and contrast setting.
    public func resolvedTokens(
        colorScheme: ColorScheme,
        contrast: ColorSchemeContrast
    ) -> NatsuColorTokens {
        let appearance = NatsuAppearance(colorScheme: colorScheme)
        let highContrast = contrast == .increased
        var tokens = preset.tokens(for: appearance, highContrast: highContrast)
        if matchBookCover, let coverTint {
            tokens = tokens.applyingCoverTint(coverTint)
            if highContrast {
                tokens = tokens.withIncreasedContrast()
            }
        }
        return tokens
    }
}

private struct NatsuThemeConfigurationKey: EnvironmentKey {
    static let defaultValue = NatsuThemeConfiguration()
}

public extension EnvironmentValues {
    var natsuTheme: NatsuThemeConfiguration {
        get { self[NatsuThemeConfigurationKey.self] }
        set { self[NatsuThemeConfigurationKey.self] = newValue }
    }
}

/// Container that wraps sibling Liquid Glass surfaces in `GlassEffectContainer` on macOS 26
/// and falls back transparently to a regular container on macOS 15 Sequoia.
public struct NatsuGlassContainer<Content: View>: View {
    private let spacing: CGFloat
    private let content: () -> Content

    public init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    public var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

/// View modifier applying one of the four `GlassElevationTier` surfaces with:
/// - Native `.glassEffect` on macOS 26 Tahoe
/// - `.ultraThinMaterial` / `.regularMaterial` + directional specular rim border on macOS 15 Sequoia
/// - Automatic opaque semantic fallback when `accessibilityReduceTransparency` is enabled
/// - Automatic WCAG AAA/AA contrast boost when `colorSchemeContrast == .increased`
public struct GlassSurfaceModifier: ViewModifier {
    public let tier: GlassElevationTier
    public let cornerRadius: CGFloat
    public let interactive: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.natsuTheme) private var theme

    public init(
        tier: GlassElevationTier,
        cornerRadius: CGFloat? = nil,
        interactive: Bool = false
    ) {
        self.tier = tier
        self.cornerRadius = cornerRadius ?? tier.defaultCornerRadius
        self.interactive = interactive
    }

    public func body(content: Content) -> some View {
        let isDark = colorScheme == .dark
        let highContrast = colorSchemeContrast == .increased
        let tokens = theme.resolvedTokens(colorScheme: colorScheme, contrast: colorSchemeContrast)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        let effectiveTint: RGBAColor? = {
            guard theme.matchBookCover, let cover = theme.coverTint else { return nil }
            let cappedOpacity = min(cover.tintOpacity, tier.maxTintOpacity(isDark: isDark))
            return cover.glassTintColor.withAlpha(cappedOpacity)
        }()

        if reduceTransparency {
            // Accessibility guardrail: swap every glass tier to an opaque semantic surface with a crisp hairline border.
            let opaqueFill = tier.opaqueSurfaceColor(from: tokens)
            content
                .foregroundStyle(tokens.primaryInk.swiftUIColor)
                .background(opaqueFill.swiftUIColor, in: shape)
                .overlay {
                    shape.strokeBorder(
                        (highContrast ? tokens.outline : tokens.hairlineSeparator).swiftUIColor,
                        lineWidth: highContrast ? 1.5 : 1.0
                    )
                }
                .shadow(
                    color: Color.black.opacity(tier.shadowOpacity(isDark: isDark)),
                    radius: tier.shadowRadius,
                    x: 0,
                    y: tier.shadowYOffset
                )
        } else if #available(macOS 26, *) {
            // Native macOS 26 Tahoe Liquid Glass refraction with capped cover tint.
            let baseGlass: Glass = {
                var glass = Glass.regular
                if let effectiveTint {
                    glass = glass.tint(effectiveTint.swiftUIColor)
                }
                if interactive {
                    glass = glass.interactive()
                }
                return glass
            }()

            content
                .foregroundStyle(tokens.primaryInk.swiftUIColor)
                .glassEffect(baseGlass, in: shape)
                .overlay {
                    if highContrast {
                        shape.strokeBorder(tokens.outline.swiftUIColor, lineWidth: 1.25)
                    }
                }
                .shadow(
                    color: Color.black.opacity(tier.shadowOpacity(isDark: isDark)),
                    radius: tier.shadowRadius,
                    x: 0,
                    y: tier.shadowYOffset
                )
        } else {
            // macOS 15 Sequoia fallback: native SwiftUI Material + directional specular rim border.
            let rimOpacity = tier.specularRimOpacity(isDark: isDark, highContrast: highContrast)
            let specularGradient = LinearGradient(
                colors: [
                    Color.white.opacity(rimOpacity),
                    tokens.hairlineSeparator.swiftUIColor.opacity(highContrast ? 0.95 : 0.45),
                    Color.white.opacity(rimOpacity * 0.25)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            content
                .foregroundStyle(tokens.primaryInk.swiftUIColor)
                .background {
                    ZStack {
                        shape.fill(tier.fallbackMaterial)
                        shape.fill(tokens.elevatedOverlay.withAlpha(isDark ? 0.56 : 0.42).swiftUIColor)
                        if let effectiveTint {
                            RadialGradient(
                                colors: [effectiveTint.swiftUIColor, .clear],
                                center: UnitPoint(x: 0.2, y: 0.0),
                                startRadius: 8,
                                endRadius: 240
                            )
                            .clipShape(shape)
                        }
                    }
                }
                .overlay {
                    shape.strokeBorder(specularGradient, lineWidth: highContrast ? 1.5 : 1.0)
                }
                .shadow(
                    color: Color.black.opacity(tier.shadowOpacity(isDark: isDark)),
                    radius: tier.shadowRadius,
                    x: 0,
                    y: tier.shadowYOffset
                )
        }
    }
}

public extension View {
    /// Applies a Natsu Liquid Glass elevation tier to this view.
    func natsuGlass(
        _ tier: GlassElevationTier,
        cornerRadius: CGFloat? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(GlassSurfaceModifier(tier: tier, cornerRadius: cornerRadius, interactive: interactive))
    }

    /// Injects a `NatsuThemeConfiguration` into the SwiftUI environment.
    func natsuTheme(_ configuration: NatsuThemeConfiguration) -> some View {
        environment(\.natsuTheme, configuration)
    }
}
