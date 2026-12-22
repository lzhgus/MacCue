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

    func testExecuteAsyncRunsProcessOffTheMainThread() async throws {
        let ranOnMain = LockedFlag()
        let executor = CommandExecutor(
            processRunner: { _ in
                ranOnMain.set(Thread.isMainThread)
                return 0
            },
            openURL: { _ in }
        )

        try await executor.executeAsync(customCommand: CustomCommand(title: "Build", kind: .shellScript, payload: "true"))

        XCTAssertEqual(ranOnMain.value, false)
    }

    func testExecuteAsyncPropagatesProcessFailure() async {
        let executor = CommandExecutor(processRunner: { _ in 3 }, openURL: { _ in })

        do {
            try await executor.executeAsync(customCommand: CustomCommand(title: "Fail", kind: .appleScript, payload: "error"))
            XCTFail("Expected failure")
        } catch {
            XCTAssertEqual(error as? CommandExecutionError, .processFailed(.appleScript, status: 3))
            XCTAssertEqual(error.localizedDescription, "The appleScript command exited with status 3.")
        }
    }

    func testExecuteAsyncOpensURLsOnMainThread() async throws {
        let openedOnMain = LockedFlag()
        let executor = CommandExecutor(
            processRunner: { _ in XCTFail("Should not spawn a process"); return 0 },
            openURL: { _ in openedOnMain.set(Thread.isMainThread) }
        )

        try await executor.executeAsync(customCommand: CustomCommand(title: "Site", kind: .open, payload: "https://example.com"))

        XCTAssertEqual(openedOnMain.value, true)
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Bool?

    var value: Bool? {
        lock.withLock { stored }
    }

    func set(_ newValue: Bool) {
        lock.withLock { stored = newValue }
    }
}
