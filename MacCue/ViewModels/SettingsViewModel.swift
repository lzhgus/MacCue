import AppKit
import Foundation

/// Software-update controls, abstracted so tests do not need Sparkle.
protocol UpdateControlling: AnyObject {
    var canCheckForUpdates: Bool { get }
    var automaticallyChecksForUpdates: Bool { get set }
    func checkForUpdates()
}

struct CurrentApplicationContext: Equatable {
    let name: String
    let bundleID: String
}

struct SettingsMenuRuleCandidate: Identifiable, Equatable {
    let id: String
    let title: String
    let targetPath: [String]
}

enum SettingsTab: String, CaseIterable, Identifiable, Hashable {
    case general
    case appearance
    case applications
    case commands
    case searchHistory
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .appearance: return "Appearance"
        case .applications: return "Applications"
        case .commands: return "Commands"
        case .searchHistory: return "Search & History"
        case .about: return "About"
        }
    }

    var symbolName: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "paintbrush"
        case .applications: return "macwindow"
        case .commands: return "command"
        case .searchHistory: return "clock.arrow.circlepath"
        case .about: return "info.circle"
        }
    }
}

/// Editable copy of a custom command for the editor sheet.
struct CommandEditorDraft: Identifiable, Equatable {
    /// `nil` for a new command.
    var id: String?
    var title = ""
    var kind: CustomCommandKind = .shellScript
    var payload = ""
    var aliases = ""
    var usesCurrentApplication = false
    var isEnabled = true
    /// The app an existing command is limited to. Kept as-is on save, so editing never depends
    /// on (or silently switches to) whichever app happens to be frontmost.
    var existingAppScope: String?

    init() {}

    init(command: CustomCommand) {
        id = command.id
        title = command.title
        kind = command.kind
        payload = command.payload
        aliases = command.aliases.joined(separator: ", ")
        usesCurrentApplication = command.appScope != nil
        isEnabled = command.isEnabled
        existingAppScope = command.appScope
    }

    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !payload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The app "Only in…" refers to: the command's own app, else the current app.
    func scopeBundleID(currentBundleID: String?) -> String? {
        existingAppScope ?? currentBundleID
    }

    func canSave(currentBundleID: String?) -> Bool {
        !usesCurrentApplication || scopeBundleID(currentBundleID: currentBundleID) != nil
    }

    /// `nil` when the draft is invalid or asks for an app scope it cannot resolve.
    func makeCommand(currentBundleID: String?) -> CustomCommand? {
        guard isValid, canSave(currentBundleID: currentBundleID) else {
            return nil
        }
        return CustomCommand(
            id: id ?? UUID().uuidString,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            kind: kind,
            payload: payload.trimmingCharacters(in: .whitespacesAndNewlines),
            appScope: usesCurrentApplication ? scopeBundleID(currentBundleID: currentBundleID) : nil,
            aliases: aliases
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty },
            isEnabled: isEnabled
        )
    }
}

/// Result of a backup import or export, shown inline in Settings.
struct SettingsBackupResult: Equatable {
    let isError: Bool
    let message: String
}

struct SettingsMenuCommandSetting: Identifiable, Equatable {
    let id: String
    let title: String
    let targetPath: [String]
    let aliases: [String]
    let isFavorite: Bool
}

final class SettingsViewModel: ObservableObject {
    @Published private(set) var currentApplication: CurrentApplicationContext?
    @Published private(set) var defaultBehavior: AppBehaviorRule = .enabled
    @Published private(set) var currentBehavior: AppBehaviorRule = .enabled
    @Published private(set) var appBehaviorSettings: [AppBehaviorSetting] = []
    @Published private(set) var menuBlacklistRules: [MenuBlacklistRule] = []
    @Published private(set) var menuRuleCandidates: [SettingsMenuRuleCandidate] = []
    @Published private(set) var menuCommandSettings: [SettingsMenuCommandSetting] = []
    @Published private(set) var customCommands: [CustomCommand] = []
    @Published private(set) var commandHistoryEntries: [CommandHistoryEntry] = []
    @Published private(set) var showCheckedStatus = true
    @Published private(set) var commandShortcutOpensSettings = false
    @Published private(set) var isAccessibilityTrusted = false
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecksForUpdates = false
    @Published private(set) var appearanceMode: PaletteAppearanceMode = .system
    @Published private(set) var density: PaletteDensity = .comfortable
    @Published private(set) var showMenuPaths = true
    @Published private(set) var showKeyboardShortcuts = true
    @Published private(set) var enableBuiltInSystemCommands = false
    @Published private(set) var recordUsageHistory = true
    @Published private(set) var launchAtLoginEnabled = false
    @Published private(set) var launchAtLoginRequiresApproval = false
    @Published private(set) var launchAtLoginError: String?
    @Published private(set) var hotKeyDescription: String?
    /// Menu items in the current app that already use the palette hotkey.
    @Published private(set) var hotKeyConflicts: [String] = []
    @Published private(set) var backupResult: SettingsBackupResult?
    @Published var selectedTab: SettingsTab = .general
    /// Custom command the Commands tab should open in its editor (set by palette "Edit Command…").
    @Published var editingCustomCommandID: String?

