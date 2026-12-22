import AppKit
import SwiftUI

final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let viewModel: OnboardingViewModel
    private var activationObserver: NSObjectProtocol?

    init(
        viewModel: OnboardingViewModel,
        appearanceMode: PaletteAppearanceMode = .system,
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
        window.appearance = MacCueTheme.nsAppearance(for: appearanceMode)
        super.init(window: window)

        let hostingController = NSHostingController(rootView: OnboardingView(
            viewModel: viewModel,
            onOpenAccessibilitySettings: onOpenAccessibilitySettings,
            onSetUpLater: { [weak self] in self?.close() },
            onTryMacCue: onTryMacCue
        ))
        // The view has a fixed size; letting it also drive the window's size/min-size makes
        // AppKit re-enter layout while the full-size content view is laid out.
        hostingController.sizingOptions = []
        window.contentViewController = hostingController
        window.setContentSize(NSSize(width: 440, height: 420))
        window.delegate = self
        // Center before the window is shown (and before any layout pass).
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
        window?.orderFrontRegardless()
        viewModel.startPolling()
    }

    func applyAppearance(_ mode: PaletteAppearanceMode) {
        window?.appearance = MacCueTheme.nsAppearance(for: mode)
    }

    func windowWillClose(_ notification: Notification) {
        viewModel.stopPolling()
    }
}
