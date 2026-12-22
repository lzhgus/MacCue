import Foundation

enum PaletteAppearanceMode: String, Codable, CaseIterable, Equatable {
    case system
    case light
    case dark
}

enum PaletteDensity: String, Codable, CaseIterable, Equatable {
    case comfortable
    case compact
}

/// Every palette preference, as one value for backup and restore.
struct PaletteSettingsSnapshot: Codable, Equatable {
    var showCheckedStatus: Bool
    var commandShortcutOpensSettings: Bool
    var appearanceMode: PaletteAppearanceMode
    var density: PaletteDensity
    var showMenuPaths: Bool
    var showKeyboardShortcuts: Bool
    var enableBuiltInSystemCommands: Bool
    var recordUsageHistory: Bool
}

final class PaletteSettingsStore: ObservableObject {
    @Published private(set) var showCheckedStatus: Bool
    @Published private(set) var commandShortcutOpensSettings: Bool
    @Published private(set) var appearanceMode: PaletteAppearanceMode
    @Published private(set) var density: PaletteDensity
    @Published private(set) var showMenuPaths: Bool
    @Published private(set) var showKeyboardShortcuts: Bool
    @Published private(set) var enableBuiltInSystemCommands: Bool
    @Published private(set) var recordUsageHistory: Bool

    private let defaults: UserDefaults
    private let keyPrefix: String

    init(defaults: UserDefaults = .standard, keyPrefix: String = "paletteSettings") {
        self.defaults = defaults
        self.keyPrefix = keyPrefix

        func bool(_ name: String, _ fallback: Bool) -> Bool {
            defaults.object(forKey: "\(keyPrefix).\(name)") as? Bool ?? fallback
        }

        func string(_ name: String) -> String? {
            defaults.string(forKey: "\(keyPrefix).\(name)")
        }

        showCheckedStatus = bool("showCheckedStatus", true)
        commandShortcutOpensSettings = bool("commandShortcutOpensSettings", false)
        appearanceMode = string("appearanceMode").flatMap(PaletteAppearanceMode.init(rawValue:)) ?? .system
        density = string("density").flatMap(PaletteDensity.init(rawValue:)) ?? .comfortable
        showMenuPaths = bool("showMenuPaths", true)
        showKeyboardShortcuts = bool("showKeyboardShortcuts", true)
        enableBuiltInSystemCommands = bool("enableBuiltInSystemCommands", false)
        recordUsageHistory = bool("recordUsageHistory", true)
    }

    var snapshot: PaletteSettingsSnapshot {
        PaletteSettingsSnapshot(
            showCheckedStatus: showCheckedStatus,
            commandShortcutOpensSettings: commandShortcutOpensSettings,
            appearanceMode: appearanceMode,
            density: density,
            showMenuPaths: showMenuPaths,
            showKeyboardShortcuts: showKeyboardShortcuts,
            enableBuiltInSystemCommands: enableBuiltInSystemCommands,
            recordUsageHistory: recordUsageHistory
        )
    }

    func apply(_ snapshot: PaletteSettingsSnapshot) {
        setShowCheckedStatus(snapshot.showCheckedStatus)
        setCommandShortcutOpensSettings(snapshot.commandShortcutOpensSettings)
        setAppearanceMode(snapshot.appearanceMode)
        setDensity(snapshot.density)
        setShowMenuPaths(snapshot.showMenuPaths)
        setShowKeyboardShortcuts(snapshot.showKeyboardShortcuts)
        setEnableBuiltInSystemCommands(snapshot.enableBuiltInSystemCommands)
        setRecordUsageHistory(snapshot.recordUsageHistory)
    }

    func setShowCheckedStatus(_ isEnabled: Bool) {
        showCheckedStatus = isEnabled
        persist(isEnabled, "showCheckedStatus")
    }

    func setCommandShortcutOpensSettings(_ isEnabled: Bool) {
        commandShortcutOpensSettings = isEnabled
        persist(isEnabled, "commandShortcutOpensSettings")
    }

    func setAppearanceMode(_ mode: PaletteAppearanceMode) {
        appearanceMode = mode
        persist(mode.rawValue, "appearanceMode")
    }

    func setDensity(_ density: PaletteDensity) {
        self.density = density
        persist(density.rawValue, "density")
    }

    func setShowMenuPaths(_ isEnabled: Bool) {
        showMenuPaths = isEnabled
        persist(isEnabled, "showMenuPaths")
    }

    func setShowKeyboardShortcuts(_ isEnabled: Bool) {
        showKeyboardShortcuts = isEnabled
        persist(isEnabled, "showKeyboardShortcuts")
    }

    func setEnableBuiltInSystemCommands(_ isEnabled: Bool) {
        enableBuiltInSystemCommands = isEnabled
        persist(isEnabled, "enableBuiltInSystemCommands")
    }

    func setRecordUsageHistory(_ isEnabled: Bool) {
        recordUsageHistory = isEnabled
        persist(isEnabled, "recordUsageHistory")
    }

    private func persist(_ value: Any, _ name: String) {
        defaults.set(value, forKey: "\(keyPrefix).\(name)")
    }
}
