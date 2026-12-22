import AppKit
import SwiftUI

final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let viewModel: OnboardingViewModel
    private var activationObserver: NSObjectProtocol?

    init(
        viewModel: OnboardingViewModel,
        onOpenAccessibilitySettings: @escaping () -> Void,
        onTryMacCue: @escaping () -> Void
    ) {
        self.viewModel = viewModel

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 420),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Welcome to MacCue"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        super.init(window: window)

        window.contentView = NSHostingView(rootView: OnboardingView(
            viewModel: viewModel,
            onOpenAccessibilitySettings: onOpenAccessibilitySettings,
            onSetUpLater: { [weak self] in self?.close() },
            onTryMacCue: onTryMacCue
        ))
        window.delegate = self
        window.center()

        // Returning from System Settings re-activates MacCue: check right away instead of
        // waiting for the next poll.
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: NSApp,
            queue: .main
        ) { [weak viewModel] _ in
            viewModel?.refreshPermission()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    deinit {
        if let activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
        }
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(nil)
        viewModel.startPolling()
    }

    func applyAppearance(_ mode: PaletteAppearanceMode) {
        window?.appearance = MacCueTheme.nsAppearance(for: mode)
    }

    func windowWillClose(_ notification: Notification) {
        viewModel.stopPolling()
    }
}
