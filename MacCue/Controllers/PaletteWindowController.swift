import AppKit
import SwiftUI

final class PaletteWindowController: NSWindowController {
    let viewModel = PaletteViewModel()
    private let dismissalPolicy = PaletteDismissalPolicy()
    private let presentationPolicy = PalettePresentationPolicy()
    private let settingsStore: PaletteSettingsStore
    private let onExecute: (Command) -> Void
    private let onOpenSettings: () -> Void
    private let onToggleFavorite: (Command) -> Void
    private var appDeactivationObserver: NSObjectProtocol?
    private var workspaceActivationObserver: NSObjectProtocol?
    private var keyboardEventMonitor: Any?
    private(set) var presentedTargetIdentifier: String?
    private(set) var presentedGeneration = 0

    init(
        settingsStore: PaletteSettingsStore = PaletteSettingsStore(),
        onExecute: @escaping (Command) -> Void,
        onOpenSettings: @escaping () -> Void = {},
        onToggleFavorite: @escaping (Command) -> Void = { _ in }
    ) {
        self.settingsStore = settingsStore
        self.onExecute = onExecute
        self.onOpenSettings = onOpenSettings
        self.onToggleFavorite = onToggleFavorite

        // Non-activating: the panel takes keyboard focus while the target app stays frontmost,
        // keeping its menu bar (and therefore its AX menu state) intact.
        let panel = PalettePanel(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 460),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        super.init(window: panel)

        let rootView = PaletteView(
            viewModel: viewModel,
            settingsStore: settingsStore,
            onExecute: { [weak self] command in
                self?.execute(command)
            },
            onDismiss: { [weak self] in
                self?.close()
            }
        )

        panel.title = "MacCue"
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.delegate = self
        panel.contentView = PaletteHostingView(rootView: rootView)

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

    var isVisible: Bool {
        window?.isVisible == true
    }

    // MARK: - Presentation

    func show(
        commands: [Command],
        appName: String? = nil,
        appIcon: NSImage? = nil,
        targetIdentifier: String? = nil,
        generation: Int = 0,
        isLoading: Bool = false
    ) {
        presentedTargetIdentifier = targetIdentifier
        presentedGeneration = generation
        viewModel.update(commands: commands, appName: appName, appIcon: appIcon)
        viewModel.isLoading = isLoading
        centerOnActiveScreen()
        installKeyboardEventMonitor()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        viewModel.requestSearchFocus()
    }

    /// Opens an empty, already-typeable palette while commands load in the background.
    func showLoading(
        commands: [Command] = [],
        appName: String? = nil,
        appIcon: NSImage? = nil,
        targetIdentifier: String?,
        generation: Int
    ) {
        show(
            commands: commands,
            appName: appName,
            appIcon: appIcon,
            targetIdentifier: targetIdentifier,
            generation: generation,
            isLoading: true
        )
    }

    /// Streams background results into the open palette. Ignored (returns `false`) when the palette
    /// closed or now shows a different target or a newer presentation.
    @discardableResult
    func updateCommands(_ commands: [Command], forTargetIdentifier targetIdentifier: String?, generation: Int) -> Bool {
        guard isVisible,
              presentedTargetIdentifier == targetIdentifier,
              presentedGeneration == generation
        else {
            return false
        }

        viewModel.replaceCommands(commands)
        viewModel.isLoading = false
        return true
    }

    func toggle(commands: [Command], appName: String? = nil, appIcon: NSImage? = nil) {
        if isVisible {
            close()
        } else {
            show(commands: commands, appName: appName, appIcon: appIcon)
        }
    }

    /// - Returns: `true` when the palette is now showing, `false` when this call closed it.
    @discardableResult
    func presentOrToggle(
        commands: [Command],
        appName: String? = nil,
        appIcon: NSImage? = nil,
        targetIdentifier: String? = nil,
        generation: Int = 0,
        isLoading: Bool = false
    ) -> Bool {
        switch presentationPolicy.action(
            isVisible: isVisible,
            presentedTargetIdentifier: presentedTargetIdentifier,
            requestedTargetIdentifier: targetIdentifier
        ) {
        case .close:
            close()
            return false
        case .show:
            show(
                commands: commands,
                appName: appName,
                appIcon: appIcon,
                targetIdentifier: targetIdentifier,
                generation: generation,
                isLoading: isLoading
            )
            return true
        }
    }

    private func centerOnActiveScreen() {
        guard let window else {
            return
        }

        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let screenFrame = screen?.visibleFrame else {
            return
        }

        let origin = NSPoint(
            x: screenFrame.midX - window.frame.width / 2,
            y: min(screenFrame.midY + 80 - window.frame.height / 2, screenFrame.maxY - window.frame.height)
        )
        window.setFrameOrigin(origin)
    }

    // MARK: - Keyboard

    /// The single keyboard route. A local monitor sees key events before key-equivalent and
    /// field-editor dispatch, so the palette decides first and passes everything else through.
    private func installKeyboardEventMonitor() {
        guard keyboardEventMonitor == nil else {
            return
        }

        keyboardEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window, window.isVisible, event.window === window else {
                return event
            }

            let context = PaletteKeyboardContext(
                hasMarkedText: (window.firstResponder as? NSTextView)?.hasMarkedText() == true,
                hasCommandForShortcut: { [viewModel = self.viewModel] shortcut in
                    viewModel.command(matchingShortcut: shortcut) != nil
                }
            )

            guard let action = PaletteKeyboardAction.action(for: event, context: context) else {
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

    private func handleKeyboardAction(_ action: PaletteKeyboardAction) -> Bool {
        switch action {
        case .moveSelection(let delta):
            viewModel.moveSelection(by: delta)
        case .pageMove(let pages):
            viewModel.movePage(by: pages)
        case .executeSelection:
            if let command = viewModel.selectedCommand {
                execute(command)
            }
        case .executeShortcut(let shortcut):
            guard let command = viewModel.command(matchingShortcut: shortcut) else {
                return false
            }
            execute(command)
        case .enterSubmenu:
            // Consumed even when there is nothing to enter, so Tab never moves focus out of the field.
            viewModel.enterSubmenuForSelection()
        case .exitSubmenu:
            viewModel.exitSubmenu()
        case .toggleActions:
            viewModel.toggleActionsMenu()
        case .toggleFavorite:
            guard let command = viewModel.selectedCommand, !command.isSubmenu else {
                return true
            }
            onToggleFavorite(command)
        case .openSettings:
            close()
            onOpenSettings()
        case .dismiss:
            // Esc unwinds one level at a time: actions menu, then submenus, then the palette.
            if viewModel.isActionsMenuPresented {
                viewModel.isActionsMenuPresented = false
            } else if !viewModel.exitSubmenu() {
                close()
            }
        }
        return true
    }

    private func execute(_ command: Command) {
        if case .submenu(let path) = command.action {
            viewModel.enterSubmenu(path: path)
            return
        }

        onExecute(command)
    }

    // MARK: - Dismissal

    private func dismissAfterAppDeactivation() {
        guard dismissalPolicy.shouldDismissAfterAppDeactivation(isVisible: isVisible) else {
            return
        }

        close()
    }

    private func dismissAfterApplicationActivation(_ application: NSRunningApplication?) {
        guard dismissalPolicy.shouldDismissAfterApplicationActivation(
            isVisible: isVisible,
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
}

extension PaletteWindowController: NSWindowDelegate {
    func windowDidResignKey(_ notification: Notification) {
        guard dismissalPolicy.shouldDismissAfterLosingKeyWindow(isVisible: isVisible) else {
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
    // A borderless panel refuses key status by default; the search field needs it.
    override var canBecomeKey: Bool {
        true
    }

    // Becoming main would pull MacCue forward; the target app must stay the main/active app.
    override var canBecomeMain: Bool {
        false
    }
}

private final class PaletteHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
