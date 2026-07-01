import Foundation

enum CustomCommandKind: String, CaseIterable, Codable, Equatable {
    case shellScript
    case appleScript
    case open
    case shortcut
}

struct CustomCommand: Identifiable, Codable, Equatable {
    let id: String
    var title: String
    var kind: CustomCommandKind
    var payload: String
    var appScope: String?
    var aliases: [String]
    var isEnabled: Bool

    init(
        id: String = UUID().uuidString,
        title: String,
        kind: CustomCommandKind,
        payload: String,
        appScope: String? = nil,
        aliases: [String] = [],
        isEnabled: Bool = true
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.payload = payload
        self.appScope = appScope
        self.aliases = aliases
        self.isEnabled = isEnabled
    }
}
