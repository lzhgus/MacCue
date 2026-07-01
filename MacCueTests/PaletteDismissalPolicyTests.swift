import XCTest
@testable import MacCue

final class PaletteDismissalPolicyTests: XCTestCase {
    func testDismissesVisiblePaletteWhenItLosesKeyWindow() {
        let policy = PaletteDismissalPolicy()

        XCTAssertTrue(policy.shouldDismissAfterLosingKeyWindow(isVisible: true))
    }

    func testDoesNotDismissHiddenPaletteWhenItLosesKeyWindow() {
        let policy = PaletteDismissalPolicy()

        XCTAssertFalse(policy.shouldDismissAfterLosingKeyWindow(isVisible: false))
    }

    func testDismissesVisiblePaletteWhenAppDeactivates() {
        let policy = PaletteDismissalPolicy()

        XCTAssertTrue(policy.shouldDismissAfterAppDeactivation(isVisible: true))
    }

    func testDoesNotDismissHiddenPaletteWhenAppDeactivates() {
        let policy = PaletteDismissalPolicy()

        XCTAssertFalse(policy.shouldDismissAfterAppDeactivation(isVisible: false))
    }

    func testDismissesVisiblePaletteWhenExternalApplicationActivates() {
        let policy = PaletteDismissalPolicy()

        XCTAssertTrue(
            policy.shouldDismissAfterApplicationActivation(
                isVisible: true,
                activatedBundleIdentifier: "company.thebrowser.dia",
                ownBundleIdentifier: "com.maccue.app"
            )
        )
    }

    func testDoesNotDismissVisiblePaletteWhenOwnApplicationActivates() {
        let policy = PaletteDismissalPolicy()

        XCTAssertFalse(
            policy.shouldDismissAfterApplicationActivation(
                isVisible: true,
                activatedBundleIdentifier: "com.maccue.app",
                ownBundleIdentifier: "com.maccue.app"
            )
        )
    }

    func testDoesNotDismissHiddenPaletteWhenExternalApplicationActivates() {
        let policy = PaletteDismissalPolicy()

        XCTAssertFalse(
            policy.shouldDismissAfterApplicationActivation(
                isVisible: false,
                activatedBundleIdentifier: "company.thebrowser.dia",
                ownBundleIdentifier: "com.maccue.app"
            )
        )
    }
}
