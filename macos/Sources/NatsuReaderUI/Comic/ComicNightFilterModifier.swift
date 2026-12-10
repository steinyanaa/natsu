import NatsuCore
import SwiftUI

/// Applies manga night-reading color filters matching `src/styles/reader.css:L1531-L1545`:
/// - `off`: unmodified page image
/// - `sepia`: warm sepia tone (`sepia(0.4) brightness(0.88) contrast(0.96)`)
/// - `dim`: reduced luminance (`brightness(0.72) contrast(0.94)`)
/// - `invert`: color inversion with 180-degree hue rotation (`invert(1) hue-rotate(180deg) brightness(0.95)`)
public struct ComicNightFilterModifier: ViewModifier {
    public let filter: ComicNightFilter

    public init(filter: ComicNightFilter) {
        self.filter = filter
    }

    @ViewBuilder
    public func body(content: Content) -> some View {
        switch filter {
        case .off:
            content
        case .sepia:
            content
                .saturation(0.60)
                .colorMultiply(Color(red: 1.0, green: 0.94, blue: 0.84))
                .brightness(-0.12)
                .contrast(0.96)
        case .dim:
            content
                .brightness(-0.28)
                .contrast(0.94)
        case .invert:
            content
                .colorInvert()
                .hueRotation(.degrees(180))
                .brightness(-0.05)
        }
    }
}

public extension View {
    func comicNightFilter(_ filter: ComicNightFilter) -> some View {
        modifier(ComicNightFilterModifier(filter: filter))
    }
}
