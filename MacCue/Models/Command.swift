import Foundation

enum CommandSource: String, Codable, Equatable {
    case menu
    case custom
    case system
}

enum CommandAction: Codable, Equatable {
    case menu(path: [String])
    case custom(CustomCommand)
    /// A menu that has children; selecting it drills into that menu instead of executing.
    case submenu(path: [String])
}

struct CommandRankSignals: Codable, Equatable {
    var isFavorite: Bool
    var usageCount: Int
    var lastUsedAt: Date?

    init(isFavorite: Bool = false, usageCount: Int = 0, lastUsedAt: Date? = nil) {
        self.isFavorite = isFavorite
        self.usageCount = usageCount
        self.lastUsedAt = lastUsedAt
    }
}

struct Command: Identifiable, Codable, Equatable {
    let id: String
    let source: CommandSource
    let appScope: String?
    let title: String
    let subtitle: String?
    let menuPath: [String]
    let shortcut: String?
    let aliases: [String]
    let searchTokens: [String]
    let isEnabled: Bool
    let isChecked: Bool
    let rankSignals: CommandRankSignals
    let action: CommandAction

    var isSubmenu: Bool {
        if case .submenu = action {
            return true
        }

        return false
    }
}
