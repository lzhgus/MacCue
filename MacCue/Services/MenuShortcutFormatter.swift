import Foundation

enum MenuShortcutFormatter {
    private static let shiftModifier = 1
    private static let optionModifier = 2
    private static let controlModifier = 4
    private static let noCommandModifier = 8
    private static let modifierSymbols: Set<Character> = ["⌘", "⇧", "⌥", "⌃"]
    private static let specialKeySymbols: [String: String] = [
        "\u{F700}": "↑",
        "\u{F701}": "↓",
        "\u{F702}": "←",
        "\u{F703}": "→",
        "\u{F704}": "F1",
        "\u{F705}": "F2",
        "\u{F706}": "F3",
        "\u{F707}": "F4",
        "\u{F708}": "F5",
        "\u{F709}": "F6",
        "\u{F70A}": "F7",
        "\u{F70B}": "F8",
        "\u{F70C}": "F9",
        "\u{F70D}": "F10",
        "\u{F70E}": "F11",
        "\u{F70F}": "F12",
        "\u{F727}": "Ins",
        "\u{F728}": "⌦",
        "\u{F729}": "↖",
        "\u{F72B}": "↘",
        "\u{F72C}": "⇞",
        "\u{F72D}": "⇟",
        "\u{F746}": "Help",
        "\u{7F}": "⌫",
        "\u{1B}": "⎋",
        "\r": "↩",
        "\t": "⇥",
        " ": "Space"
    ]

    static func format(key: String, modifiers: Int) -> String {
        var symbols = ""

        if modifiers & noCommandModifier == 0 {
            symbols += "⌘"
        }
        if modifiers & shiftModifier != 0 {
            symbols += "⇧"
        }
        if modifiers & optionModifier != 0 {
            symbols += "⌥"
        }
        if modifiers & controlModifier != 0 {
            symbols += "⌃"
        }

        return symbols + displayKey(for: key)
    }

    static func displayTokens(for shortcut: String) -> [String] {
        var tokens: [String] = []
        var key = ""

        for character in shortcut {
            if modifierSymbols.contains(character) {
                tokens.append(String(character))
            } else {
                key.append(character)
            }
        }

        if !key.isEmpty {
            tokens.append(key)
        }

        return tokens
    }

    private static func displayKey(for key: String) -> String {
        specialKeySymbols[key] ?? key.uppercased()
    }
}
