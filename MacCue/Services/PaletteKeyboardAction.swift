import AppKit

/// What the palette knows about its state when a key arrives.
struct PaletteKeyboardContext {
    /// An input method is composing text; every key belongs to the IME.
    var hasMarkedText: Bool
    /// Whether a visible command owns the given shortcut (e.g. "⌘E").
    var hasCommandForShortcut: (String) -> Bool

    /// Used when no live state is available: no composition, every shortcut is claimable.
    static let unrestricted = PaletteKeyboardContext(hasMarkedText: false, hasCommandForShortcut: { _ in true })
}

enum PaletteKeyboardAction: Equatable {
    case moveSelection(Int)
    case pageMove(Int)
    case executeSelection
    case executeShortcut(String)
    case enterSubmenu
    case exitSubmenu
    case toggleActions
    case toggleFavorite
    case openSettings
    case dismiss

    private enum KeyCode {
        static let returnKey: UInt16 = 36
        static let tab: UInt16 = 48
        static let delete: UInt16 = 51
        static let escape: UInt16 = 53
        static let enter: UInt16 = 76
        static let pageUp: UInt16 = 116
        static let pageDown: UInt16 = 121
        static let left: UInt16 = 123
        static let right: UInt16 = 124
        static let down: UInt16 = 125
        static let up: UInt16 = 126
    }

    /// Standard text-editing chords that always belong to the search field.
    private static let reservedEditingShortcuts: Set<String> = [
        "⌘A", "⌘C", "⌘V", "⌘X", "⌘Z", "⌘⇧Z", "⌥⌫", "⌘⌫", "⌥←", "⌥→", "⌘←", "⌘→",
    ]

    /// Classifies a key event. Returns `nil` when the event must reach the text field / IME untouched.
    static func action(
        for event: NSEvent,
        context: PaletteKeyboardContext = .unrestricted
    ) -> PaletteKeyboardAction? {
        guard event.type == .keyDown else {
            return nil
        }

        return action(
            keyCode: event.keyCode,
            charactersIgnoringModifiers: event.charactersIgnoringModifiers,
            modifierFlags: event.modifierFlags,
            context: context
        )
    }

    static func action(
        keyCode: UInt16,
        charactersIgnoringModifiers: String?,
        modifierFlags: NSEvent.ModifierFlags,
        context: PaletteKeyboardContext
    ) -> PaletteKeyboardAction? {
        // Never steal Return/Esc/arrows/characters from an active IME composition.
        guard !context.hasMarkedText else {
            return nil
        }

        let flags = modifierFlags.intersection([.command, .control, .option, .shift])
        let key = charactersIgnoringModifiers?.lowercased()

        switch keyCode {
        case KeyCode.escape:
            return .dismiss
        case KeyCode.returnKey, KeyCode.enter:
            return .executeSelection
        case KeyCode.tab:
            return flags.contains(.shift) ? .exitSubmenu : .enterSubmenu
        case KeyCode.down:
            return .moveSelection(1)
        case KeyCode.up:
            return .moveSelection(-1)
        case KeyCode.pageDown:
            return .pageMove(1)
        case KeyCode.pageUp:
            return .pageMove(-1)
        default:
            break
        }

        if flags == .control {
            if key == "n" {
                return .moveSelection(1)
            }
            if key == "p" {
                return .moveSelection(-1)
            }
        }

        if flags == .command {
            switch key {
            case "w":
                return .dismiss
            case "k":
                return .toggleActions
            default:
                break
            }
        }

        if flags == [.command, .shift], key == "f" {
            return .toggleFavorite
        }

        guard let shortcut = shortcut(keyCode: keyCode, key: charactersIgnoringModifiers, flags: flags),
              !reservedEditingShortcuts.contains(shortcut)
        else {
            return nil
        }

        // Plain and Shift-only input (capitals, "?", "_", ":") is text, never a command.
        guard flags.contains(.command) || flags.contains(.control) else {
            return nil
        }

        if context.hasCommandForShortcut(shortcut) {
            return .executeShortcut(shortcut)
        }

        if shortcut == "⌘," {
            return .openSettings
        }

        // No owner: hand the event back to the system instead of swallowing it.
        return nil
    }

    /// Formats the chord exactly like `MenuShortcutFormatter`, so it compares equal to scanned shortcuts.
    private static func shortcut(keyCode: UInt16, key: String?, flags: NSEvent.ModifierFlags) -> String? {
        let keyString: String
        switch keyCode {
        case KeyCode.delete:
            keyString = "\u{7F}"
        case KeyCode.left:
            keyString = "\u{F702}"
        case KeyCode.right:
            keyString = "\u{F703}"
        default:
            guard let key, !key.isEmpty else {
                return nil
            }
            keyString = key
        }

        var modifiers = 0
        if !flags.contains(.command) {
            modifiers |= 8
        }
        if flags.contains(.shift) {
            modifiers |= 1
        }
        if flags.contains(.option) {
            modifiers |= 2
        }
        if flags.contains(.control) {
            modifiers |= 4
        }

        return MenuShortcutFormatter.format(key: keyString, modifiers: modifiers)
    }
}