    private let store: RulesStore
    private let historyStore: CommandHistoryStore
    private let customCommandStore: CustomCommandStore
    private let paletteSettingsStore: PaletteSettingsStore
    private let currentApplicationProvider: () -> CurrentApplicationContext?
    private var menuItems: [ScannedMenuItem]
    private let accessibilityPermissionProvider: () -> Bool
    private let updateController: UpdateControlling?
    private let launchAtLoginService: LaunchAtLoginService
    private let backupService: SettingsBackupService
    private let hotKeyDescriptionProvider: () -> String?
    private let resetAccessibilityHandler: (@escaping (Bool) -> Void) -> Void
    private let hotKeyConflictDetector = HotKeyConflictDetector()

    init(
        store: RulesStore = RulesStore(),
        currentApplicationProvider: @escaping () -> CurrentApplicationContext? = {
            guard let application = NSWorkspace.shared.frontmostApplication,
                  let bundleID = application.bundleIdentifier
            else {
                return nil
            }

            return CurrentApplicationContext(
                name: application.localizedName ?? bundleID,
                bundleID: bundleID
            )
        },
        menuItemsProvider: @escaping () -> [ScannedMenuItem] = { [] },
        accessibilityPermissionProvider: @escaping () -> Bool = {
            AccessibilityPermissionService().isTrusted
        },
        historyStore: CommandHistoryStore = CommandHistoryStore(),
        customCommandStore: CustomCommandStore = CustomCommandStore(),
        paletteSettingsStore: PaletteSettingsStore = PaletteSettingsStore(),
        updateController: UpdateControlling? = nil,
        launchAtLoginService: LaunchAtLoginService = LaunchAtLoginService(),
        backupService: SettingsBackupService? = nil,
        hotKeyDescriptionProvider: @escaping () -> String? = { HotKeyManager.togglePaletteShortcutDescription() },
        resetAccessibilityHandler: @escaping (@escaping (Bool) -> Void) -> Void = { completion in
            AccessibilityPermissionService().resetAccessibilityPermission(completion: completion)
        },
        initialTab: SettingsTab = .general,
        editingCustomCommandID: String? = nil
    ) {
        self.store = store
        self.historyStore = historyStore
        self.customCommandStore = customCommandStore
        self.paletteSettingsStore = paletteSettingsStore
        self.currentApplicationProvider = currentApplicationProvider
        self.menuItems = menuItemsProvider()
        self.accessibilityPermissionProvider = accessibilityPermissionProvider
        self.updateController = updateController
        self.launchAtLoginService = launchAtLoginService
        self.backupService = backupService ?? SettingsBackupService(
            rulesStore: store,
            customCommandStore: customCommandStore,
            paletteSettingsStore: paletteSettingsStore
        )
        self.hotKeyDescriptionProvider = hotKeyDescriptionProvider
        self.resetAccessibilityHandler = resetAccessibilityHandler
        self.selectedTab = initialTab
        self.editingCustomCommandID = editingCustomCommandID
        refresh()
    }

