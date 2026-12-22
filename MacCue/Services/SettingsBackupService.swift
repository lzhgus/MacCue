import Foundation

/// Versioned, self-contained export of every user-authored MacCue setting.
struct MacCueBackupPayload: Codable, Equatable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var defaultBehavior: AppBehaviorRule
    var appBehaviors: [AppBehaviorSetting]
    var menuBlacklistRules: [MenuBlacklistRule]
    var menuCommandAliasRules: [MenuCommandAliasRule]
    var customCommands: [CustomCommand]
    var paletteSettings: PaletteSettingsSnapshot
}

enum SettingsBackupError: Error, Equatable {
    case unsupportedSchemaVersion(Int)
}

final class SettingsBackupService {
    enum ImportStrategy {
        /// Imported data becomes the whole configuration.
        case replace
        /// Collections are unioned, with imported entries winning on identity conflicts;
        /// scalar preferences (default behavior, palette settings) keep their current values.
        case merge
    }

    private let rulesStore: RulesStore
    private let customCommandStore: CustomCommandStore
    private let paletteSettingsStore: PaletteSettingsStore

    init(
        rulesStore: RulesStore,
        customCommandStore: CustomCommandStore,
        paletteSettingsStore: PaletteSettingsStore
    ) {
        self.rulesStore = rulesStore
        self.customCommandStore = customCommandStore
        self.paletteSettingsStore = paletteSettingsStore
    }

    func currentPayload() -> MacCueBackupPayload {
        MacCueBackupPayload(
            schemaVersion: MacCueBackupPayload.currentSchemaVersion,
            defaultBehavior: rulesStore.defaultBehavior,
            appBehaviors: rulesStore.appBehaviorSettings,
            menuBlacklistRules: rulesStore.menuBlacklistRules,
            menuCommandAliasRules: rulesStore.menuCommandAliasRules,
            customCommands: customCommandStore.customCommands,
            paletteSettings: paletteSettingsStore.snapshot
        )
    }

    func exportJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(currentPayload())
    }

    /// Validates the whole payload before writing anything, so a bad file changes nothing.
    func importJSON(_ data: Data, strategy: ImportStrategy) throws {
        let payload = try JSONDecoder().decode(MacCueBackupPayload.self, from: data)
        guard payload.schemaVersion == MacCueBackupPayload.currentSchemaVersion else {
            throw SettingsBackupError.unsupportedSchemaVersion(payload.schemaVersion)
        }

        switch strategy {
        case .replace:
            rulesStore.setDefaultBehavior(payload.defaultBehavior)
            rulesStore.setAppBehaviorSettings(payload.appBehaviors)
            rulesStore.setMenuBlacklistRules(payload.menuBlacklistRules)
            rulesStore.setMenuCommandAliasRules(payload.menuCommandAliasRules)
            customCommandStore.replaceAll(payload.customCommands)
            paletteSettingsStore.apply(payload.paletteSettings)
        case .merge:
            rulesStore.setAppBehaviorSettings(
                Self.merge(rulesStore.appBehaviorSettings, payload.appBehaviors, by: \.bundleID)
            )
            rulesStore.setMenuBlacklistRules(
                Self.merge(rulesStore.menuBlacklistRules, payload.menuBlacklistRules) { rule in
                    // Same rule exported from another Mac has a different UUID.
                    "\(rule.appScope ?? "")\u{1F}\(rule.targetPath.joined(separator: "\u{1F}"))\u{1F}\(rule.mode.rawValue)"
                }
            )
            rulesStore.setMenuCommandAliasRules(
                Self.merge(rulesStore.menuCommandAliasRules, payload.menuCommandAliasRules, by: \.id)
            )
            customCommandStore.replaceAll(
                Self.merge(customCommandStore.customCommands, payload.customCommands, by: \.id)
            )
        }
    }

    /// Keeps `existing` order, replaces conflicting entries in place, appends new ones.
    private static func merge<Element, Key: Hashable>(
        _ existing: [Element],
        _ imported: [Element],
        by key: (Element) -> Key
    ) -> [Element] {
        var result = existing
        var positions = Dictionary(existing.enumerated().map { (key($1), $0) }, uniquingKeysWith: { first, _ in first })

        for element in imported {
            if let position = positions[key(element)] {
                result[position] = element
            } else {
                positions[key(element)] = result.count
                result.append(element)
            }
        }

        return result
    }
}
