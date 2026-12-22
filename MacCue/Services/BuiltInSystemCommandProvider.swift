import Foundation

/// Lightweight system actions and System Settings deep links. Public mechanisms only:
/// URL schemes, AppleScript via System Events / Finder, and stock command-line tools.
struct BuiltInSystemCommandProvider {
    private struct Definition {
        let id: String
        let title: String
        let kind: CustomCommandKind
        let payload: String
        let aliases: [String]
        let subtitle: String
    }

    /// Actions that are hard to undo and must be confirmed before running.
    static let confirmationRequiredCommandIDs: Set<String> = ["system:empty-trash"]

    private static let settingsPrefix = "x-apple.systempreferences:"

    private static let definitions: [Definition] = [
        Definition(
            id: "system:toggle-dark-mode",
            title: "Toggle Dark Mode",
            kind: .appleScript,
            payload: """
            tell application "System Events" to tell appearance preferences to set dark mode to not dark mode
            """,
            aliases: ["appearance", "theme", "light mode"],
            subtitle: "System Action"
        ),
        Definition(
            id: "system:toggle-hidden-files",
            title: "Toggle Hidden Files in Finder",
            kind: .shellScript,
            payload: """
            if [ "$(/usr/bin/defaults read com.apple.finder AppleShowAllFiles 2>/dev/null)" = "1" ]; then \
            /usr/bin/defaults write com.apple.finder AppleShowAllFiles -bool false; \
            else /usr/bin/defaults write com.apple.finder AppleShowAllFiles -bool true; fi; \
            /usr/bin/killall Finder
            """,
            aliases: ["show hidden files", "dotfiles"],
            subtitle: "System Action"
        ),
        Definition(
            id: "system:empty-trash",
            title: "Empty Trash",
            kind: .appleScript,
            payload: "tell application \"Finder\" to empty trash",
            aliases: ["trash", "bin"],
            subtitle: "System Action"
        ),
        Definition(
            id: "system:sleep-display",
            title: "Sleep Display",
            kind: .shellScript,
            payload: "/usr/bin/pmset displaysleepnow",
            aliases: ["screen off", "display off"],
            subtitle: "System Action"
        ),
        Definition(
            id: "system:clear-clipboard",
            title: "Clear Clipboard",
            kind: .shellScript,
            payload: "/usr/bin/pbcopy < /dev/null",
            aliases: ["pasteboard"],
            subtitle: "System Action"
        ),
        Definition(
            id: "system:lock-screen",
            title: "Lock Screen",
            kind: .appleScript,
            payload: """
            tell application "System Events" to keystroke "q" using {control down, command down}
            """,
            aliases: ["lock"],
            subtitle: "System Action"
        ),
        settings("accessibility", "Accessibility", "com.apple.preference.security?Privacy_Accessibility", ["permission"]),
        settings("privacy-security", "Privacy & Security", "com.apple.preference.security", ["privacy", "security"]),
        settings("appearance", "Appearance", "com.apple.Appearance-Settings.extension", ["theme"]),
        settings("keyboard", "Keyboard", "com.apple.Keyboard-Settings.extension", ["shortcuts"]),
        settings("displays", "Displays", "com.apple.Displays-Settings.extension", ["monitor", "resolution"]),
        settings("sound", "Sound", "com.apple.Sound-Settings.extension", ["audio", "volume"]),
        settings("network", "Network", "com.apple.Network-Settings.extension", ["wifi", "wi-fi"]),
        settings("login-items", "Login Items", "com.apple.LoginItems-Settings.extension", ["startup"]),
    ]

    private static func settings(_ id: String, _ pane: String, _ anchor: String, _ aliases: [String]) -> Definition {
        Definition(
            id: "system:settings:\(id)",
            title: "Open \(pane) Settings",
            kind: .open,
            payload: settingsPrefix + anchor,
            aliases: aliases + ["settings", "preferences"],
            subtitle: "System Settings"
        )
    }

    func commands(
        rankSignalsForCommandID: (String) -> CommandRankSignals = { _ in CommandRankSignals() }
    ) -> [Command] {
        Self.definitions.map { definition in
            Command(
                id: definition.id,
                source: .system,
                appScope: nil,
                title: definition.title,
                subtitle: definition.subtitle,
                menuPath: [],
                shortcut: nil,
                aliases: definition.aliases,
                searchTokens: [definition.subtitle],
                isEnabled: true,
                isChecked: false,
                rankSignals: rankSignalsForCommandID(definition.id),
                action: .custom(CustomCommand(
                    id: definition.id,
                    title: definition.title,
                    kind: definition.kind,
                    payload: definition.payload
                ))
            )
        }
    }
}
