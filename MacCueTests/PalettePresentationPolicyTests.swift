import XCTest
@testable import MacCue

final class PalettePresentationPolicyTests: XCTestCase {
    func testShowsWhenPaletteIsHidden() {
        let policy = PalettePresentationPolicy()

        XCTAssertEqual(
            policy.action(
                isVisible: false,
                presentedTargetIdentifier: "com.maccue.app:1",
                requestedTargetIdentifier: "company.thebrowser.dia:2"
            ),
            .show
        )
    }

    func testClosesVisiblePaletteWhenRequestedTargetIsAlreadyPresented() {
        let policy = PalettePresentationPolicy()

        XCTAssertEqual(
            policy.action(
                isVisible: true,
                presentedTargetIdentifier: "company.thebrowser.dia:2",
                requestedTargetIdentifier: "company.thebrowser.dia:2"
            ),
            .close
        )
    }

    func testRefreshesVisiblePaletteWhenRequestedTargetChanges() {
        let policy = PalettePresentationPolicy()

        XCTAssertEqual(
            policy.action(
                isVisible: true,
                presentedTargetIdentifier: "company.thebrowser.dia:2",
                requestedTargetIdentifier: "com.apple.finder:3"
            ),
            .show
        )
    }
}

final class PaletteHotKeyRoutingPolicyTests: XCTestCase {
    func testForwardsShortcutWhenTargetApplicationIsDisabled() {
        let policy = PaletteHotKeyRoutingPolicy()

        XCTAssertEqual(policy.action(for: .disabled), .forwardShortcut)
    }

    func testShowsPaletteWhenTargetApplicationIsEnabled() {
        let policy = PaletteHotKeyRoutingPolicy()

        XCTAssertEqual(policy.action(for: .enabled), .showPalette)
    }
}
