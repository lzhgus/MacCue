import AppKit
import Combine
import os

final class AppCoordinator {
    private enum PaletteTrigger {
        case hotKey
        case statusMenu
    }

    /// Wait after an app activates before warming its menu cache, so fast app switching
    /// (⌘Tab cycling) does not scan every app passed over.
    private static let warmUpDebounce: DispatchTimeInterval = .milliseconds(300)
    private static let logger = Logger(subsystem: "com.maccue.app", category: "Execution")

    private let hotKeyManager = HotKeyManager()
    private let accessibilityPermissionService = AccessibilityPermissionService()
    private let frontmostAppMonitor = FrontmostAppMonitor()
    private let menuScanner = MenuScanner()
    private let commandIndex = CommandIndex()
    private let commandExecutor = CommandExecutor()
    private let menuCommandPerformer = MenuCommandPerformer()
    private let menuCache = MenuCache()
    private let commandHistoryStore = CommandHistoryStore()
    private let customCommandStore = CustomCommandStore()
    private let rulesStore = RulesStore()
    private let paletteSettingsStore = PaletteSettingsStore()
    private let paletteHotKeyRoutingPolicy = PaletteHotKeyRoutingPolicy()
    private let hotKeyConflictDetector = HotKeyConflictDetector()
    private let firstLaunchOnboardingStore = FirstLaunchOnboardingStore()
    private let launchAtLoginService = LaunchAtLoginService()
    private let updateController: UpdateControlling?

    private let warmUpQueue = DispatchQueue(label: "com.maccue.menuWarmUp", qos: .utility)
    private let menuExecutionQueue = DispatchQueue(label: "com.maccue.menuExecution", qos: .userInitiated)

    // Main-thread state.
    private var statusItem: NSStatusItem?
    private var currentApplication: NSRunningApplication?
    private var currentMenuItems: [ScannedMenuItem] = []
    private var paletteGeneration = 0
    private var activeScan: ScanCancellation?
    private var warmUpWorkItem: DispatchWorkItem?
    private var warmUpCancellation: ScanCancellation?
    private var settingsMenuScan: ScanCancellation?
    private var appearanceSubscription: AnyCancellable?
    private var onboardingWindowController: OnboardingWindowController?

    private var paletteRequestHandler: PaletteRequestHandler {
        PaletteRequestHandler(
            rulesStore: rulesStore,
            customCommandStore: customCommandStore,
            historyStore: commandHistoryStore
        )
    }

    private lazy var paletteWindowController = PaletteWindowController(
        settingsStore: paletteSettingsStore,
        onExecute: { [weak self] command in
            self?.execute(command)
        },
        onRequest: { [weak self] request in
            self?.handlePaletteRequest(request)
        }
    )

    init(updateController: UpdateControlling? = nil) {
        self.updateController = updateController
    }

    func start() {
        configureStatusItem()
        frontmostAppMonitor.onExternalApplicationActivated = { [weak self] application in
            self?.scheduleWarmUp(for: application)
        }
        frontmostAppMonitor.onApplicationTerminated = { [weak self] processIdentifier in
            self?.menuCache.invalidate(processIdentifier: Int(processIdentifier))
        }
        frontmostAppMonitor.start()
        hotKeyManager.onTogglePalette = { [weak self] in
            self?.showPalette(trigger: .hotKey)
        }
        hotKeyManager.start()
        observeAppearance()
        showFirstLaunchOnboardingIfNeeded()
    }

    // MARK: - Status item

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let image = NSImage(named: "MenuBarIcon") {
            image.isTemplate = true
            image.size = NSSize(width: 18, height: 18)
            item.button?.image = image
        }
        item.button?.toolTip = "MacCue"

        let menu = NSMenu()
        menu.addItem(statusMenuItem(
            title: String(localized: "Open Palette"),
            action: #selector(openPalette),
            symbolName: "magnifyingglass"
        ))
        menu.addItem(statusMenuItem(
            title: String(localized: "Settings…"),
            action: #selector(openSettings),
            keyEquivalent: ",",
            symbolName: "gearshape"
        ))
        if updateController != nil {
            menu.addItem(statusMenuItem(
                title: String(localized: "Check for Updates…"),
                action: #selector(checkForUpdates),
                symbolName: "arrow.triangle.2.circlepath"
            ))
        }
        menu.addItem(.separator())
        menu.addItem(statusMenuItem(
            title: String(localized: "Quit MacCue"),
            action: #selector(quit),
            keyEquivalent: "q",
            symbolName: "power"
        ))
        item.menu = menu

