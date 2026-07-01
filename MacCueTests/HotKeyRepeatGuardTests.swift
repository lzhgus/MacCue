import XCTest
@testable import MacCue

final class HotKeyRepeatGuardTests: XCTestCase {
    func testAllowsFirstKeyDown() {
        var guardState = HotKeyRepeatGuard()

        XCTAssertTrue(guardState.shouldHandleKeyDown())
    }

    func testSuppressesRepeatedKeyDownUntilKeyUp() {
        var guardState = HotKeyRepeatGuard()

        XCTAssertTrue(guardState.shouldHandleKeyDown())
        XCTAssertFalse(guardState.shouldHandleKeyDown())

        guardState.handleKeyUp()

        XCTAssertTrue(guardState.shouldHandleKeyDown())
    }
}
