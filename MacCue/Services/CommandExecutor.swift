import AppKit
import ApplicationServices
import Foundation

enum CommandExecutionError: Error, Equatable {
    case invalidOpenPayload(String)
    case processFailed(CustomCommandKind, status: Int32)
}

struct CommandProcessRequest: Equatable {
    let executablePath: String
    let arguments: [String]
}

final class CommandExecutor {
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

    @discardableResult
    func execute(menuItem: ScannedMenuItem) -> Bool {
        guard let element = menuItem.element else {
            return false
        }

        return AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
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
