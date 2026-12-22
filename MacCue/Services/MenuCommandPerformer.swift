import AppKit
import Carbon.HIToolbox
import Foundation

struct MenuCommandPerformer {
    enum Outcome: Equatable {
        /// AXPress on the cached element worked.
        case pressed
        /// The cached element was stale; AXPress on a freshly resolved element worked.
        case pressedAfterReResolve
        /// Both presses failed; the menu item's shortcut was sent as key events instead.
        case syntheticShortcut
        case failed

        var succeeded: Bool {
            self != .failed
        }
    }

    /// Delay between preparing the target app and executing. The palette never takes focus
    /// from the target app, so no delay is needed by default.
    let executionDelay: TimeInterval

    init(executionDelay: TimeInterval = 0) {
        self.executionDelay = executionDelay
    }

    /// Finds `path` in `menuItems` and schedules the execution chain:
    /// cached AXPress → re-resolved AXPress → synthetic shortcut.
    ///
    /// - Returns: `false` (without preparing or scheduling anything) when `path` is not in `menuItems`.
    /// - Parameter completion: Receives the final outcome, on whatever queue `scheduleExecution` ran on.
    @discardableResult
    func perform(
        path: [String],
        in menuItems: [ScannedMenuItem],
        prepareTargetApplication: () -> Void,
        scheduleExecution: (@escaping () -> Void) -> Void,
        execute: @escaping (ScannedMenuItem) -> Bool,
        reResolve: @escaping ([String]) -> ScannedMenuItem? = { _ in nil },
        syntheticShortcutFallback: @escaping (String) -> Bool = { _ in false },
        completion: @escaping (Outcome) -> Void = { _ in }
    ) -> Bool {
        guard let item = findMenuItem(path: path, in: menuItems) else {
            return false
        }

        prepareTargetApplication()
        scheduleExecution {
            let signposter = PerformanceSignposts.signposter
            let state = signposter.beginInterval("MenuExecute", id: signposter.makeSignpostID())
            let outcome = Self.runChain(
                item: item,
                execute: execute,
                reResolve: reResolve,
                syntheticShortcutFallback: syntheticShortcutFallback
            )
            signposter.endInterval("MenuExecute", state)
            completion(outcome)
        }
        return true
    }

    private static func runChain(
        item: ScannedMenuItem,
        execute: (ScannedMenuItem) -> Bool,
        reResolve: ([String]) -> ScannedMenuItem?,
        syntheticShortcutFallback: (String) -> Bool
    ) -> Outcome {
        if execute(item) {
            return .pressed
        }

        let resolved = reResolve(item.menuPath)
        if let resolved, execute(resolved) {
            return .pressedAfterReResolve
        }

        if let shortcut = resolved?.shortcut ?? item.shortcut,
           !shortcut.isEmpty,
           syntheticShortcutFallback(shortcut) {
            return .syntheticShortcut
        }

        return .failed
    }

    private func findMenuItem(path: [String], in items: [ScannedMenuItem]) -> ScannedMenuItem? {
        for item in items {
            if item.menuPath == path {
                return item
            }
            if let child = findMenuItem(path: path, in: item.children) {
                return child
            }
        }

        return nil
    }
}

/// Posts a formatted shortcut (e.g. "⌘⇧S", see `MenuShortcutFormatter`) as key events to one process.
enum SyntheticShortcutSender {
    struct Chord: Equatable {
        let key: String
        let flags: CGEventFlags
    }

    private static let specialKeyCodes: [String: CGKeyCode] = [
        "↩": 36, "⇥": 48, "Space": 49, "⌫": 51, "⎋": 53, "⌦": 117,
        "←": 123, "→": 124, "↓": 125, "↑": 126, "↖": 115, "↘": 119, "⇞": 116, "⇟": 121,
        "F1": 122, "F2": 120, "F3": 99, "F4": 118, "F5": 96, "F6": 97,
        "F7": 98, "F8": 100, "F9": 101, "F10": 109, "F11": 103, "F12": 111,
    ]

    static func parse(_ shortcut: String) -> Chord? {
        var flags = CGEventFlags()
        var key = ""

        for character in shortcut {
            switch character {
            case "⌘": flags.insert(.maskCommand)
            case "⇧": flags.insert(.maskShift)
            case "⌥": flags.insert(.maskAlternate)
            case "⌃": flags.insert(.maskControl)
            default: key.append(character)
            }
        }

        return key.isEmpty ? nil : Chord(key: key, flags: flags)
    }

    static func send(_ shortcut: String, to processIdentifier: pid_t) -> Bool {
        guard let chord = parse(shortcut), let keyCode = keyCode(for: chord.key) else {
            return false
        }

        guard let source = CGEventSource(stateID: .combinedSessionState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else {
            return false
        }

        keyDown.flags = chord.flags
        keyUp.flags = chord.flags
        keyDown.postToPid(processIdentifier)
        keyUp.postToPid(processIdentifier)
        return true
    }

    private static func keyCode(for key: String) -> CGKeyCode? {
        if let code = specialKeyCodes[key] {
            return code
        }

        // Text Input Sources must be queried on the main thread.
        if Thread.isMainThread {
            return layoutKeyCode(for: key)
        }

        return DispatchQueue.main.sync { layoutKeyCode(for: key) }
    }

    /// Finds the virtual key producing `key` in the current keyboard layout, so non-US layouts work.
    private static func layoutKeyCode(for key: String) -> CGKeyCode? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let layoutPointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else {
            return nil
        }

        let layoutData = Unmanaged<CFData>.fromOpaque(layoutPointer).takeUnretainedValue() as Data
        let target = key.lowercased()

        return layoutData.withUnsafeBytes { buffer -> CGKeyCode? in
            guard let layout = buffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else {
                return nil
            }

            for code in 0..<128 {
                var deadKeyState: UInt32 = 0
                var characters = [UniChar](repeating: 0, count: 4)
                var length = 0
                let status = UCKeyTranslate(
                    layout,
                    UInt16(code),
                    UInt16(kUCKeyActionDisplay),
                    0,
                    UInt32(LMGetKbdType()),
                    OptionBits(kUCKeyTranslateNoDeadKeysBit),
                    &deadKeyState,
                    characters.count,
                    &length,
                    &characters
                )

                if status == noErr, length > 0,
                   String(utf16CodeUnits: characters, count: length).lowercased() == target {
                    return CGKeyCode(code)
                }
            }

            return nil
        }
    }
}
