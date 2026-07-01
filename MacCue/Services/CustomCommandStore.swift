import Foundation

final class CustomCommandStore {
    private let defaults: UserDefaults
    private let storageKey: String

    init(defaults: UserDefaults = .standard, storageKey: String = "customCommands") {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    var customCommands: [CustomCommand] {
        guard let data = defaults.data(forKey: storageKey),
              let commands = try? JSONDecoder().decode([CustomCommand].self, from: data)
        else {
            return []
        }

        return commands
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
        defaults.removeObject(forKey: storageKey)
    }

    private func persist(_ commands: [CustomCommand]) {
        guard let data = try? JSONEncoder().encode(commands) else {
            return
        }

        defaults.set(data, forKey: storageKey)
    }
}
