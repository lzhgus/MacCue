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
