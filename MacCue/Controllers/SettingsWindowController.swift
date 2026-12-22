import AppKit
import SwiftUI

final class SettingsWindowController {
    static let shared = SettingsWindowController()

    private var window: NSWindow?
    private var hostingView: NSHostingView<SettingsView>?

    private init() {}

    func showWindow(viewModel: SettingsViewModel = SettingsViewModel()) {
        if let window {
            hostingView?.rootView = SettingsView(viewModel: viewModel)
            window.makeKeyAndOrderFront(nil)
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
        window.toolbarStyle = .unified
        window.contentMinSize = NSSize(width: 680, height: 480)
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("MacCueSettings")
        window.contentView = hostingView
        if window.frame.origin == .zero {
            window.center()
        }
        window.makeKeyAndOrderFront(nil)
        self.window = window
        self.hostingView = hostingView
    }

    func applyAppearance(_ mode: PaletteAppearanceMode) {
        window?.appearance = MacCueTheme.nsAppearance(for: mode)
    }
}