        statusItem = item
    }

    private func statusMenuItem(
        title: String,
        action: Selector,
        keyEquivalent: String = "",
        symbolName: String
    ) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        menuItem.target = self

        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title) {
            image.isTemplate = true
            image.size = NSSize(width: 16, height: 16)
            menuItem.image = image
        }

        return menuItem
    }

    @objc private func openPalette() {
        showPalette(trigger: .statusMenu)
    }

    @objc private func openSettings() {
        showSettings()
    }

    @objc private func checkForUpdates() {
        updateController?.checkForUpdates()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - External entry points

    /// App menu "Open Palette" and `maccue://palette`.
    func openPaletteFromExternalTrigger() {
        showPalette(trigger: .statusMenu)
    }

    func handleURL(_ url: URL) {
        switch MacCueURLRoute(url: url) {
        case .palette:
            openPaletteFromExternalTrigger()
        case .settings(let tab):
            showSettings(tab: tab)
        case nil:
            Self.logger.error("Ignoring unsupported URL \(url.absoluteString, privacy: .public)")
        }
    }

    // MARK: - Palette

    /// Never scans synchronously: shows cached commands (fresh or stale) or a loading palette
    /// immediately, then streams a background scan in when the cache was not fresh.
    private func showPalette(trigger: PaletteTrigger) {
        let signposter = PerformanceSignposts.signposter
        let signpostState = signposter.beginInterval("PalettePresent", id: signposter.makeSignpostID())
        defer { signposter.endInterval("PalettePresent", signpostState) }

        paletteGeneration += 1
        let generation = paletteGeneration
        activeScan?.cancel()
        activeScan = nil

        guard accessibilityPermissionService.isTrusted else {
            // Menus need Accessibility; custom and built-in system commands do not, so they stay
            // searchable and runnable. The front app only scopes app-specific custom commands.
            setCurrentTarget(nil, menuItems: [])
            let appScope = frontmostAppMonitor.frontmostApplication()?.bundleIdentifier
            let commands = buildCommands(menuItems: [], appScope: appScope) + [accessibilityCommand()]
            present(commands, application: nil, generation: generation) { viewModel in
                viewModel.isAccessibilityMissing = true
            }
            return
        }

        guard let application = frontmostAppMonitor.frontmostApplication() else {
            setCurrentTarget(nil, menuItems: [])
            present(buildCommands(menuItems: [], appScope: nil), application: nil, generation: generation)
            return
        }

        let behavior = application.bundleIdentifier.map(rulesStore.behavior(for:)) ?? rulesStore.defaultBehavior
        let cacheKey = MenuCacheKey(application: application)
        let lookup = menuCache.lookup(cacheKey)

        if trigger == .hotKey {
            let targetOwnsHotKey = behavior == .auto && targetMenusUsePaletteHotKey(lookup.items)
            if paletteHotKeyRoutingPolicy.action(for: behavior, targetOwnsHotKey: targetOwnsHotKey) == .forwardShortcut {
                paletteWindowController.close()
                hotKeyManager.forwardTogglePaletteShortcut()
                return
            }
        }

        if behavior == .disabled {
            setCurrentTarget(nil, menuItems: [])
            present([], application: application, generation: generation) { viewModel in
                viewModel.isTargetAppDisabled = true
            }
            return
        }

        let cachedItems = lookup.items ?? []
        setCurrentTarget(application, menuItems: cachedItems)

        var isMiss = false
        if case .miss = lookup {
            isMiss = true
        }

        let didShow = present(
            buildCommands(menuItems: cachedItems, appScope: application.bundleIdentifier),
            application: application,
            generation: generation,
            isLoading: isMiss
        )

        if case .fresh = lookup {
            return
        }

        if didShow {
            refreshMenusInBackground(for: application, cacheKey: cacheKey, generation: generation)
        }
    }

    @discardableResult
    private func present(
        _ commands: [Command],
        application: NSRunningApplication?,
        generation: Int,
        isLoading: Bool = false,
        configure: (PaletteViewModel) -> Void = { _ in }
    ) -> Bool {
        let didShow = paletteWindowController.presentOrToggle(
            commands: commands,
            appName: application?.localizedName ?? application?.bundleIdentifier,
            appIcon: application?.icon,
            targetIdentifier: targetIdentifier(for: application),
            generation: generation,
            isLoading: isLoading
        )

        if didShow {
            let viewModel = paletteWindowController.viewModel
            viewModel.isAccessibilityMissing = false
            viewModel.isTargetAppDisabled = false
            configure(viewModel)
        }

        return didShow
    }

    private func refreshMenusInBackground(
        for application: NSRunningApplication,
        cacheKey: MenuCacheKey,
        generation: Int
    ) {
        let cancellation = ScanCancellation()
        activeScan = cancellation
        let scanner = menuScanner
        let cache = menuCache
        let targetIdentifier = targetIdentifier(for: application)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let items = scanner.scan(application: application, isCancelled: { cancellation.isCancelled })
            guard !cancellation.isCancelled else {
                return
            }

            // An empty scan usually means the app did not answer in time; do not cache it.
            if !items.isEmpty {
                cache.store(items, for: cacheKey)
            }

            DispatchQueue.main.async {
                guard let self,
                      !cancellation.isCancelled,
                      self.paletteGeneration == generation,
                      self.currentApplication?.processIdentifier == application.processIdentifier
                else {
                    return
                }

                self.activeScan = nil
                let menuItems = items.isEmpty ? self.currentMenuItems : items
                self.currentMenuItems = menuItems
                self.paletteWindowController.updateCommands(
                    self.buildCommands(menuItems: menuItems, appScope: application.bundleIdentifier),
                    forTargetIdentifier: targetIdentifier,
                    generation: generation
                )
            }
        }
    }

    private func buildCommands(menuItems: [ScannedMenuItem], appScope: String?) -> [Command] {
        commandIndex.commands(
            from: menuItems,
            customCommands: customCommandStore.customCommands,
            appScope: appScope,
            menuBlacklistRules: rulesStore.menuBlacklistRules,
            menuCommandAliasRules: rulesStore.menuCommandAliasRules,
            includeSubmenus: true,
            includeBuiltInSystemCommands: paletteSettingsStore.enableBuiltInSystemCommands,
            rankSignalsForCommandID: { [commandHistoryStore] commandID in
                commandHistoryStore.rankSignals(for: commandID)
            }
        )
    }

    private func setCurrentTarget(_ application: NSRunningApplication?, menuItems: [ScannedMenuItem]) {
        currentApplication = application
        currentMenuItems = menuItems
    }

    /// `.auto` apps keep the hotkey when their own menus already bind it (e.g. ⌘⇧P in VS Code).
    /// Uses cached menus only, so the decision never waits on a scan.
    private func targetMenusUsePaletteHotKey(_ menuItems: [ScannedMenuItem]?) -> Bool {
        guard let menuItems, let hotKey = hotKeyManager.togglePaletteShortcutDescription() else {
            return false
        }

        return !hotKeyConflictDetector.conflicts(for: hotKey, in: menuItems).isEmpty
    }

    private func targetIdentifier(for application: NSRunningApplication?) -> String? {
        guard let application else {
            return nil
        }

        return "\(application.bundleIdentifier ?? "unknown"):\(application.processIdentifier)"
    }

    // MARK: - Palette requests

    private func handlePaletteRequest(_ request: PaletteRequest) {
        let handler = paletteRequestHandler
        switch request {
        case .commandAction(let action, let command):
            apply(handler.handle(action, command: command))
        case .setAliases(let command, let aliases):
            apply(handler.setAliases(aliases, for: command))
        case .openSettings:
            showSettings()
        case .openAccessibilitySettings:
            _ = accessibilityPermissionService.requestTrustIfNeeded()
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        case .enableTargetApp:
            guard let bundleID = currentPaletteTargetBundleID() else {
                return
            }
            rulesStore.setBehavior(.enabled, for: bundleID)
            reopenPalette()
        case .retryScan:
            if let application = frontmostAppMonitor.frontmostApplication() {
                menuCache.invalidate(MenuCacheKey(application: application))
            }
            reopenPalette()
        }
    }

    private func apply(_ outcome: PaletteRequestHandler.Outcome) {
        switch outcome {
        case .none:
            break
        case .refreshPalette:
            refreshPresentedPalette()
        case .openSettings(let tab, let editingCustomCommandID):
            showSettings(tab: tab, editingCustomCommandID: editingCustomCommandID)
        case .confirmDelete(let command):
            let alert = NSAlert()
            alert.messageText = "Delete “\(command.title)”?"
            alert.informativeText = "This custom command will be removed. This can’t be undone."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Delete")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn {
                paletteRequestHandler.deleteCustomCommand(id: command.id)
            }
        }
    }

    /// Bundle ID of the app the palette is showing (its target identifier is "bundleID:pid").
    private func currentPaletteTargetBundleID() -> String? {
        if let bundleID = currentApplication?.bundleIdentifier {
            return bundleID
        }
        guard let identifier = paletteWindowController.presentedTargetIdentifier,
              let separator = identifier.lastIndex(of: ":")
        else {
            return nil
        }
        return String(identifier[..<separator])
    }

    /// Re-presents the palette for the frontmost app (never toggles it closed).
    private func reopenPalette() {
        paletteWindowController.close()
        showPalette(trigger: .statusMenu)
    }

    private func refreshPresentedPalette() {
        paletteWindowController.updateCommands(
            buildCommands(menuItems: currentMenuItems, appScope: currentApplication?.bundleIdentifier),
            forTargetIdentifier: paletteWindowController.presentedTargetIdentifier,
            generation: paletteWindowController.presentedGeneration
        )
    }

    // MARK: - Menu warm-up

    private func scheduleWarmUp(for application: NSRunningApplication) {
        warmUpWorkItem?.cancel()
        warmUpCancellation?.cancel()

        let cancellation = ScanCancellation()
        let workItem = DispatchWorkItem { [weak self] in
            self?.warmUp(application, cancellation: cancellation)
        }
        warmUpCancellation = cancellation
        warmUpWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.warmUpDebounce, execute: workItem)
    }

    private func warmUp(_ application: NSRunningApplication, cancellation: ScanCancellation) {
        guard accessibilityPermissionService.isTrusted,
              !application.isTerminated,
              application.processIdentifier != 0
        else {
            return
        }

        if let bundleID = application.bundleIdentifier, rulesStore.behavior(for: bundleID) == .disabled {
            return
        }

        let cacheKey = MenuCacheKey(application: application)
        if case .fresh = menuCache.lookup(cacheKey) {
            return
        }

        let scanner = menuScanner
        let cache = menuCache
        warmUpQueue.async {
            let items = scanner.scan(application: application, isCancelled: { cancellation.isCancelled })
            guard !cancellation.isCancelled, !items.isEmpty else {
                return
            }

            cache.store(items, for: cacheKey)
        }
    }

    // MARK: - Settings

    func showSettings(tab: SettingsTab = .general, editingCustomCommandID: String? = nil) {
        let targetApplication = frontmostAppMonitor.frontmostApplication()
        let cachedMenuItems = targetApplication.flatMap { menuCache.lookup(MenuCacheKey(application: $0)).items }
        let context = currentApplicationContext(for: targetApplication)
        let viewModel = SettingsViewModel(
            store: rulesStore,
            currentApplicationProvider: { context },
            menuItemsProvider: { cachedMenuItems ?? [] },
            accessibilityPermissionProvider: { [accessibilityPermissionService] in
                accessibilityPermissionService.isTrusted
            },
            historyStore: commandHistoryStore,
            customCommandStore: customCommandStore,
            paletteSettingsStore: paletteSettingsStore,
            updateController: updateController,
            launchAtLoginService: launchAtLoginService,
            resetAccessibilityHandler: { [accessibilityPermissionService] completion in
                accessibilityPermissionService.resetAccessibilityPermission(completion: completion)
            },
            initialTab: tab,
            editingCustomCommandID: editingCustomCommandID
        )

        NSApp.activate(ignoringOtherApps: true)
        SettingsWindowController.shared.showWindow(viewModel: viewModel)
        SettingsWindowController.shared.applyAppearance(paletteSettingsStore.appearanceMode)

        if cachedMenuItems == nil, let targetApplication {
            scanMenusForSettings(targetApplication, viewModel: viewModel)
        }
    }

    /// Settings opens immediately with whatever is cached; a cache miss is scanned off the main thread.
    private func scanMenusForSettings(_ application: NSRunningApplication, viewModel: SettingsViewModel) {
        guard accessibilityPermissionService.isTrusted else {
            return
        }

        settingsMenuScan?.cancel()
        let cancellation = ScanCancellation()
        settingsMenuScan = cancellation
        let scanner = menuScanner
        let cache = menuCache
        let cacheKey = MenuCacheKey(application: application)

        DispatchQueue.global(qos: .userInitiated).async { [weak viewModel] in
            let items = scanner.scan(application: application, isCancelled: { cancellation.isCancelled })
            guard !cancellation.isCancelled, !items.isEmpty else {
                return
            }
            cache.store(items, for: cacheKey)
            DispatchQueue.main.async {
                guard !cancellation.isCancelled else {
                    return
                }
                viewModel?.replaceMenuItems(items)
            }
        }
    }

    private func observeAppearance() {
        // Applied synchronously first so windows created during launch (onboarding) already match.
        applyAppearance(paletteSettingsStore.appearanceMode)
        appearanceSubscription = paletteSettingsStore.$appearanceMode
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] mode in
                self?.applyAppearance(mode)
            }
    }

    /// The app-wide appearance also covers alerts, open/save panels and windows created later;
    /// each controller remembers the mode for windows it has yet to create.
    private func applyAppearance(_ mode: PaletteAppearanceMode) {
        NSApp.appearance = MacCueTheme.nsAppearance(for: mode)
        paletteWindowController.applyAppearance(mode)
        SettingsWindowController.shared.applyAppearance(mode)
        onboardingWindowController?.applyAppearance(mode)
    }

    private func showFirstLaunchOnboardingIfNeeded() {
        guard !accessibilityPermissionService.isTrusted,
              firstLaunchOnboardingStore.shouldShowAccessibilityOnboarding
        else {
            return
        }

        firstLaunchOnboardingStore.markAccessibilityOnboardingShown()
        DispatchQueue.main.async { [weak self] in
            self?.showOnboarding()
        }
    }

    private func showOnboarding() {
        let viewModel = OnboardingViewModel(
            accessibilityPermissionProvider: { [accessibilityPermissionService] in
                accessibilityPermissionService.isTrusted
            },
            hotKeyDescriptionProvider: { HotKeyManager.togglePaletteShortcutDescription() },
            launchAtLoginService: launchAtLoginService
        )
        let controller = OnboardingWindowController(
            viewModel: viewModel,
            appearanceMode: paletteSettingsStore.appearanceMode,
            onOpenAccessibilitySettings: { [weak self] in
                self?.handlePaletteRequest(.openAccessibilitySettings)
            },
            onTryMacCue: { [weak self] in
                self?.onboardingWindowController?.close()
                self?.showPalette(trigger: .statusMenu)
            }
        )
        onboardingWindowController = controller
        NSApp.activate(ignoringOtherApps: true)
        controller.showWindow(nil)
    }

    private func currentApplicationContext(for application: NSRunningApplication?) -> CurrentApplicationContext? {
        guard let application, let bundleID = application.bundleIdentifier else {
            return nil
        }

        return CurrentApplicationContext(
            name: application.localizedName ?? bundleID,
            bundleID: bundleID
        )
    }

    // MARK: - Execution

    private func accessibilityCommand() -> Command {
        let command = CustomCommand(
            title: "Open Accessibility Settings",
            kind: .open,
            payload: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
            aliases: ["permission", "accessibility", "privacy"]
        )

        return Command(
            id: PaletteViewModel.accessibilityPromptCommandID,
            source: .custom,
            appScope: nil,
            title: command.title,
            subtitle: "MacCue needs Accessibility permission",
            menuPath: [],
            shortcut: nil,
            aliases: command.aliases,
            searchTokens: ["permission", "accessibility", "privacy"],
            isEnabled: true,
            isChecked: false,
            rankSignals: CommandRankSignals(),
            action: .custom(command)
        )
    }

    private func execute(_ command: Command) {
        let viewModel = paletteWindowController.viewModel
        viewModel.lastErrorMessage = nil

        switch command.action {
        case .submenu(let path):
            viewModel.enterSubmenu(path: path)
        case .custom(let customCommand):
            executeCustom(customCommand, commandID: command.id, source: command.source)
        case .menu(let path):
            executeMenu(path: path, commandID: command.id)
        }
    }

    private func executeCustom(_ customCommand: CustomCommand, commandID: String, source: CommandSource) {
        let requiresConfirmation = source == .system
            ? BuiltInSystemCommandProvider.confirmationRequiredCommandIDs.contains(commandID)
            : CustomCommandExecutionPolicy.requiresConfirmation(for: customCommand)

        guard !requiresConfirmation || confirmExecution(of: customCommand) else {
            paletteWindowController.close()
            return
        }

        paletteWindowController.close()
        let executor = commandExecutor
        Task { @MainActor [weak self] in
            do {
                try await executor.executeAsync(customCommand: customCommand)
                self?.recordUsage(of: commandID)
            } catch {
                Self.logger.error("Custom command \(commandID, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
                self?.reportExecutionFailure(error.localizedDescription)
            }
        }
    }

    private func executeMenu(path: [String], commandID: String) {
        let application = currentApplication
        let scanner = menuScanner
        let executor = commandExecutor
        let delay = menuCommandPerformer.executionDelay
        let executionQueue = menuExecutionQueue

        let didSchedule = menuCommandPerformer.perform(
            path: path,
            in: currentMenuItems,
            prepareTargetApplication: { [weak self] in
                self?.paletteWindowController.close()
                // The non-activating palette leaves the target frontmost; only re-activate if
                // something else (e.g. MacCue's Settings window) took over meanwhile.
                if let application, !application.isActive {
                    _ = application.activate()
                }
            },
            scheduleExecution: { work in
                // AX presses can block until the target answers, so keep them off the main thread.
                executionQueue.asyncAfter(deadline: .now() + delay, execute: work)
            },
            execute: { item in
                executor.execute(menuItem: item)
            },
            reResolve: { path in
                application.flatMap { scanner.resolveMenuItem(path: path, in: $0) }
            },
            syntheticShortcutFallback: { shortcut in
                application.map { SyntheticShortcutSender.send(shortcut, to: $0.processIdentifier) } ?? false
            },
            completion: { [weak self] outcome in
                DispatchQueue.main.async {
                    self?.handleMenuExecutionOutcome(outcome, commandID: commandID, application: application)
                }
            }
        )

        if !didSchedule {
            paletteWindowController.close()
            reportExecutionFailure("The menu item is no longer available.")
        }
    }

    private func handleMenuExecutionOutcome(
        _ outcome: MenuCommandPerformer.Outcome,
        commandID: String,
        application: NSRunningApplication?
    ) {
        guard outcome.succeeded else {
            Self.logger.error("Menu command \(commandID, privacy: .public) failed after all fallbacks")
            reportExecutionFailure("The menu command could not be performed.")
            return
        }

        recordUsage(of: commandID)
        if outcome != .pressed, let application {
            // The cached elements were stale; rescan next time.
            menuCache.invalidate(MenuCacheKey(application: application))
        }
    }

    private func recordUsage(of commandID: String) {
        guard paletteSettingsStore.recordUsageHistory else {
            return
        }

        commandHistoryStore.recordUsage(for: commandID)
    }

    /// The palette is already closed when execution finishes; the error is kept on the view model
    /// for the next presentation to surface, and the beep gives immediate feedback.
    private func reportExecutionFailure(_ message: String) {
        paletteWindowController.viewModel.lastErrorMessage = message
        NSSound.beep()
    }

    private func confirmExecution(of command: CustomCommand) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Run “\(command.title)”?"
        alert.informativeText = "This \(displayName(for: command.kind)) command can run actions on your Mac."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Run")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func displayName(for kind: CustomCommandKind) -> String {
        switch kind {
        case .shellScript:
            return "shell"
        case .appleScript:
            return "AppleScript"
        case .open:
            return "open"
        case .shortcut:
            return "Shortcut"
        }
    }
}

