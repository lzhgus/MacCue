import XCTest
@testable import MacCue

final class CustomCommandExecutionPolicyTests: XCTestCase {
    func testOpenCommandsDoNotRequireConfirmation() {
        let command = CustomCommand(title: "Open Docs", kind: .open, payload: "https://example.com")

        XCTAssertFalse(CustomCommandExecutionPolicy.requiresConfirmation(for: command))
    }

    func testScriptAndShortcutCommandsRequireConfirmation() {
        XCTAssertTrue(CustomCommandExecutionPolicy.requiresConfirmation(for: CustomCommand(title: "Build", kind: .shellScript, payload: "swift build")))
        XCTAssertTrue(CustomCommandExecutionPolicy.requiresConfirmation(for: CustomCommand(title: "Tell App", kind: .appleScript, payload: "return 1")))
        XCTAssertTrue(CustomCommandExecutionPolicy.requiresConfirmation(for: CustomCommand(title: "Focus", kind: .shortcut, payload: "Start Focus")))
    }
}
