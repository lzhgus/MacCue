import Foundation

struct PaletteShortcutRoutingPolicy {
    enum Action: Equatable {
        case executeShortcut(String)
    }

    func action(for shortcut: String, commandShortcutOpensSettings: Bool) -> Action {
        return .executeShortcut(shortcut)
    }
}
