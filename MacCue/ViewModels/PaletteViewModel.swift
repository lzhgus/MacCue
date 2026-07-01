import AppKit

final class PaletteViewModel: ObservableObject {
    @Published var query = "" {
        didSet {
            if query != oldValue {
                selectedIndex = 0
            }
            refreshResults()
        }
    }

    @Published private(set) var results: [CommandSearchResult] = []
    @Published private(set) var selectedIndex = 0
    @Published private(set) var searchFocusRequest = 0
    @Published private(set) var appName: String?
    @Published private(set) var appIcon: NSImage?

    private var commands: [Command]
    private let search = CommandSearch()
    private var searchIndex: CommandSearchIndex

    init(commands: [Command] = []) {
        self.commands = commands
        self.searchIndex = search.makeIndex(for: commands)
        refreshResults()
    }

    var selectedCommand: Command? {
        guard results.indices.contains(selectedIndex) else {
            return nil
        }

        return results[selectedIndex].command
    }

    var selectedCommandID: String? {
        selectedCommand?.id
    }

    func update(commands: [Command], appName: String? = nil, appIcon: NSImage? = nil) {
        self.commands = commands
        self.appName = appName
        self.appIcon = appIcon
        searchIndex = search.makeIndex(for: commands)
        selectedIndex = 0
        if query.isEmpty {
            refreshResults()
        } else {
            query = ""
        }
    }

    func moveSelection(by delta: Int) {
        guard !results.isEmpty else {
            selectedIndex = 0
            return
        }

        let nextIndex = selectedIndex + delta
        selectedIndex = min(max(nextIndex, 0), results.count - 1)
    }

    func requestSearchFocus() {
        searchFocusRequest += 1
    }

    func command(matchingShortcut shortcut: String) -> Command? {
        commands
            .first { $0.isEnabled && $0.shortcut == shortcut }
    }

    private func refreshResults() {
        results = search.search(query, in: searchIndex)
        if selectedIndex >= results.count {
            selectedIndex = max(results.count - 1, 0)
        }
    }
}
