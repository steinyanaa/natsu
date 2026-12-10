import SwiftUI
import NatsuMacCore

/// Design tokens aligned with the approved Stitch macOS Liquid Glass mockup,
/// adapting automatically between Light and Dark appearances.
public enum NatsuThemeTokens {
    public static let brandBlue = Color(red: 0.0, green: 0.345, blue: 0.737) // #0058BC
    public static let warmPaperLight = Color(red: 0.965, green: 0.953, blue: 0.922) // warm cream
    public static let warmPaperDark = Color(red: 0.145, green: 0.141, blue: 0.133)

    public static func readerPageBackground(
        preset: ReaderColorPreset,
        colorScheme: ColorScheme
    ) -> Color {
        switch preset {
        case .default:
            return colorScheme == .dark ? Color(red: 0.11, green: 0.12, blue: 0.14) : Color(red: 0.973, green: 0.976, blue: 1.0)
        case .paper:
            return colorScheme == .dark ? warmPaperDark : Color(red: 0.984, green: 0.941, blue: 0.851) // #FBF0D9
        case .quiet:
            return colorScheme == .dark ? Color(red: 0.14, green: 0.14, blue: 0.14) : Color(red: 0.969, green: 0.957, blue: 0.933) // #F7F4EE
        case .gray:
            return Color(red: 0.169, green: 0.169, blue: 0.169) // #2B2B2B
        case .night:
            return Color.black
        }
    }

    public static func readerPageForeground(
        preset: ReaderColorPreset,
        colorScheme: ColorScheme
    ) -> Color {
        switch preset {
        case .gray, .night:
            return Color(white: 0.91)
        case .default, .paper, .quiet:
            return colorScheme == .dark ? Color(white: 0.92) : Color(red: 0.11, green: 0.11, blue: 0.09)
        }
    }

    public static func readerSecondaryForeground(
        preset: ReaderColorPreset,
        colorScheme: ColorScheme
    ) -> Color {
        switch preset {
        case .gray, .night:
            return Color(white: 0.65)
        case .default, .paper, .quiet:
            return colorScheme == .dark ? Color(white: 0.68) : Color(red: 0.40, green: 0.39, blue: 0.36)
        }
    }

    public static func coverGradient(seed: Int) -> LinearGradient {
        let palettes: [(Color, Color)] = [
            (Color(red: 0.11, green: 0.27, blue: 0.24), Color(red: 0.82, green: 0.87, blue: 0.82)),
            (Color(red: 0.32, green: 0.65, blue: 0.45), Color(red: 0.84, green: 0.94, blue: 0.98)),
            (Color(red: 0.16, green: 0.33, blue: 0.54), Color(red: 0.86, green: 0.83, blue: 0.77)),
            (Color(red: 0.78, green: 0.54, blue: 0.23), Color(red: 0.95, green: 0.88, blue: 0.72)),
            (Color(red: 0.24, green: 0.38, blue: 0.32), Color(red: 0.84, green: 0.88, blue: 0.84)),
            (Color(red: 0.22, green: 0.48, blue: 0.68), Color(red: 0.94, green: 0.80, blue: 0.60))
        ]
        let pair = palettes[abs(seed) % palettes.count]
        return LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    public static func preferredColorScheme(for mode: ThemeMode) -> ColorScheme? {
        switch mode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Applies adaptive macOS Liquid Glass styling: uses native `.glassEffect` on macOS 26+
/// and falls back gracefully to translucent vibrancy material + specular border on macOS 15.
public struct LiquidGlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat
    let elevated: Bool

    public init(cornerRadius: CGFloat = 14, elevated: Bool = false) {
        self.cornerRadius = cornerRadius
        self.elevated = elevated
    }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular, in: shape)
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.35 : (elevated ? 0.16 : 0.08)),
                    radius: elevated ? 26 : 12,
                    y: elevated ? 14 : 6
                )
        } else {
            fallbackSurface(content: content, shape: shape)
        }
        #else
        fallbackSurface(content: content, shape: shape)
        #endif
    }

    @ViewBuilder
    private func fallbackSurface(content: Content, shape: RoundedRectangle) -> some View {
        content
            .background(elevated ? .regularMaterial : .ultraThinMaterial, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.22 : 0.78),
                            Color.white.opacity(colorScheme == .dark ? 0.06 : 0.25)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.4 : (elevated ? 0.20 : 0.08)),
                radius: elevated ? 28 : 10,
                y: elevated ? 14 : 4
            )
    }
}

public extension View {
    func liquidGlassSurface(cornerRadius: CGFloat = 14, elevated: Bool = false) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, elevated: elevated))
    }
}
