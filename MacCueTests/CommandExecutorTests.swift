import XCTest
@testable import MacCue

final class CommandExecutorTests: XCTestCase {
    func testExecutesInlineShellScriptWithUserShell() throws {
        var requests: [CommandProcessRequest] = []
        let executor = CommandExecutor(
            processRunner: { request in
                requests.append(request)
                return 0
            },
            openURL: { _ in }
        )

        try executor.execute(customCommand: CustomCommand(title: "Build", kind: .shellScript, payload: "swift test"))

        XCTAssertEqual(requests, [
            CommandProcessRequest(executablePath: "/bin/zsh", arguments: ["-c", "swift test"])
        ])
    }

    func testExecutesAppleScriptTextWithOsascriptExpression() throws {
        var requests: [CommandProcessRequest] = []
        let executor = CommandExecutor(
            processRunner: { request in
                requests.append(request)
                return 0
            },
            openURL: { _ in }
        )

        try executor.execute(customCommand: CustomCommand(title: "Say", kind: .appleScript, payload: "return 1"))

        XCTAssertEqual(requests, [
            CommandProcessRequest(executablePath: "/usr/bin/osascript", arguments: ["-e", "return 1"])
        ])
    }

    func testExecutesShortcutNameWithShortcutsCLI() throws {
        var requests: [CommandProcessRequest] = []
        let executor = CommandExecutor(
            processRunner: { request in
                requests.append(request)
                return 0
            },
            openURL: { _ in }
        )

        try executor.execute(customCommand: CustomCommand(title: "Focus", kind: .shortcut, payload: "Start Focus"))

        XCTAssertEqual(requests, [
            CommandProcessRequest(executablePath: "/usr/bin/shortcuts", arguments: ["run", "Start Focus"])
        ])
    }

    func testOpensShortcutURLDirectly() throws {
        var openedURLs: [URL] = []
        let executor = CommandExecutor(
            processRunner: { _ in XCTFail("Shortcut URL should open directly"); return 0 },
            openURL: { url in openedURLs.append(url) }
        )

        try executor.execute(
            customCommand: CustomCommand(
                title: "Shortcut URL",
                kind: .shortcut,
                payload: "shortcuts://run-shortcut?name=Start%20Focus"
            )
        )

        XCTAssertEqual(openedURLs.map(\.absoluteString), ["shortcuts://run-shortcut?name=Start%20Focus"])
    }

    func testThrowsWhenProcessCommandFails() {
        let executor = CommandExecutor(
            processRunner: { _ in 2 },
            openURL: { _ in }
        )

        XCTAssertThrowsError(
            try executor.execute(customCommand: CustomCommand(title: "Build", kind: .shellScript, payload: "exit 2"))
        ) { error in
            XCTAssertEqual(error as? CommandExecutionError, .processFailed(.shellScript, status: 2))
        }
    }
}
