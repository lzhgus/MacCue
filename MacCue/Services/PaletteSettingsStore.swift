import Foundation

final class PaletteSettingsStore: ObservableObject {
    @Published private(set) var showCheckedStatus: Bool
    @Published private(set) var commandShortcutOpensSettings: Bool

    private let defaults: UserDefaults
    private let showCheckedStatusKey: String
    private let commandShortcutOpensSettingsKey: String

    init(defaults: UserDefaults = .standard, keyPrefix: String = "paletteSettings") {
        self.defaults = defaults
        showCheckedStatusKey = "\(keyPrefix).showCheckedStatus"
        commandShortcutOpensSettingsKey = "\(keyPrefix).commandShortcutOpensSettings"
        showCheckedStatus = defaults.object(forKey: showCheckedStatusKey) as? Bool ?? true
        commandShortcutOpensSettings = defaults.object(forKey: commandShortcutOpensSettingsKey) as? Bool ?? false
    }

    func setShowCheckedStatus(_ isEnabled: Bool) {
        showCheckedStatus = isEnabled
        defaults.set(isEnabled, forKey: showCheckedStatusKey)
    }

    func setCommandShortcutOpensSettings(_ isEnabled: Bool) {
        commandShortcutOpensSettings = isEnabled
        defaults.set(isEnabled, forKey: commandShortcutOpensSettingsKey)
    }
}
