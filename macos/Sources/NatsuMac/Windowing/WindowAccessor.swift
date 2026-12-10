import AppKit
import SwiftUI
import NatsuMacCore

/// Configures the backing `NSWindow` for native macOS multi-window tabbing (`tabbingMode = .automatic`),
/// registers focus callbacks so reopening an already-open book focuses its existing window,
/// and preserves standard macOS traffic-light safe areas.
struct WindowAccessor: NSViewRepresentable {
    enum Role {
        case library
        case reader(BookRecord.ID)
    }

    let role: Role
    let store: NatsuStore

    func makeNSView(context: Context) -> WindowTrackingView {
        let view = WindowTrackingView()
        view.onAttach = { window in
            configure(window: window)
        }
        view.onDetach = {
            unregister()
        }
        return view
    }

    func updateNSView(_ nsView: WindowTrackingView, context: Context) {
        if let window = nsView.window {
            configure(window: window)
        }
    }

    @MainActor
    private func configure(window: NSWindow) {
        // Enable native macOS window tabbing (Window -> Merge All Windows, tabs bar)
        window.tabbingMode = .automatic
        window.titlebarAppearsTransparent = false
        window.isMovableByWindowBackground = false

        let focusAction: @MainActor () -> Void = { [weak window] in
            guard let window else { return }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
        }

        switch role {
        case .library:
            window.tabbingIdentifier = "com.codex.natsu.library"
            store.windowCoordinator.registerLibrary(focusHandler: focusAction)
        case .reader(let bookID):
            // Group Reader windows under a shared tabbing identifier so users can
            // seamlessly merge multiple open books into native macOS window tabs.
            window.tabbingIdentifier = "com.codex.natsu.reader"
            store.registerOpenReader(bookID: bookID, focusHandler: focusAction)
        }
    }

    @MainActor
    private func unregister() {
        switch role {
        case .library:
            store.windowCoordinator.unregisterLibrary()
        case .reader(let bookID):
            store.unregisterOpenReader(bookID: bookID)
        }
    }
}

final class WindowTrackingView: NSView {
    var onAttach: (@MainActor (NSWindow) -> Void)?
    var onDetach: (@MainActor () -> Void)?
    private var attachedWindowNumber: Int?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            if attachedWindowNumber != window.windowNumber {
                attachedWindowNumber = window.windowNumber
                let callback = onAttach
                Task { @MainActor in
                    callback?(window)
                }
            }
        } else if attachedWindowNumber != nil {
            attachedWindowNumber = nil
            let callback = onDetach
            Task { @MainActor in
                callback?()
            }
        }
    }
}