    func refresh() {
        isAccessibilityTrusted = accessibilityPermissionProvider()
        currentApplication = currentApplicationProvider()
        defaultBehavior = store.defaultBehavior
        if let bundleID = currentApplication?.bundleID {
            currentBehavior = store.behavior(for: bundleID)
        } else {
            currentBehavior = defaultBehavior
        }
        appBehaviorSettings = store.appBehaviorSettings
        menuBlacklistRules = store.menuBlacklistRules
        customCommands = customCommandStore.customCommands
        commandHistoryEntries = historyStore.entries()
        showCheckedStatus = paletteSettingsStore.showCheckedStatus
        commandShortcutOpensSettings = paletteSettingsStore.commandShortcutOpensSettings
        canCheckForUpdates = updateController?.canCheckForUpdates ?? false
        automaticallyChecksForUpdates = updateController?.automaticallyChecksForUpdates ?? false
        appearanceMode = paletteSettingsStore.appearanceMode
        density = paletteSettingsStore.density
        showMenuPaths = paletteSettingsStore.showMenuPaths
        showKeyboardShortcuts = paletteSettingsStore.showKeyboardShortcuts
        enableBuiltInSystemCommands = paletteSettingsStore.enableBuiltInSystemCommands
        recordUsageHistory = paletteSettingsStore.recordUsageHistory
        launchAtLoginEnabled = launchAtLoginService.isEnabled
        launchAtLoginRequiresApproval = launchAtLoginService.requiresApproval
        refreshHotKeyConflicts()
        menuRuleCandidates = makeMenuRuleCandidates(
            from: menuItems,
            appScope: currentApplication?.bundleID,
            existingRules: menuBlacklistRules
        )
        menuCommandSettings = makeMenuCommandSettings(
            from: menuItems,
            appScope: currentApplication?.bundleID,
            aliasRules: store.menuCommandAliasRules
        )
    }

    /// Swaps in menus scanned after the window opened (Settings never scans on the main thread).
    func replaceMenuItems(_ items: [ScannedMenuItem]) {
        menuItems = items
        refresh()
    }

    func refreshHotKeyConflicts() {
        hotKeyDescription = hotKeyDescriptionProvider()
        guard let hotKeyDescription else {
            hotKeyConflicts = []
            return
        }
        hotKeyConflicts = hotKeyConflictDetector
            .conflicts(for: hotKeyDescription, in: menuItems)
            .map { $0.menuPath.joined(separator: " › ") }
    }

    // MARK: Palette appearance & search

    // Preference setters write one store value and publish one property. A full `refresh()`
    // would republish every field, and controls re-sending an unchanged value must be a no-op.

    func setAppearanceMode(_ mode: PaletteAppearanceMode) {
        guard mode != appearanceMode else {
            return
        }
        paletteSettingsStore.setAppearanceMode(mode)
        appearanceMode = mode
    }

    func setDensity(_ newDensity: PaletteDensity) {
        guard newDensity != density else {
            return
        }
        paletteSettingsStore.setDensity(newDensity)
        density = newDensity
    }

    func setShowMenuPaths(_ isEnabled: Bool) {
        guard isEnabled != showMenuPaths else {
            return
        }
        paletteSettingsStore.setShowMenuPaths(isEnabled)
        showMenuPaths = isEnabled
    }

    func setShowKeyboardShortcuts(_ isEnabled: Bool) {
        guard isEnabled != showKeyboardShortcuts else {
            return
        }
        paletteSettingsStore.setShowKeyboardShortcuts(isEnabled)
        showKeyboardShortcuts = isEnabled
    }

    func setEnableBuiltInSystemCommands(_ isEnabled: Bool) {
        guard isEnabled != enableBuiltInSystemCommands else {
            return
        }
        paletteSettingsStore.setEnableBuiltInSystemCommands(isEnabled)
        enableBuiltInSystemCommands = isEnabled
    }

    func setRecordUsageHistory(_ isEnabled: Bool) {
        guard isEnabled != recordUsageHistory else {
            return
        }
        paletteSettingsStore.setRecordUsageHistory(isEnabled)
        recordUsageHistory = isEnabled
    }

    // MARK: Launch at login & accessibility

