import AppKit
import ApplicationServices
import Foundation

enum CommandExecutionError: Error, Equatable {
    case invalidOpenPayload(String)
    case processFailed(CustomCommandKind, status: Int32)
}

extension CommandExecutionError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidOpenPayload(let payload):
            return "“\(payload)” is not a valid path or URL."
        case .processFailed(let kind, let status):
            return "The \(kind.rawValue) command exited with status \(status)."
        }
    }
}

struct CommandProcessRequest: Equatable {
    let executablePath: String
    let arguments: [String]
}

/// Immutable after init, so it can hop to a background queue for `executeAsync`.
final class CommandExecutor: @unchecked Sendable {
    typealias ProcessRunner = (CommandProcessRequest) throws -> Int32
    typealias URLOpener = (URL) -> Void

    private let processRunner: ProcessRunner
    private let openURL: URLOpener

    init(
        processRunner: @escaping ProcessRunner = CommandExecutor.runProcess,
        openURL: @escaping URLOpener = { NSWorkspace.shared.open($0) }
    ) {
        self.processRunner = processRunner
        self.openURL = openURL
    }

    /// Presses a menu item. Safe to call off the main thread.
    @discardableResult
    func execute(menuItem: ScannedMenuItem, messagingTimeout: Float = 1) -> Bool {
        guard let element = menuItem.element else {
            return false
        }

        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        return Self.pressSucceeded(AXUIElementPerformAction(element, kAXPressAction as CFString))
    }

    /// `.cannotComplete` means the target did not answer in time, which is what happens when the
    /// item opens a modal dialog. The press was delivered, so retrying would run the action twice.
    static func pressSucceeded(_ result: AXError) -> Bool {
        result == .success || result == .cannotComplete
    }

    /// Runs a custom command without blocking the caller: process-backed kinds wait for exit on a
    /// background queue; URL opening stays on the main actor.
    func executeAsync(customCommand: CustomCommand) async throws {
        if opensURLDirectly(customCommand) {
            try await MainActor.run {
                try execute(customCommand: customCommand)
            }
            return
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try self.execute(customCommand: customCommand)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func opensURLDirectly(_ command: CustomCommand) -> Bool {
        switch command.kind {
        case .open:
            return true
        case .shortcut:
            return URL(string: command.payload)?.scheme != nil
        case .shellScript, .appleScript:
            return false
        }
    }

    func execute(customCommand: CustomCommand) throws {
        switch customCommand.kind {
        case .shellScript:
            try runProcess(
                CommandProcessRequest(executablePath: "/bin/zsh", arguments: ["-c", customCommand.payload]),
                kind: customCommand.kind
            )
        case .appleScript:
            try runProcess(appleScriptRequest(for: customCommand.payload), kind: customCommand.kind)
        case .open:
            try open(customCommand.payload)
        case .shortcut:
            try runShortcut(customCommand.payload)
        }
    }

    private func open(_ payload: String) throws {
        if FileManager.default.fileExists(atPath: payload) {
            openURL(URL(fileURLWithPath: payload))
            return
        }

        guard let url = URL(string: payload) else {
            throw CommandExecutionError.invalidOpenPayload(payload)
        }

        openURL(url)
    }

    private func appleScriptRequest(for payload: String) -> CommandProcessRequest {
        if FileManager.default.fileExists(atPath: payload) {
            return CommandProcessRequest(executablePath: "/usr/bin/osascript", arguments: [payload])
        }

        return CommandProcessRequest(executablePath: "/usr/bin/osascript", arguments: ["-e", payload])
    }

    private func runShortcut(_ payload: String) throws {
        if let url = URL(string: payload), url.scheme != nil {
            openURL(url)
            return
        }

        try runProcess(
            CommandProcessRequest(executablePath: "/usr/bin/shortcuts", arguments: ["run", payload]),
            kind: .shortcut
        )
    }

    private func runProcess(_ request: CommandProcessRequest, kind: CustomCommandKind) throws {
        let status = try processRunner(request)
        guard status == 0 else {
            throw CommandExecutionError.processFailed(kind, status: status)
        }
    }

    private static func runProcess(_ request: CommandProcessRequest) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: request.executablePath)
        process.arguments = request.arguments
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}
