import Foundation

/// Logical key inputs routed through the single-source-of-truth shortcut router.
public enum ShortcutKey: Equatable, Hashable, Sendable {
    case space
    case arrowLeft
    case arrowRight
    case arrowUp
    case arrowDown
    case pageUp
    case pageDown
    case escape
    case character(String)
}

public struct ShortcutModifiers: OptionSet, Equatable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let command = ShortcutModifiers(rawValue: 1 << 0)
    public static let shift = ShortcutModifiers(rawValue: 1 << 1)
    public static let option = ShortcutModifiers(rawValue: 1 << 2)
    public static let control = ShortcutModifiers(rawValue: 1 << 3)
}

public enum ReaderShortcutAction: Equatable, Sendable {
    case nextPage
    case previousPage
    case scrollDown
    case scrollUp
    case toggleAutoScroll
    case decreaseAutoScrollSpeed
    case increaseAutoScrollSpeed
    case toggleImmersive
    case brightnessDown
    case brightnessUp
    case openSearch
    case openCommandPalette
    case toggleShortcutHelp
    case dismissOverlays
}

/// Single source of truth for resolving keyboard events in an active Reader window.
/// Eliminates duplicate listeners between reader shell and text/comic/PDF panes.
public enum ShortcutRouter {
    public static func resolve(
        key: ShortcutKey,
        modifiers: ShortcutModifiers = [],
        readingDirection: ReadingDirection = .ltr,
        isEditingText: Bool = false
    ) -> ReaderShortcutAction? {
        // Always allow Escape to dismiss active overlays/search even while editing text.
        if key == .escape {
            return .dismissOverlays
        }

        // Command-modified shortcuts work regardless of text focus.
        if modifiers == .command {
            if case .character(let ch) = key {
                switch ch.lowercased() {
                case "f":
                    return .openSearch
                case "k":
                    return .openCommandPalette
                case "/":
                    return .toggleShortcutHelp
                default:
                    return nil
                }
            }
            return nil
        }

        // Do not hijack unmodified single-key shortcuts when a text field has focus.
        guard !isEditingText else {
            return nil
        }

        // Only handle unmodified (or Shift-for-question-mark) single-key reader controls.
        if modifiers.contains(.control) || modifiers.contains(.option) || modifiers.contains(.command) {
            return nil
        }

        switch key {
        case .space:
            return .toggleAutoScroll
        case .arrowRight:
            return readingDirection == .rtl ? .previousPage : .nextPage
        case .arrowLeft:
            return readingDirection == .rtl ? .nextPage : .previousPage
        case .pageDown:
            return .nextPage
        case .pageUp:
            return .previousPage
        case .arrowDown:
            return .scrollDown
        case .arrowUp:
            return .scrollUp
        case .character(let ch):
            switch ch {
            case "i", "I":
                return .toggleImmersive
            case "[":
                return .brightnessDown
            case "]":
                return .brightnessUp
            case ",":
                return .decreaseAutoScrollSpeed
            case ".":
                return .increaseAutoScrollSpeed
            case "?":
                return .toggleShortcutHelp
            case "/" where modifiers.contains(.shift):
                return .toggleShortcutHelp
            default:
                return nil
            }
        case .escape:
            return .dismissOverlays
        }
    }
}
