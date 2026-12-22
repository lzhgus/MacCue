import Foundation

struct RulesStore {
    private enum Keys {
        static let appBehaviors = "rules.appBehaviors"
        static let defaultAppBehavior = "rules.defaultAppBehavior"
        static let menuBlacklistRules = "rules.menuBlacklistRules"
        static let menuCommandAliasRules = "rules.menuCommandAliasRules"
    }

    private let defaults: UserDefaults
    /// Reference type, so copies of this struct share one cache.
    private let cache = DecodedDefaultsCache()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var menuBlacklistRules: [MenuBlacklistRule] {
        load([MenuBlacklistRule].self, key: Keys.menuBlacklistRules) ?? []
    }

    var menuCommandAliasRules: [MenuCommandAliasRule] {
        load([MenuCommandAliasRule].self, key: Keys.menuCommandAliasRules) ?? []
    }

    var defaultBehavior: AppBehaviorRule {
        load(AppBehaviorRule.self, key: Keys.defaultAppBehavior) ?? .enabled
    }

    var appBehaviorSettings: [AppBehaviorSetting] {
        appBehaviors
            .map { bundleID, behavior in
                AppBehaviorSetting(bundleID: bundleID, behavior: behavior)
            }
            .sorted { lhs, rhs in
                lhs.bundleID.localizedCaseInsensitiveCompare(rhs.bundleID) == .orderedAscending
            }
    }

    func behavior(for bundleID: String) -> AppBehaviorRule {
        appBehaviors[bundleID] ?? defaultBehavior
    }

    func setDefaultBehavior(_ behavior: AppBehaviorRule) {
        save(behavior, key: Keys.defaultAppBehavior)
    }

    func setBehavior(_ behavior: AppBehaviorRule, for bundleID: String) {
        var behaviors = appBehaviors
        if behavior == defaultBehavior {
            behaviors.removeValue(forKey: bundleID)
        } else {
            behaviors[bundleID] = behavior
        }
        save(behaviors, key: Keys.appBehaviors)
    }

    func setAppBehaviorSettings(_ settings: [AppBehaviorSetting]) {
        let behaviors = Dictionary(settings.map { ($0.bundleID, $0.behavior) }, uniquingKeysWith: { _, last in last })
        save(behaviors, key: Keys.appBehaviors)
    }

    func removeBehavior(for bundleID: String) {
        var behaviors = appBehaviors
        behaviors.removeValue(forKey: bundleID)
        save(behaviors, key: Keys.appBehaviors)
    }

    func setMenuBlacklistRules(_ rules: [MenuBlacklistRule]) {
        save(rules, key: Keys.menuBlacklistRules)
    }

    func setMenuCommandAliasRules(_ rules: [MenuCommandAliasRule]) {
        save(rules, key: Keys.menuCommandAliasRules)
    }

    func setMenuCommandAliasRule(appScope: String?, targetPath: [String], aliases: [String]) {
        let normalizedAliases = normalizeAliases(aliases)
        var rules = menuCommandAliasRules.filter { rule in
            !rule.matches(menuPath: targetPath, appScope: appScope)
        }

        if !normalizedAliases.isEmpty {
            rules.append(
                MenuCommandAliasRule(
                    appScope: appScope,
                    targetPath: targetPath,
                    aliases: normalizedAliases
                )
            )
        }

        setMenuCommandAliasRules(rules)
    }

    func aliases(forMenuPath menuPath: [String], appScope: String?) -> [String] {
        menuCommandAliasRules
            .first { rule in
                rule.matches(menuPath: menuPath, appScope: appScope)
            }?
            .aliases ?? []
    }

    private var appBehaviors: [String: AppBehaviorRule] {
        load([String: AppBehaviorRule].self, key: Keys.appBehaviors) ?? [:]
    }

    private func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        cache.value(type, forKey: key, in: defaults)
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        cache.set(value, forKey: key, in: defaults)
    }

    private func normalizeAliases(_ aliases: [String]) -> [String] {
        var seen = Set<String>()
        return aliases.compactMap { alias in
            let trimmedAlias = alias.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedAlias.isEmpty else {
                return nil
            }

            let key = trimmedAlias.lowercased()
            guard seen.insert(key).inserted else {
                return nil
            }

            return trimmedAlias
        }
    }
}
