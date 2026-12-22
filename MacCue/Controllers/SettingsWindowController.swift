import AppKit
import SwiftUI

final class SettingsWindowController {
    static let shared = SettingsWindowController()

    private var window: NSWindow?
    private var hostingView: NSHostingView<SettingsView>?
    /// Remembered so a window created later starts in the right appearance.
    private(set) var appearanceMode: PaletteAppearanceMode = .system

    private init() {}

    func showWindow(viewModel: SettingsViewModel = SettingsViewModel()) {
        if let window {
            hostingView?.rootView = SettingsView(viewModel: viewModel)
            bringToFront(window)
            return
        }

        let hostingView = NSHostingView(rootView: SettingsView(viewModel: viewModel))
        // The window, not SwiftUI, owns the size so it stays freely resizable.
        hostingView.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 540),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "MacCue"
        window.appearance = MacCueTheme.nsAppearance(for: appearanceMode)
        window.toolbarStyle = .unified
        window.contentMinSize = NSSize(width: 680, height: 480)
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("MacCueSettings")
        window.contentView = hostingView
        if window.frame.origin == .zero {
            window.center()
        }
        bringToFront(window)
        self.window = window
        self.hostingView = hostingView
    }

    /// An agent app opened from the background (status menu, URL, palette) may be denied
    /// activation, so also order the window front explicitly instead of leaving it behind.
    private func bringToFront(_ window: NSWindow) {
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func applyAppearance(_ mode: PaletteAppearanceMode) {
        appearanceMode = mode
        window?.appearance = MacCueTheme.nsAppearance(for: mode)
    }
}
