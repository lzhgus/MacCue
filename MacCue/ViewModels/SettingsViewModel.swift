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

    private let store: RulesStore
    private let historyStore: CommandHistoryStore
    private let customCommandStore: CustomCommandStore
    private let paletteSettingsStore: PaletteSettingsStore
    private let currentApplicationProvider: () -> CurrentApplicationContext?
    private let menuItemsProvider: () -> [ScannedMenuItem]
    private let accessibilityPermissionProvider: () -> Bool
    private let updateController: UpdateControlling?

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
        updateController: UpdateControlling? = nil
    ) {
        self.store = store
        self.historyStore = historyStore
        self.customCommandStore = customCommandStore
        self.paletteSettingsStore = paletteSettingsStore
        self.currentApplicationProvider = currentApplicationProvider
        self.menuItemsProvider = menuItemsProvider
        self.accessibilityPermissionProvider = accessibilityPermissionProvider
        self.updateController = updateController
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
        let menuItems = menuItemsProvider()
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
        paletteSettingsStore.setShowCheckedStatus(isEnabled)
        refresh()
    }

    func setCommandShortcutOpensSettings(_ isEnabled: Bool) {
        paletteSettingsStore.setCommandShortcutOpensSettings(isEnabled)
        refresh()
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

    private static func menuCommandID(appScope: String?, targetPath: [String]) -> String {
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
