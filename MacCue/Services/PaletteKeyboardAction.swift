import AppKit

enum PaletteKeyboardAction: Equatable {
    case moveSelection(Int)
    case executeSelection
    case executeShortcut(String)
    case dismiss

    static func action(for event: NSEvent) -> PaletteKeyboardAction? {
        guard event.type == .keyDown else {
            return nil
        }

        let key = event.charactersIgnoringModifiers?.lowercased()
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])

        if flags.contains(.command), key == "w" {
            return .dismiss
        }

        if event.keyCode == 53 {
            return .dismiss
        }

        if event.keyCode == 36 || event.keyCode == 76 {
            return .executeSelection
        }

        if event.keyCode == 125 {
            return .moveSelection(1)
        }
        if event.keyCode == 126 {
            return .moveSelection(-1)
        }

        if flags == .control {
            if key == "n" {
                return .moveSelection(1)
            }
            if key == "p" {
                return .moveSelection(-1)
            }
        }

        if let shortcut = shortcut(for: key, flags: flags) {
            return .executeShortcut(shortcut)
        }

        return nil
    }

    private static func shortcut(for key: String?, flags: NSEvent.ModifierFlags) -> String? {
        guard let key, !key.isEmpty, !flags.isEmpty else {
            return nil
        }

        var symbols = ""
        if flags.contains(.command) {
            symbols += "⌘"
        }
        if flags.contains(.shift) {
            symbols += "⇧"
        }
        if flags.contains(.option) {
            symbols += "⌥"
        }
        if flags.contains(.control) {
            symbols += "⌃"
        }

        return symbols + key.uppercased()
    }
}