    func setLaunchAtLogin(_ isEnabled: Bool) {
        do {
            try launchAtLoginService.setEnabled(isEnabled)
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        refresh()
    }

    func resetAccessibilityPermission() {
        resetAccessibilityHandler { [weak self] _ in
            self?.refresh()
        }
    }

    // MARK: Backup

    func exportBackup(to url: URL) {
        do {
            try backupService.exportJSON().write(to: url, options: .atomic)
            backupResult = SettingsBackupResult(isError: false, message: "Exported settings to \(url.lastPathComponent).")
        } catch {
            backupResult = SettingsBackupResult(isError: true, message: "Export failed: \(error.localizedDescription)")
        }
    }

    func importBackup(from url: URL, strategy: SettingsBackupService.ImportStrategy) {
        do {
            let data = try Data(contentsOf: url)
            try backupService.importJSON(data, strategy: strategy)
            let verb = strategy == .merge ? "Merged" : "Restored"
            backupResult = SettingsBackupResult(isError: false, message: "\(verb) settings from \(url.lastPathComponent).")
        } catch SettingsBackupError.unsupportedSchemaVersion(let version) {
            backupResult = SettingsBackupResult(isError: true, message: "This backup uses an unsupported format (version \(version)).")
        } catch is DecodingError {
            backupResult = SettingsBackupResult(isError: true, message: "This file is not a MacCue backup.")
        } catch {
            backupResult = SettingsBackupResult(isError: true, message: "Import failed: \(error.localizedDescription)")
        }
        refresh()
    }

    // MARK: Behavior

    func setDefaultBehavior(_ behavior: AppBehaviorRule) {
        store.setDefaultBehavior(behavior)
        refresh()
    }

    func setBehaviorForCurrentApplication(_ behavior: AppBehaviorRule) {
        guard let bundleID = currentApplication?.bundleID else {
            return
        }

        store.setBehavior(behavior, for: bundleID)
        refresh()
    }

    func setBehavior(_ behavior: AppBehaviorRule, for bundleID: String) {
        store.setBehavior(behavior, for: bundleID)
        refresh()
    }

    func removeBehavior(for bundleID: String) {
        store.removeBehavior(for: bundleID)
        refresh()
    }

    func addBlacklistRuleForCurrentApplication(path: String, mode: MenuBlacklistMode) {
        guard let bundleID = currentApplication?.bundleID else {
            return
        }

        let pathComponents = path
            .split(separator: ">")
            .map { component in
                component.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { component in
                !component.isEmpty
            }

        guard !pathComponents.isEmpty else {
            return
        }

        var rules = store.menuBlacklistRules
        rules.append(
            MenuBlacklistRule(
                appScope: bundleID,
                targetPath: pathComponents,
                mode: mode
            )
        )
        store.setMenuBlacklistRules(rules)
        refresh()
    }

    func addBlacklistRuleForCurrentApplication(candidateID: String, mode: MenuBlacklistMode) {
        guard let candidate = menuRuleCandidates.first(where: { $0.id == candidateID }) else {
            return
        }

        addBlacklistRuleForCurrentApplication(
            path: candidate.targetPath.joined(separator: " > "),
            mode: mode
        )
    }

    func removeBlacklistRule(id: String) {
        let rules = store.menuBlacklistRules.filter { rule in
            rule.id != id
        }
        store.setMenuBlacklistRules(rules)
        refresh()
    }

    func clearHistory() {
        historyStore.clear()
        refresh()
    }

    func setMenuCommandAliases(candidateID: String, aliases: [String]) {
        guard let appScope = currentApplication?.bundleID,
              let setting = menuCommandSettings.first(where: { $0.id == candidateID })
        else {
            return
        }

        store.setMenuCommandAliasRule(
            appScope: appScope,
            targetPath: setting.targetPath,
            aliases: aliases
        )
        refresh()
    }

    func setMenuCommandFavorite(candidateID: String, isFavorite: Bool) {
        guard let appScope = currentApplication?.bundleID,
              let setting = menuCommandSettings.first(where: { $0.id == candidateID })
        else {
            return
        }

        historyStore.setFavorite(
            isFavorite,
            for: Self.menuCommandID(appScope: appScope, targetPath: setting.targetPath)
        )
        refresh()
    }

    func setShowCheckedStatus(_ isEnabled: Bool) {
        guard isEnabled != showCheckedStatus else {
            return
        }
        paletteSettingsStore.setShowCheckedStatus(isEnabled)
        showCheckedStatus = isEnabled
    }

    func setCommandShortcutOpensSettings(_ isEnabled: Bool) {
        guard isEnabled != commandShortcutOpensSettings else {
            return
        }
        paletteSettingsStore.setCommandShortcutOpensSettings(isEnabled)
        commandShortcutOpensSettings = isEnabled
    }

    func checkForUpdates() {
        updateController?.checkForUpdates()
    }

    func setAutomaticallyChecksForUpdates(_ isEnabled: Bool) {
        updateController?.automaticallyChecksForUpdates = isEnabled
        refresh()
    }

    func saveCustomCommand(_ command: CustomCommand) {
        customCommandStore.save(command)
        refresh()
    }

    @discardableResult
    func updateCustomCommand(
        id: String,
        title: String,
        kind: CustomCommandKind,
        payload: String,
        aliases: [String],
        usesCurrentApplication: Bool,
        isEnabled: Bool
    ) -> Bool {
        guard customCommands.contains(where: { $0.id == id }) else {
            return false
        }

        let appScope: String?
        if usesCurrentApplication {
            guard let bundleID = currentApplication?.bundleID else {
                return false
            }
            appScope = bundleID
        } else {
            appScope = nil
        }

        saveCustomCommand(
            CustomCommand(
                id: id,
                title: title,
                kind: kind,
                payload: payload,
                appScope: appScope,
                aliases: aliases,
                isEnabled: isEnabled
            )
        )
        return true
    }

    @discardableResult
    func saveCustomCommand(
        title: String,
        kind: CustomCommandKind,
        payload: String,
        aliases: [String],
        usesCurrentApplication: Bool,
        isEnabled: Bool
    ) -> Bool {
        let appScope: String?
        if usesCurrentApplication {
            guard let bundleID = currentApplication?.bundleID else {
                return false
            }
            appScope = bundleID
        } else {
            appScope = nil
        }

        saveCustomCommand(
            CustomCommand(
                title: title,
                kind: kind,
                payload: payload,
                appScope: appScope,
                aliases: aliases,
                isEnabled: isEnabled
            )
        )
        return true
    }

    /// Saves the editor sheet. Returns `false` (and saves nothing) when the draft cannot be saved.
    @discardableResult
    func saveCustomCommand(from draft: CommandEditorDraft) -> Bool {
        guard let command = draft.makeCommand(currentBundleID: currentApplication?.bundleID) else {
            return false
        }
        saveCustomCommand(command)
        return true
    }

    func duplicateCustomCommand(id: String) {
        guard let original = customCommands.first(where: { $0.id == id }) else {
            return
        }
        saveCustomCommand(PaletteRequestHandler.duplicate(of: original))
    }

    func setCustomCommandEnabled(id: String, isEnabled: Bool) {
        guard var command = customCommands.first(where: { $0.id == id }) else {
            return
        }
        command.isEnabled = isEnabled
        saveCustomCommand(command)
    }

    func removeCustomCommand(id: String) {
        customCommandStore.remove(id: id)
        refresh()
    }

    private func makeMenuRuleCandidates(
        from items: [ScannedMenuItem],
        appScope: String?,
        existingRules: [MenuBlacklistRule]
    ) -> [SettingsMenuRuleCandidate] {
        flatten(items)
            .filter { item in
                !item.menuPath.isEmpty && !isSystemAppleMenuItem(item)
            }
            .filter { item in
                !existingRules.contains { rule in
                    rule.appScope == appScope && rule.targetPath == item.menuPath
                }
            }
            .map { item in
                SettingsMenuRuleCandidate(
                    id: item.menuPath.joined(separator: "\u{1F}"),
                    title: item.menuPath.joined(separator: " > "),
                    targetPath: item.menuPath
                )
            }
    }

    private func makeMenuCommandSettings(
        from items: [ScannedMenuItem],
        appScope: String?,
        aliasRules: [MenuCommandAliasRule]
    ) -> [SettingsMenuCommandSetting] {
        flatten(items)
            .filter { item in
                item.menuPath.count > 1 && !item.title.isEmpty && item.children.isEmpty
            }
            .filter { item in
                !isSystemAppleMenuItem(item)
            }
            .map { item in
                let commandID = Self.menuCommandID(appScope: appScope, targetPath: item.menuPath)
                let aliases = aliasRules
                    .first { rule in
                        rule.matches(menuPath: item.menuPath, appScope: appScope)
                    }?
                    .aliases ?? []
                return SettingsMenuCommandSetting(
                    id: item.menuPath.joined(separator: "\u{1F}"),
                    title: item.menuPath.joined(separator: " > "),
                    targetPath: item.menuPath,
                    aliases: aliases,
                    isFavorite: historyStore.rankSignals(for: commandID).isFavorite
                )
            }
    }

    static func menuCommandID(appScope: String?, targetPath: [String]) -> String {
        "menu:\(appScope ?? "global"):\(targetPath.joined(separator: "/"))"
    }

    private func flatten(_ items: [ScannedMenuItem]) -> [ScannedMenuItem] {
        items.flatMap { item in
            [item] + flatten(item.children)
        }
    }

    private func isSystemAppleMenuItem(_ item: ScannedMenuItem) -> Bool {
        guard let topLevelMenu = item.menuPath.first else {
            return false
        }

        return topLevelMenu == "Apple" || topLevelMenu == ""
    }
}
