import AppKit

/// Applies the store side of palette in-panel actions (favorite, alias, hide, copy, duplicate,
/// delete). UI follow-ups (refresh, Settings, confirmation) are returned for the coordinator.
struct PaletteRequestHandler {
    enum Outcome: Equatable {
        case none
        /// Stores changed; rebuild the palette's commands.
        case refreshPalette
        case openSettings(tab: SettingsTab, editingCustomCommandID: String?)
        /// Ask the user before calling `deleteCustomCommand(id:)`.
        case confirmDelete(CustomCommand)
    }

    let rulesStore: RulesStore
    let customCommandStore: CustomCommandStore
    let historyStore: CommandHistoryStore
    var pasteboard: NSPasteboard = .general

    func handle(_ action: PaletteCommandAction, command: Command) -> Outcome {
        switch action {
        case .run:
            // Run is turned into an execute effect by the view model, never a request.
            return .none
        case .toggleFavorite:
            guard !command.isSubmenu else {
                return .none
            }
            let isFavorite = historyStore.rankSignals(for: command.id).isFavorite
            historyStore.setFavorite(!isFavorite, for: command.id)
            return .refreshPalette
        case .setAlias:
            // The alias editor commits through `setAliases`.
            return .none
        case .copyMenuPath:
            pasteboard.clearContents()
            pasteboard.setString(Self.menuPathString(for: command), forType: .string)
            return .none
        case .hideInApp:
            return hide(command) ? .refreshPalette : .none
        case .openSettings:
            return .openSettings(tab: .general, editingCustomCommandID: nil)
        case .editCommand:
            return .openSettings(tab: .commands, editingCustomCommandID: customCommand(for: command)?.id)
        case .duplicateCommand:
            guard let original = customCommand(for: command) else {
                return .none
            }
            customCommandStore.save(Self.duplicate(of: original))
            return .refreshPalette
        case .deleteCommand:
            return customCommand(for: command).map(Outcome.confirmDelete) ?? .none
        }
    }

    func setAliases(_ aliases: [String], for command: Command) -> Outcome {
        switch command.action {
        case .menu(let path):
            rulesStore.setMenuCommandAliasRule(appScope: command.appScope, targetPath: path, aliases: aliases)
            return .refreshPalette
        case .custom:
            guard var custom = customCommand(for: command) else {
                return .none
            }
            custom.aliases = aliases
            customCommandStore.save(custom)
            return .refreshPalette
        case .submenu:
            return .none
        }
    }

    func deleteCustomCommand(id: String) {
        customCommandStore.remove(id: id)
    }

    // MARK: - Helpers

    static func menuPathString(for command: Command) -> String {
        let path = command.menuPath.isEmpty ? [command.title] : command.menuPath
        return path.joined(separator: " › ")
    }

    static func duplicate(of command: CustomCommand) -> CustomCommand {
        CustomCommand(
            title: "\(command.title) Copy",
            kind: command.kind,
            payload: command.payload,
            appScope: command.appScope,
            aliases: [],
            isEnabled: command.isEnabled
        )
    }

    /// Hides a menu item (or a whole submenu) for the command's app. Returns `false` when the
    /// command is not a menu item or an identical rule already exists.
    private func hide(_ command: Command) -> Bool {
        let path: [String]
        let mode: MenuBlacklistMode
        switch command.action {
        case .menu(let menuPath):
            path = menuPath
            mode = .excludeSelf
        case .submenu(let menuPath):
            path = menuPath
            mode = .excludeSelfAndChildren
        case .custom:
            return false
        }

        let rules = rulesStore.menuBlacklistRules
        guard !rules.contains(where: { $0.appScope == command.appScope && $0.targetPath == path && $0.mode == mode }) else {
            return false
        }
        rulesStore.setMenuBlacklistRules(rules + [MenuBlacklistRule(appScope: command.appScope, targetPath: path, mode: mode)])
        return true
    }

    private func customCommand(for command: Command) -> CustomCommand? {
        guard command.source == .custom, case .custom(let custom) = command.action else {
            return nil
        }
        // Prefer the stored copy so edits since the palette opened are not lost.
        return customCommandStore.customCommands.first { $0.id == custom.id }
    }
}
