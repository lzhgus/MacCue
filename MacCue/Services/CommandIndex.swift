import Foundation

struct CommandIndex {
    func commands(
        from menuItems: [ScannedMenuItem],
        customCommands: [CustomCommand] = [],
        appScope: String?,
        menuBlacklistRules: [MenuBlacklistRule] = [],
        menuCommandAliasRules: [MenuCommandAliasRule] = [],
        rankSignalsForCommandID: (String) -> CommandRankSignals = { _ in CommandRankSignals() }
    ) -> [Command] {
        let menuCommands = flatten(menuItems)
            .filter { item in
                item.menuPath.count > 1 && !item.title.isEmpty && item.children.isEmpty
            }
            .filter { item in
                !isSystemAppleMenuItem(item)
            }
            .filter { item in
                !menuBlacklistRules.contains { rule in
                    rule.hides(menuPath: item.menuPath, appScope: appScope)
                }
            }
            .map { item in
                let commandID = "menu:\(appScope ?? "global"):\(item.menuPath.joined(separator: "/"))"
                return Command(
                    id: commandID,
                    source: .menu,
                    appScope: appScope,
                    title: item.title,
                    subtitle: item.menuPath.dropLast().joined(separator: " › "),
                    menuPath: item.menuPath,
                    shortcut: item.shortcut,
                    aliases: aliases(for: item.menuPath, appScope: appScope, rules: menuCommandAliasRules),
                    searchTokens: item.menuPath,
                    isEnabled: item.isEnabled,
                    isChecked: item.isChecked,
                    rankSignals: rankSignalsForCommandID(commandID),
                    action: .menu(path: item.menuPath)
                )
            }

        let customCommandModels = customCommands
            .filter { command in
                command.isEnabled && (command.appScope == nil || command.appScope == appScope)
            }
            .map { customCommand in
                let commandID = "custom:\(customCommand.id)"
                return Command(
                    id: commandID,
                    source: .custom,
                    appScope: customCommand.appScope,
                    title: customCommand.title,
                    subtitle: subtitle(for: customCommand),
                    menuPath: [],
                    shortcut: nil,
                    aliases: customCommand.aliases,
                    searchTokens: [customCommand.kind.rawValue, customCommand.payload],
                    isEnabled: customCommand.isEnabled,
                    isChecked: false,
                    rankSignals: rankSignalsForCommandID(commandID),
                    action: .custom(customCommand)
                )
            }

        return menuCommands + customCommandModels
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

    private func aliases(
        for menuPath: [String],
        appScope: String?,
        rules: [MenuCommandAliasRule]
    ) -> [String] {
        rules
            .first { rule in
                rule.matches(menuPath: menuPath, appScope: appScope)
            }?
            .aliases ?? []
    }

    private func subtitle(for command: CustomCommand) -> String {
        switch command.kind {
        case .shellScript:
            return "Shell Command"
        case .appleScript:
            return "AppleScript"
        case .open:
            return "Open"
        case .shortcut:
            return "Shortcut"
        }
    }
}