/// Thread-safe cancellation flag shared between the main thread and a background scan.
final class ScanCancellation {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.withLock { cancelled }
    }

    func cancel() {
        lock.withLock { cancelled = true }
    }
}

final class FirstLaunchOnboardingStore {
    private let defaults: UserDefaults
    private let accessibilityOnboardingShownKey: String

    init(defaults: UserDefaults = .standard, keyPrefix: String = "firstLaunchOnboarding") {
        self.defaults = defaults
        accessibilityOnboardingShownKey = "\(keyPrefix).accessibilityOnboardingShown"
    }

    var shouldShowAccessibilityOnboarding: Bool {
        !defaults.bool(forKey: accessibilityOnboardingShownKey)
    }

    func markAccessibilityOnboardingShown() {
        defaults.set(true, forKey: accessibilityOnboardingShownKey)
    }
}

struct PaletteHotKeyRoutingPolicy {
    enum Action: Equatable {
        case showPalette
        case forwardShortcut
    }

    /// - Parameter targetOwnsHotKey: The target app's own menus bind the palette hotkey.
    ///   Only consulted for `.auto`, which then yields the key to the app.
    func action(for behavior: AppBehaviorRule, targetOwnsHotKey: Bool = false) -> Action {
        switch behavior {
        case .disabled:
            return .forwardShortcut
        case .auto:
            return targetOwnsHotKey ? .forwardShortcut : .showPalette
        case .enabled:
            return .showPalette
        }
    }
}
