import AppKit
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let togglePalette = Self(
        "togglePalette",
        default: .init(.p, modifiers: [.command, .shift])
    )
}

final class HotKeyManager {
    var onTogglePalette: (() -> Void)?
    private var repeatGuard = HotKeyRepeatGuard()
    private var isForwardingToggleShortcut = false

    func start() {
        KeyboardShortcuts.onKeyDown(for: .togglePalette) { [weak self] in
            guard let self, self.repeatGuard.shouldHandleKeyDown() else {
                return
            }

            self.onTogglePalette?()
        }

        KeyboardShortcuts.onKeyUp(for: .togglePalette) { [weak self] in
            self?.repeatGuard.handleKeyUp()
        }
    }

    /// The palette hotkey as display symbols (e.g. "⇧⌘P"). Call on the main thread.
    func togglePaletteShortcutDescription() -> String? {
        Self.togglePaletteShortcutDescription()
    }

    static func togglePaletteShortcutDescription() -> String? {
        guard let shortcut = KeyboardShortcuts.getShortcut(for: .togglePalette) else {
            return nil
        }

        return MainActor.assumeIsolated { shortcut.description }
    }

    func forwardTogglePaletteShortcut() {
        repeatGuard.handleKeyUp()

        guard
            !isForwardingToggleShortcut,
            let shortcut = KeyboardShortcuts.getShortcut(for: .togglePalette)
        else {
            return
        }

        isForwardingToggleShortcut = true
        KeyboardShortcuts.disable(.togglePalette)

        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(50)) { [weak self] in
            ShortcutForwarder.post(shortcut)

            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(150)) {
                KeyboardShortcuts.enable(.togglePalette)
                self?.isForwardingToggleShortcut = false
            }
        }
    }
}

struct HotKeyRepeatGuard {
    private var isKeyDown = false

    mutating func shouldHandleKeyDown() -> Bool {
        guard !isKeyDown else {
            return false
        }

        isKeyDown = true
        return true
    }

    mutating func handleKeyUp() {
        isKeyDown = false
    }
}

private enum ShortcutForwarder {
    static func post(_ shortcut: KeyboardShortcuts.Shortcut) {
        guard
            let source = CGEventSource(stateID: .combinedSessionState),
            let keyDown = CGEvent(
                keyboardEventSource: source,
                virtualKey: CGKeyCode(shortcut.carbonKeyCode),
                keyDown: true
            ),
            let keyUp = CGEvent(
                keyboardEventSource: source,
                virtualKey: CGKeyCode(shortcut.carbonKeyCode),
                keyDown: false
            )
        else {
            return
        }

        let flags = shortcut.modifiers.forwardedEventFlags
        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}

private extension NSEvent.ModifierFlags {
    var forwardedEventFlags: CGEventFlags {
        var flags = CGEventFlags()

        if contains(.command) {
            flags.insert(.maskCommand)
        }

        if contains(.shift) {
            flags.insert(.maskShift)
        }

        if contains(.option) {
            flags.insert(.maskAlternate)
        }

        if contains(.control) {
            flags.insert(.maskControl)
        }

        if contains(.capsLock) {
            flags.insert(.maskAlphaShift)
        }

        return flags
    }
}
