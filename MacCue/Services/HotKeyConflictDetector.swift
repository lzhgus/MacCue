import Foundation

/// Finds menu items whose shortcut is the same chord as a given shortcut, ignoring the order
/// modifier symbols are written in ("⌘⇧P" from menus vs "⇧⌘P" from KeyboardShortcuts).
struct HotKeyConflictDetector {
    private struct Chord: Hashable {
        let modifiers: Set<Character>
        let key: String
    }

    private static let modifierSymbols: Set<Character> = ["⌘", "⇧", "⌥", "⌃"]

    func conflicts(for shortcut: String, in menuItems: [ScannedMenuItem]) -> [ScannedMenuItem] {
        guard let target = Self.chord(shortcut) else {
            return []
        }

        var matches: [ScannedMenuItem] = []
        func visit(_ items: [ScannedMenuItem]) {
            for item in items {
                if let itemShortcut = item.shortcut, Self.chord(itemShortcut) == target {
                    matches.append(item)
                }
                visit(item.children)
            }
        }

        visit(menuItems)
        return matches
    }

    private static func chord(_ shortcut: String) -> Chord? {
        let modifiers = Set(shortcut.filter(modifierSymbols.contains))
        let key = shortcut.filter { !modifierSymbols.contains($0) }.uppercased()
        return key.isEmpty ? nil : Chord(modifiers: modifiers, key: key)
    }
}
