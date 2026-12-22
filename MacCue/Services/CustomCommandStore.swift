import Foundation

final class CustomCommandStore {
    private let defaults: UserDefaults
    private let storageKey: String
    private let cache = DecodedDefaultsCache()

    init(defaults: UserDefaults = .standard, storageKey: String = "customCommands") {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    var customCommands: [CustomCommand] {
        cache.value([CustomCommand].self, forKey: storageKey, in: defaults) ?? []
    }

    func save(_ command: CustomCommand) {
        var commands = customCommands
        if let index = commands.firstIndex(where: { $0.id == command.id }) {
            commands[index] = command
        } else {
            commands.append(command)
        }

        persist(commands)
    }

    func remove(id: String) {
        persist(customCommands.filter { $0.id != id })
    }

    func removeAll() {
        cache.remove(forKey: storageKey, in: defaults)
    }

    func replaceAll(_ commands: [CustomCommand]) {
        persist(commands)
    }

    private func persist(_ commands: [CustomCommand]) {
        cache.set(commands, forKey: storageKey, in: defaults)
    }
}
