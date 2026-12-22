import AppKit
import XCTest
@testable import MacCue

final class PaletteKeyboardActionTests: XCTestCase {
    func testMapsArrowKeysToSelectionMovement() {
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(keyCode: 125)), .moveSelection(1))
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(keyCode: 126)), .moveSelection(-1))
    }

    func testMapsControlNAndPToSelectionMovement() {
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: "n", modifiers: .control)), .moveSelection(1))
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: "p", modifiers: .control)), .moveSelection(-1))
    }

    func testMapsDismissShortcuts() {
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: "w", modifiers: .command)), .dismiss)
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(keyCode: 53)), .dismiss)
    }

    func testMapsReturnToExecute() {
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(keyCode: 36)), .executeSelection)
    }

    func testMapsMenuShortcutToShortcutExecution() {
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: ",", modifiers: .command)), .executeShortcut("⌘,"))
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: "e", modifiers: .command)), .executeShortcut("⌘E"))
        XCTAssertEqual(
            PaletteKeyboardAction.action(for: keyEvent(characters: "c", modifiers: [.command, .shift, .option])),
            .executeShortcut("⌘⇧⌥C")
        )
    }

    func testDoesNotConsumePlainTextInput() {
        XCTAssertNil(PaletteKeyboardAction.action(for: keyEvent(characters: "c")))
    }

    // MARK: - Routing protections

    func testNeverInterceptsKeysDuringIMEComposition() {
        let composing = PaletteKeyboardContext(hasMarkedText: true, hasCommandForShortcut: { _ in true })

        XCTAssertNil(PaletteKeyboardAction.action(for: keyEvent(keyCode: 36), context: composing))
        XCTAssertNil(PaletteKeyboardAction.action(for: keyEvent(keyCode: 53), context: composing))
        XCTAssertNil(PaletteKeyboardAction.action(for: keyEvent(keyCode: 125), context: composing))
        XCTAssertNil(PaletteKeyboardAction.action(for: keyEvent(keyCode: 48), context: composing))
        XCTAssertNil(PaletteKeyboardAction.action(for: keyEvent(characters: "a"), context: composing))
        XCTAssertNil(PaletteKeyboardAction.action(for: keyEvent(characters: "e", modifiers: .command), context: composing))
    }

    func testShiftedTextInputIsNeverACommand() {
        for character in ["A", "?", "_", ":"] {
            XCTAssertNil(
                PaletteKeyboardAction.action(for: keyEvent(characters: character, modifiers: .shift), context: .unrestricted),
                "Shift+\(character) must reach the search field"
            )
        }
    }

    func testStandardTextEditingShortcutsAreNeverSwallowed() {
        let everyShortcutOwned = PaletteKeyboardContext(hasMarkedText: false, hasCommandForShortcut: { _ in true })
        let chords: [(String, UInt16, NSEvent.ModifierFlags)] = [
            ("a", 0, .command), ("c", 8, .command), ("v", 9, .command), ("x", 7, .command),
            ("z", 6, .command), ("z", 6, [.command, .shift]),
            ("\u{7F}", 51, .option), ("\u{7F}", 51, .command),
            ("\u{F702}", 123, .option), ("\u{F703}", 124, .option),
            ("\u{F702}", 123, .command), ("\u{F703}", 124, .command),
        ]

        for (characters, keyCode, modifiers) in chords {
            XCTAssertNil(
                PaletteKeyboardAction.action(
                    for: keyEvent(characters: characters, keyCode: keyCode, modifiers: modifiers),
                    context: everyShortcutOwned
                ),
                "\(modifiers) \(characters) must stay with the text field"
            )
        }
    }

    func testCommandShortcutRequiresMatchingCommand() {
        let owned = PaletteKeyboardContext(hasMarkedText: false, hasCommandForShortcut: { $0 == "⌘E" })

        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: "e", modifiers: .command), context: owned), .executeShortcut("⌘E"))
        XCTAssertNil(PaletteKeyboardAction.action(for: keyEvent(characters: "j", modifiers: .command), context: owned))
        XCTAssertNil(PaletteKeyboardAction.action(for: keyEvent(characters: "b", modifiers: .control), context: owned))
    }

    func testOptionOnlyChordIsText() {
        XCTAssertNil(PaletteKeyboardAction.action(for: keyEvent(characters: "e", modifiers: .option), context: .unrestricted))
    }

    func testCommandCommaOpensSettingsUnlessTargetOwnsIt() {
        let unowned = PaletteKeyboardContext(hasMarkedText: false, hasCommandForShortcut: { _ in false })

        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: ",", modifiers: .command), context: unowned), .openSettings)
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: ",", modifiers: .command), context: .unrestricted), .executeShortcut("⌘,"))
    }

    func testMapsNavigationAndPaletteActions() {
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(keyCode: 48)), .enterSubmenu)
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: "", keyCode: 48, modifiers: .shift)), .exitSubmenu)
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: "k", modifiers: .command)), .toggleActions)
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(characters: "F", modifiers: [.command, .shift])), .toggleFavorite)
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(keyCode: 121)), .pageMove(1))
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(keyCode: 116)), .pageMove(-1))
        XCTAssertEqual(PaletteKeyboardAction.action(for: keyEvent(keyCode: 76)), .executeSelection)
    }

    func testIgnoresKeyUpEvents() {
        let keyUp = NSEvent.keyEvent(
            with: .keyUp, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 36
        )!

        XCTAssertNil(PaletteKeyboardAction.action(for: keyUp))
    }

    private func keyEvent(
        characters: String = "",
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags = []
    ) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        )!
    }

    private func keyEvent(
        characters: String,
        modifiers: NSEvent.ModifierFlags = []
    ) -> NSEvent {
        keyEvent(characters: characters, keyCode: 0, modifiers: modifiers)
    }
}
