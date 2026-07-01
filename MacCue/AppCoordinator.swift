import AppKit

final class AppCoordinator {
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
    private let firstLaunchOnboardingStore = FirstLaunchOnboardingStore()

    private var statusItem: NSStatusItem?
    private var currentApplication: NSRunningApplication?
    private var currentMenuItems: [ScannedMenuItem] = []

    private lazy var paletteWindowController = PaletteWindowController(
        settingsStore: paletteSettingsStore,
        onExecute: { [weak self] command in
            self?.execute(command)
        }
    )

    func start() {
        configureStatusItem()
        frontmostAppMonitor.start()
        hotKeyManager.onTogglePalette = { [weak self] in
            self?.showPalette()
        }
        hotKeyManager.start()
        showFirstLaunchOnboardingIfNeeded()
    }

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

    private func showPalette() {
        if shouldForwardPaletteHotKeyToFrontmostApplication() {
            paletteWindowController.close()
            hotKeyManager.forwardTogglePaletteShortcut()
            return
        }

        let commands = loadCommandsForFrontmostApplication()
        let appName = currentApplication?.localizedName ?? currentApplication?.bundleIdentifier
        let appIcon = currentApplication?.icon
        let targetIdentifier = targetIdentifier(for: currentApplication)
        NSApp.activate(ignoringOtherApps: true)
        paletteWindowController.presentOrToggle(
            commands: commands,
            appName: appName,
            appIcon: appIcon,
            targetIdentifier: targetIdentifier
        )
    }

    private func shouldForwardPaletteHotKeyToFrontmostApplication() -> Bool {
        guard
            accessibilityPermissionService.isTrusted,
            let application = frontmostAppMonitor.frontmostApplication(),
            let bundleID = application.bundleIdentifier
        else {
            return false
        }

        return paletteHotKeyRoutingPolicy.action(for: rulesStore.behavior(for: bundleID)) == .forwardShortcut
    }

    private func showSettings() {
        let targetApplication = frontmostAppMonitor.frontmostApplication()
        let targetMenuItems = menuItemsForSettingsTarget(targetApplication)
        let context = currentApplicationContext(for: targetApplication)
        let viewModel = SettingsViewModel(
            store: rulesStore,
            currentApplicationProvider: { context },
            menuItemsProvider: { targetMenuItems },
            accessibilityPermissionProvider: { [accessibilityPermissionService] in
                accessibilityPermissionService.isTrusted
            },
            historyStore: commandHistoryStore,
            customCommandStore: customCommandStore,
            paletteSettingsStore: paletteSettingsStore
        )

        NSApp.activate(ignoringOtherApps: true)
        SettingsWindowController.shared.showWindow(viewModel: viewModel)
    }

    private func showFirstLaunchOnboardingIfNeeded() {
        guard !accessibilityPermissionService.isTrusted,
              firstLaunchOnboardingStore.shouldShowAccessibilityOnboarding
        else {
            return
        }

        firstLaunchOnboardingStore.markAccessibilityOnboardingShown()
        DispatchQueue.main.async { [weak self] in
            self?.showSettings()
        }
    }

    @objc private func openPalette() {
        showPalette()
    }

    @objc private func openSettings() {
        showSettings()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func loadCommandsForFrontmostApplication() -> [Command] {
        guard accessibilityPermissionService.isTrusted else {
            currentApplication = nil
            currentMenuItems = []
            return [accessibilityCommand()]
        }

        guard let application = frontmostAppMonitor.frontmostApplication() else {
            currentApplication = nil
            currentMenuItems = []
            return []
        }

        let bundleID = application.bundleIdentifier
        if let bundleID, rulesStore.behavior(for: bundleID) == .disabled {
            currentApplication = nil
            currentMenuItems = []
            return []
        }

        currentApplication = application
        let cacheKey = MenuCacheKey(application: application)
        if let cachedMenuItems = menuCache.items(for: cacheKey) {
            currentMenuItems = cachedMenuItems
        } else {
            currentMenuItems = menuScanner.scan(application: application)
            menuCache.store(currentMenuItems, for: cacheKey)
        }

        return commandIndex.commands(
            from: currentMenuItems,
            customCommands: customCommandStore.customCommands,
            appScope: bundleID,
            menuBlacklistRules: rulesStore.menuBlacklistRules,
            menuCommandAliasRules: rulesStore.menuCommandAliasRules,
            rankSignalsForCommandID: { [commandHistoryStore] commandID in
                commandHistoryStore.rankSignals(for: commandID)
            }
        )
    }

    private func targetIdentifier(for application: NSRunningApplication?) -> String? {
        guard let application else {
            return nil
        }

        return "\(application.bundleIdentifier ?? "unknown"):\(application.processIdentifier)"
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

    private func menuItemsForSettingsTarget(_ application: NSRunningApplication?) -> [ScannedMenuItem] {
        guard accessibilityPermissionService.isTrusted, let application else {
            return []
        }

        let cacheKey = MenuCacheKey(application: application)
        if let cachedMenuItems = menuCache.items(for: cacheKey) {
            return cachedMenuItems
        }

        let menuItems = menuScanner.scan(application: application)
        menuCache.store(menuItems, for: cacheKey)
        return menuItems
    }

    private func accessibilityCommand() -> Command {
        let command = CustomCommand(
            title: "Open Accessibility Settings",
            kind: .open,
            payload: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
            aliases: ["permission", "accessibility", "privacy"]
        )

        return Command(
            id: "custom.accessibility",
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
        switch command.action {
        case .custom(let customCommand):
            guard confirmExecutionIfNeeded(for: customCommand) else {
                paletteWindowController.close()
                return
            }

            try? commandExecutor.execute(customCommand: customCommand)
            commandHistoryStore.recordUsage(for: command.id)
            paletteWindowController.close()
        case .menu(let path):
            let didPerform = menuCommandPerformer.perform(
                path: path,
                in: currentMenuItems,
                prepareTargetApplication: { [weak self] in
                    self?.paletteWindowController.close()
                    self?.currentApplication?.activate()
                },
                scheduleExecution: { execution in
                    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(200), execute: execution)
                },
                execute: { [commandExecutor] item in
                    commandExecutor.execute(menuItem: item)
                }
            )

            if didPerform {
                commandHistoryStore.recordUsage(for: command.id)
            } else {
                paletteWindowController.close()
            }
        }
    }

    private func confirmExecutionIfNeeded(for command: CustomCommand) -> Bool {
        guard CustomCommandExecutionPolicy.requiresConfirmation(for: command) else {
            return true
        }

        let alert = NSAlert()
        alert.messageText = "Run “\(command.title)”?"
        alert.informativeText = "This \(displayName(for: command.kind)) command can run actions on your Mac."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Run")
        alert.addButton(withTitle: "Cancel")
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

    func action(for behavior: AppBehaviorRule) -> Action {
        behavior == .disabled ? .forwardShortcut : .showPalette
    }
}
