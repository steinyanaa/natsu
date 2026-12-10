import SwiftUI
import NatsuMacCore

public enum ReaderInspectorTab: String, CaseIterable, Identifiable, Sendable {
    case contents = "Contents"
    case bookmarks = "Bookmarks"
    case notes = "Notes"

    public var id: String { rawValue }
}

/// Focused actions published by the currently active Reader window so native macOS
/// menu bar commands and keyboard shortcuts always act on the key window.
public struct ReaderWindowActions {
    public let bookID: BookRecord.ID
    public let isImmersive: Bool
    public let isInspectorVisible: Bool
    public let isAutoScrolling: Bool
    public let isReadingAloud: Bool
    public let nextPage: () -> Void
    public let previousPage: () -> Void
    public let toggleAutoScroll: () -> Void
    public let toggleReadAloud: () -> Void
    public let toggleImmersive: () -> Void
    public let toggleInspector: () -> Void
    public let selectInspectorTab: (ReaderInspectorTab) -> Void
    public let openSearch: () -> Void
    public let addBookmark: () -> Void
    public let brightnessDown: () -> Void
    public let brightnessUp: () -> Void
}

/// Focused actions published by the currently active Library window.
public struct LibraryWindowActions {
    public let viewMode: LibraryViewMode
    public let setViewMode: (LibraryViewMode) -> Void
    public let toggleSidebar: () -> Void
    public let presentImportPanel: () -> Void
    public let presentNewCollection: () -> Void
    public let presentOnlineSearch: () -> Void
}

private struct ReaderWindowActionsKey: FocusedValueKey {
    typealias Value = ReaderWindowActions
}

private struct LibraryWindowActionsKey: FocusedValueKey {
    typealias Value = LibraryWindowActions
}

public extension FocusedValues {
    var readerActions: ReaderWindowActions? {
        get { self[ReaderWindowActionsKey.self] }
        set { self[ReaderWindowActionsKey.self] = newValue }
    }

    var libraryActions: LibraryWindowActions? {
        get { self[LibraryWindowActionsKey.self] }
        set { self[LibraryWindowActionsKey.self] = newValue }
    }
}
