import XCTest
@testable import MacCue

final class MenuShortcutFormatterTests: XCTestCase {
    func testFormatsDefaultCommandShortcut() {
        XCTAssertEqual(MenuShortcutFormatter.format(key: "c", modifiers: 0), "⌘C")
    }

    func testFormatsShiftOptionAndControlModifiers() {
        XCTAssertEqual(MenuShortcutFormatter.format(key: "c", modifiers: 1), "⌘⇧C")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "c", modifiers: 2), "⌘⌥C")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "c", modifiers: 4), "⌘⌃C")
    }

    func testFormatsNoCommandModifier() {
        XCTAssertEqual(MenuShortcutFormatter.format(key: "c", modifiers: 8), "C")
    }

    func testFormatsArrowFunctionKeys() {
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F700}", modifiers: 2), "⌘⌥↑")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F701}", modifiers: 2), "⌘⌥↓")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F702}", modifiers: 2), "⌘⌥←")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F703}", modifiers: 2), "⌘⌥→")
    }

    func testFormatsNavigationAndEditingFunctionKeys() {
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F704}", modifiers: 1), "⌘⇧F1")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F70F}", modifiers: 1), "⌘⇧F12")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F728}", modifiers: 1), "⌘⇧⌦")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F729}", modifiers: 1), "⌘⇧↖")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F72B}", modifiers: 1), "⌘⇧↘")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F72C}", modifiers: 1), "⌘⇧⇞")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F72D}", modifiers: 1), "⌘⇧⇟")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{F746}", modifiers: 1), "⌘⇧Help")
    }

    func testFormatsControlCharacters() {
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{7F}", modifiers: 0), "⌘⌫")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\u{1B}", modifiers: 0), "⌘⎋")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\r", modifiers: 0), "⌘↩")
        XCTAssertEqual(MenuShortcutFormatter.format(key: "\t", modifiers: 0), "⌘⇥")
        XCTAssertEqual(MenuShortcutFormatter.format(key: " ", modifiers: 0), "⌘Space")
    }

    func testDisplayTokensSeparateShortcutParts() {
        XCTAssertEqual(MenuShortcutFormatter.displayTokens(for: "⌘⇧⌥C"), ["⌘", "⇧", "⌥", "C"])
        XCTAssertEqual(MenuShortcutFormatter.displayTokens(for: "⌘;"), ["⌘", ";"])
        XCTAssertEqual(MenuShortcutFormatter.displayTokens(for: "⌘⌥↑"), ["⌘", "⌥", "↑"])
        XCTAssertEqual(MenuShortcutFormatter.displayTokens(for: "⌘⇧Help"), ["⌘", "⇧", "Help"])
        XCTAssertEqual(MenuShortcutFormatter.displayTokens(for: "F12"), ["F12"])
    }
}
