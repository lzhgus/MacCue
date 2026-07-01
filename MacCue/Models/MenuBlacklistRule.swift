import Foundation

enum MenuBlacklistMode: String, Codable, CaseIterable, Hashable {
    case excludeSelf
    case excludeChildren
    case excludeSelfAndChildren
}

struct MenuBlacklistRule: Identifiable, Codable, Equatable {
    let id: String
    var appScope: String?
    var targetPath: [String]
    var mode: MenuBlacklistMode

    init(
        id: String = UUID().uuidString,
        appScope: String?,
        targetPath: [String],
        mode: MenuBlacklistMode
    ) {
        self.id = id
        self.appScope = appScope
        self.targetPath = targetPath
        self.mode = mode
    }

    func hides(menuPath: [String], appScope currentAppScope: String?) -> Bool {
        if let appScope, appScope != currentAppScope {
            return false
        }

        switch mode {
        case .excludeSelf:
            return menuPath == targetPath
        case .excludeChildren:
            return menuPath.hasPrefix(targetPath) && menuPath.count > targetPath.count
        case .excludeSelfAndChildren:
            return menuPath.hasPrefix(targetPath)
        }
    }
}

struct MenuCommandAliasRule: Identifiable, Codable, Equatable {
    var id: String {
        Self.id(appScope: appScope, targetPath: targetPath)
    }

    var appScope: String?
    var targetPath: [String]
    var aliases: [String]

    static func id(appScope: String?, targetPath: [String]) -> String {
        "\(appScope ?? "global"):\(targetPath.joined(separator: "\u{1F}"))"
    }

    func matches(menuPath: [String], appScope currentAppScope: String?) -> Bool {
        appScope == currentAppScope && targetPath == menuPath
    }
}

private extension Array where Element: Equatable {
    func hasPrefix(_ prefix: [Element]) -> Bool {
        guard prefix.count <= count else {
            return false
        }

        for (index, item) in prefix.enumerated() {
            guard self[index] == item else {
                return false
            }
        }

        return true
    }
}
