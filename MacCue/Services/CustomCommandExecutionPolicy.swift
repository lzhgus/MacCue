import Foundation

enum CustomCommandExecutionPolicy {
    static func requiresConfirmation(for command: CustomCommand) -> Bool {
        switch command.kind {
        case .open:
            return false
        case .shellScript, .appleScript, .shortcut:
            return true
        }
    }
}
