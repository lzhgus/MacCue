import XCTest
@testable import MacCue

final class PaletteShortcutRoutingPolicyTests: XCTestCase {
    func testCommandCommaExecutesMatchingShortcutWhenSettingsShortcutIsDisabled() {
        let policy = PaletteShortcutRoutingPolicy()

        XCTAssertEqual(
            policy.action(for: "⌘,", commandShortcutOpensSettings: false),
            .executeShortcut("⌘,")
        )
    }

    func testCommandCommaStillExecutesMatchingShortcutWhenSettingsShortcutIsEnabled() {
        let policy = PaletteShortcutRoutingPolicy()

        XCTAssertEqual(
            policy.action(for: "⌘,", commandShortcutOpensSettings: true),
            .executeShortcut("⌘,")
        )
    }

    func testOtherShortcutsStillExecute() {
        let policy = PaletteShortcutRoutingPolicy()

        XCTAssertEqual(
            policy.action(for: "⌘E", commandShortcutOpensSettings: true),
            .executeShortcut("⌘E")
        )
    }
}
