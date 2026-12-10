import SwiftUI

/// Tier 1 (`navigationChrome`): Persistent navigation sidebar / side rail.
public struct NatsuNavigationSidebar<Content: View>: View {
    private let content: () -> Content

    public init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    public var body: some View {
        VStack(spacing: 10) {
            content()
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 10)
        .natsuGlass(.navigationChrome, cornerRadius: 0)
    }
}

/// Tier 2 (`floatingToolbar`): Floating reader toolbar capsule matching the Stitch dark-mode reader mockup.
public struct NatsuReaderToolbarCapsule<Leading: View, Center: View, Trailing: View>: View {
    private let leading: () -> Leading
    private let center: () -> Center
    private let trailing: () -> Trailing

    public init(
        @ViewBuilder leading: @escaping () -> Leading,
        @ViewBuilder center: @escaping () -> Center,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.leading = leading
        self.center = center
        self.trailing = trailing
    }

    public var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) { leading() }
            Spacer(minLength: 8)
            center()
            Spacer(minLength: 8)
            HStack(spacing: 4) { trailing() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .natsuGlass(.floatingToolbar, cornerRadius: 999, interactive: true)
    }
}

/// Tier 2 (`floatingToolbar`): Floating bottom progress scrubber, TTS bar, selection menu, or batch action bar.
public struct NatsuFloatingCapsuleBar<Content: View>: View {
    private let cornerRadius: CGFloat
    private let content: () -> Content

    public init(cornerRadius: CGFloat = 999, @ViewBuilder content: @escaping () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content
    }

    public var body: some View {
        HStack(spacing: 12) {
            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .natsuGlass(.floatingToolbar, cornerRadius: cornerRadius, interactive: true)
    }
}

/// Tier 3 (`inspectorSheet`): Detached Table of Contents drawer, Appearance settings popover, or tag dropdown.
public struct NatsuInspectorSheet<Content: View>: View {
    private let cornerRadius: CGFloat
    private let content: () -> Content

    public init(cornerRadius: CGFloat = 16, @ViewBuilder content: @escaping () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .padding(16)
        .natsuGlass(.inspectorSheet, cornerRadius: cornerRadius)
    }
}

/// Tier 4 (`modalDialog`): Command palette or confirmation/metadata dialog card.
public struct NatsuModalDialogCard<Content: View>: View {
    private let cornerRadius: CGFloat
    private let content: () -> Content

    public init(cornerRadius: CGFloat = 20, @ViewBuilder content: @escaping () -> Content) {
        self.cornerRadius = cornerRadius
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            content()
        }
        .padding(24)
        .natsuGlass(.modalDialog, cornerRadius: cornerRadius)
    }
}
