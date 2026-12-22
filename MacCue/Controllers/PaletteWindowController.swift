import AppKit
import Combine
import SwiftUI

final class PaletteWindowController: NSWindowController {
    let viewModel = PaletteViewModel()
    private let dismissalPolicy = PaletteDismissalPolicy()
    private let presentationPolicy = PalettePresentationPolicy()
    private let settingsStore: PaletteSettingsStore
    private let onExecute: (Command) -> Void
    private let onRequest: (PaletteRequest) -> Void
    private var appDeactivationObserver: NSObjectProtocol?
    private var workspaceActivationObserver: NSObjectProtocol?
    private var keyboardEventMonitor: Any?
    private var layoutSubscriptions: Set<AnyCancellable> = []
    private(set) var presentedTargetIdentifier: String?
    private(set) var presentedGeneration = 0

    init(
        settingsStore: PaletteSettingsStore = PaletteSettingsStore(),
        onExecute: @escaping (Command) -> Void,
        onRequest: @escaping (PaletteRequest) -> Void = { _ in }
    ) {
        self.settingsStore = settingsStore
        self.onExecute = onExecute
        self.onRequest = onRequest

        // Non-activating: the panel takes keyboard focus while the target app stays frontmost,
        // keeping its menu bar (and therefore its AX menu state) intact.
        let panel = PalettePanel(
            contentRect: NSRect(x: 0, y: 0, width: MacCueTheme.Metrics.paletteWidth, height: 400),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        super.init(window: panel)

        let rootView = PaletteView(
            viewModel: viewModel,
            settingsStore: settingsStore,
            onEffect: { [weak self] effect in
                self?.apply(effect)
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
        panel.isOpaque = false
        panel.delegate = self
        let hostingView = PaletteHostingView(rootView: rootView)
        // The window owns its frame (top-anchored); SwiftUI must not resize it from the bottom.
        hostingView.sizingOptions = []
        panel.contentView = hostingView
        panel.appearance = MacCueTheme.nsAppearance(for: settingsStore.appearanceMode)

        observeLayoutChanges()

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
        let wasVisible = isVisible
        presentedTargetIdentifier = targetIdentifier
        presentedGeneration = generation
        viewModel.update(commands: commands, appName: appName, appIcon: appIcon)
        viewModel.isLoading = isLoading
        // A fresh presentation re-places the palette on the screen under the pointer.
        resizeToFitContent(anchoringTop: wasVisible)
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

    func applyAppearance(_ mode: PaletteAppearanceMode) {
        window?.appearance = MacCueTheme.nsAppearance(for: mode)
    }

    // MARK: - Layout

    private func observeLayoutChanges() {
        // objectWillChange fires before the new value lands, so defer to the next runloop turn.
        viewModel.objectWillChange
            .merge(with: settingsStore.objectWillChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isVisible else {
                    return
                }
                self.resizeToFitContent(anchoringTop: true)
            }
            .store(in: &layoutSubscriptions)
    }

    /// Sizes the window to the palette's content. With `anchoringTop` the top edge stays put so the
    /// search field never moves while results grow or shrink below it.
    private func resizeToFitContent(anchoringTop: Bool) {
        guard let window else {
            return
        }

        let screen = anchoringTop
            ? (window.screen ?? NSScreen.main)
            : (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)
        guard let visibleFrame = screen?.visibleFrame else {
            return
        }

        let density = settingsStore.density
        let frame = PaletteLayout.frame(
            contentHeight: PaletteLayout.totalHeight(viewModel.layoutInput(density: density)),
            currentFrame: anchoringTop ? window.frame : nil,
            visibleFrame: visibleFrame,
            maximumHeight: PaletteLayout.maximumHeight(density: density)
        )

        guard frame != window.frame else {
            return
        }
        window.setFrame(frame, display: true)
        window.invalidateShadow()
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

            // The view model routes by mode (list, actions menu, alias editor).
            let effect = self.viewModel.handle(action)
            guard effect != .unhandled else {
                return event
            }
            self.apply(effect)
            return nil
        }
    }

    private func removeKeyboardEventMonitor() {
        guard let keyboardEventMonitor else {
            return
        }

        NSEvent.removeMonitor(keyboardEventMonitor)
        self.keyboardEventMonitor = nil
    }

    private func apply(_ effect: PaletteEffect) {
        switch effect {
        case .unhandled, .handled:
            break
        case .execute(let command):
            onExecute(command)
        case .request(let request):
            if request.closesPalette {
                close()
            }
            onRequest(request)
        case .dismiss:
            close()
        }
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
        viewModel.dismissActionsMenu()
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
