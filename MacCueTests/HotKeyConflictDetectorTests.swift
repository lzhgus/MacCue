import XCTest
@testable import MacCue

final class HotKeyConflictDetectorTests: XCTestCase {
    func testFindsNestedMenuItemsUsingTheSameChordInAnyModifierOrder() {
        let commandPalette = makeItem(["View", "Command Palette…"], shortcut: "⌘⇧P")
        let items = [
            makeItem(["View"], children: [commandPalette, makeItem(["View", "Explorer"], shortcut: "⌘⇧E")]),
        ]

        let conflicts = HotKeyConflictDetector().conflicts(for: "⇧⌘P", in: items)

        XCTAssertEqual(conflicts.map(\.id), [commandPalette.id])
    }

    func testDifferentModifiersOrKeysDoNotConflict() {
        let items = [
            makeItem(["File", "Print…"], shortcut: "⌘P"),
            makeItem(["File", "Preview"], shortcut: "⌘⌥P"),
            makeItem(["File", "Plain"]),
        ]

        XCTAssertTrue(HotKeyConflictDetector().conflicts(for: "⇧⌘P", in: items).isEmpty)
    }

    func testKeyComparisonIgnoresCase() {
        let items = [makeItem(["Go", "Go to File"], shortcut: "⌘p")]

        XCTAssertEqual(HotKeyConflictDetector().conflicts(for: "⌘P", in: items).count, 1)
    }

    func testModifierOnlyShortcutNeverConflicts() {
        XCTAssertTrue(HotKeyConflictDetector().conflicts(for: "⌘⇧", in: [makeItem(["A"], shortcut: "⌘⇧")]).isEmpty)
    }

    // MARK: - `.auto` routing

    func testAutoForwardsHotKeyWhenTargetMenusOwnIt() {
        XCTAssertEqual(PaletteHotKeyRoutingPolicy().action(for: .auto, targetOwnsHotKey: true), .forwardShortcut)
    }

    func testAutoShowsPaletteWhenTargetDoesNotUseHotKey() {
        XCTAssertEqual(PaletteHotKeyRoutingPolicy().action(for: .auto, targetOwnsHotKey: false), .showPalette)
        XCTAssertEqual(PaletteHotKeyRoutingPolicy().action(for: .auto), .showPalette)
    }

    func testExplicitRulesIgnoreConflicts() {
        XCTAssertEqual(PaletteHotKeyRoutingPolicy().action(for: .enabled, targetOwnsHotKey: true), .showPalette)
        XCTAssertEqual(PaletteHotKeyRoutingPolicy().action(for: .disabled, targetOwnsHotKey: false), .forwardShortcut)
    }

    private func makeItem(
        _ path: [String],
        shortcut: String? = nil,
        children: [ScannedMenuItem] = []
    ) -> ScannedMenuItem {
        ScannedMenuItem(
            id: path.joined(separator: "/"),
            title: path.last ?? "",
            menuPath: path,
            shortcut: shortcut,
            isEnabled: true,
            isChecked: false,
            children: children,
            element: nil
        )
    }
}
