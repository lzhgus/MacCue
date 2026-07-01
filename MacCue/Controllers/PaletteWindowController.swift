import AppKit
import SwiftUI

final class PaletteWindowController: NSWindowController {
    private let viewModel = PaletteViewModel()
    private let dismissalPolicy = PaletteDismissalPolicy()
    private let presentationPolicy = PalettePresentationPolicy()
    private let shortcutRoutingPolicy = PaletteShortcutRoutingPolicy()
    private let settingsStore: PaletteSettingsStore
    private let onExecute: (Command) -> Void
    private var appDeactivationObserver: NSObjectProtocol?
    private var workspaceActivationObserver: NSObjectProtocol?
    private var keyboardEventMonitor: Any?
    private var presentedTargetIdentifier: String?

    init(
        settingsStore: PaletteSettingsStore = PaletteSettingsStore(),
        onExecute: @escaping (Command) -> Void
    ) {
        self.settingsStore = settingsStore
        self.onExecute = onExecute

        let panel = PalettePanel(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 460),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        super.init(window: panel)

        let rootView = PaletteView(
            viewModel: viewModel,
            settingsStore: settingsStore,
            onExecute: onExecute,
            onDismiss: { [weak self] in
                self?.close()
            }
        )

        panel.title = "MacCue"
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.delegate = self
        panel.contentView = PaletteHostingView(rootView: rootView)
        panel.onKeyboardAction = { [weak self] action in
            self?.handleKeyboardAction(action) ?? false
        }

        appDeactivationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: NSApp,
            queue: .main
        ) { [weak self] _ in
            self?.dismissAfterAppDeactivation()
        }

        workspaceActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.dismissAfterApplicationActivation(application)
        }
    }

    deinit {
        if let appDeactivationObserver {
            NotificationCenter.default.removeObserver(appDeactivationObserver)
        }
        if let workspaceActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceActivationObserver)
        }
        removeKeyboardEventMonitor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func show(
        commands: [Command],
        appName: String? = nil,
        appIcon: NSImage? = nil,
        targetIdentifier: String? = nil
    ) {
        presentedTargetIdentifier = targetIdentifier
        viewModel.update(commands: commands, appName: appName, appIcon: appIcon)
        centerOnActiveScreen()
        installKeyboardEventMonitor()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        viewModel.requestSearchFocus()
    }

    func toggle(commands: [Command], appName: String? = nil, appIcon: NSImage? = nil) {
        if window?.isVisible == true {
            close()
        } else {
            show(commands: commands, appName: appName, appIcon: appIcon)
        }
    }

    func presentOrToggle(
        commands: [Command],
        appName: String? = nil,
        appIcon: NSImage? = nil,
        targetIdentifier: String? = nil
    ) {
        switch presentationPolicy.action(
            isVisible: window?.isVisible == true,
            presentedTargetIdentifier: presentedTargetIdentifier,
            requestedTargetIdentifier: targetIdentifier
        ) {
        case .close:
            close()
        case .show:
            show(commands: commands, appName: appName, appIcon: appIcon, targetIdentifier: targetIdentifier)
        }
    }

    private func centerOnActiveScreen() {
        guard let window else {
            return
        }

        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(
            x: screenFrame.midX - window.frame.width / 2,
            y: screenFrame.midY + 80 - window.frame.height / 2
        )
        window.setFrameOrigin(origin)
    }

    private func handleKeyboardAction(_ action: PaletteKeyboardAction) -> Bool {
        switch action {
        case .moveSelection(let delta):
            viewModel.moveSelection(by: delta)
            return true
        case .executeSelection:
            executeSelectedCommand()
            return true
        case .executeShortcut(let shortcut):
            switch shortcutRoutingPolicy.action(
                for: shortcut,
                commandShortcutOpensSettings: settingsStore.commandShortcutOpensSettings
            ) {
            case .executeShortcut:
                break
            }

            guard let command = viewModel.command(matchingShortcut: shortcut) else {
                return true
            }

            onExecute(command)
            return true
        case .dismiss:
            close()
            return true
        }
    }

    private func executeSelectedCommand() {
        guard let command = viewModel.selectedCommand else {
            return
        }

        onExecute(command)
    }

    private func dismissAfterAppDeactivation() {
        guard dismissalPolicy.shouldDismissAfterAppDeactivation(isVisible: window?.isVisible == true) else {
            return
        }

        close()
    }

    private func dismissAfterApplicationActivation(_ application: NSRunningApplication?) {
        guard dismissalPolicy.shouldDismissAfterApplicationActivation(
            isVisible: window?.isVisible == true,
            activatedBundleIdentifier: application?.bundleIdentifier,
            ownBundleIdentifier: Bundle.main.bundleIdentifier
        ) else {
            return
        }

        close()
    }

    override func close() {
        removeKeyboardEventMonitor()
        super.close()
    }

    private func installKeyboardEventMonitor() {
        guard keyboardEventMonitor == nil else {
            return
        }

        keyboardEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.window?.isVisible == true else {
                return event
            }

            guard let action = PaletteKeyboardAction.action(for: event) else {
                return event
            }

            return self.handleKeyboardAction(action) ? nil : event
        }
    }

    private func removeKeyboardEventMonitor() {
        guard let keyboardEventMonitor else {
            return
        }

        NSEvent.removeMonitor(keyboardEventMonitor)
        self.keyboardEventMonitor = nil
    }
}

extension PaletteWindowController: NSWindowDelegate {
    func windowDidResignKey(_ notification: Notification) {
        guard dismissalPolicy.shouldDismissAfterLosingKeyWindow(isVisible: window?.isVisible == true) else {
            return
        }

        close()
    }
}

struct PaletteDismissalPolicy {
    func shouldDismissAfterLosingKeyWindow(isVisible: Bool) -> Bool {
        isVisible
    }

    func shouldDismissAfterAppDeactivation(isVisible: Bool) -> Bool {
        isVisible
    }

    func shouldDismissAfterApplicationActivation(
        isVisible: Bool,
        activatedBundleIdentifier: String?,
        ownBundleIdentifier: String?
    ) -> Bool {
        guard isVisible else {
            return false
        }

        guard let activatedBundleIdentifier, let ownBundleIdentifier else {
            return true
        }

        return activatedBundleIdentifier != ownBundleIdentifier
    }
}

struct PalettePresentationPolicy {
    enum Action: Equatable {
        case close
        case show
    }

    func action(
        isVisible: Bool,
        presentedTargetIdentifier: String?,
        requestedTargetIdentifier: String?
    ) -> Action {
        guard isVisible else {
            return .show
        }

        return presentedTargetIdentifier == requestedTargetIdentifier ? .close : .show
    }
}

private final class PalettePanel: NSPanel {
    var onKeyboardAction: ((PaletteKeyboardAction) -> Bool)?

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        true
    }

    override func sendEvent(_ event: NSEvent) {
        if handleKeyboardAction(for: event) {
            return
        }

        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if handleKeyboardAction(for: event) {
            return true
        }

        return super.performKeyEquivalent(with: event)
    }

    private func handleKeyboardAction(for event: NSEvent) -> Bool {
        guard let action = PaletteKeyboardAction.action(for: event) else {
            return false
        }

        return onKeyboardAction?(action) == true
    }
}

private final class PaletteHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
