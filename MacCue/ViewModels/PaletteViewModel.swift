import AppKit

final class PaletteViewModel: ObservableObject {
    static let pageSize = 8

    @Published var query = "" {
        didSet {
            // Any query edit restarts selection at the top result.
            selectedIndex = 0
            refreshResults()
        }
    }

    @Published private(set) var results: [CommandSearchResult] = []
    @Published private(set) var selectedIndex = 0
    @Published private(set) var searchFocusRequest = 0
    @Published private(set) var appName: String?
    @Published private(set) var appIcon: NSImage?

    @Published var isLoading = false
    @Published var lastErrorMessage: String?
    @Published var isTargetAppDisabled = false
    @Published var isAccessibilityMissing = false
    @Published var isActionsMenuPresented = false
    /// Drill-in stack; the last element is the menu path currently being browsed.
    @Published private(set) var submenuPathStack: [[String]] = []

    private var commands: [Command]
    private let search = CommandSearch()
    private var searchIndex: CommandSearchIndex
    private var scopedCommands: [Command] = []
    private var scopedSearchIndex: CommandSearchIndex?
    private var savedSearchStates: [(query: String, selectedIndex: Int)] = []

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

    /// Starts a new presentation: replaces commands and clears query, scope and transient state.
    func update(commands: [Command], appName: String? = nil, appIcon: NSImage? = nil) {
        self.commands = commands
        self.appName = appName
        self.appIcon = appIcon
        searchIndex = search.makeIndex(for: commands)
        submenuPathStack = []
        savedSearchStates = []
        scopedSearchIndex = nil
        isActionsMenuPresented = false
        selectedIndex = 0
        if query.isEmpty {
            refreshResults()
        } else {
            query = ""
        }
    }

    /// Streams in a newer command list for the same presentation, keeping query, scope and,
    /// when it still exists, the selected command.
    func replaceCommands(_ commands: [Command]) {
        let previousSelectionID = selectedCommandID
        self.commands = commands
        searchIndex = search.makeIndex(for: commands)
        if let scope = submenuPathStack.last {
            rebuildScope(scope)
        }
        refreshResults()
        if let previousSelectionID, let index = results.firstIndex(where: { $0.command.id == previousSelectionID }) {
            selectedIndex = index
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

    func movePage(by pages: Int) {
        moveSelection(by: pages * Self.pageSize)
    }

    func requestSearchFocus() {
        searchFocusRequest += 1
    }

    func command(matchingShortcut shortcut: String) -> Command? {
        commands
            .first { $0.isEnabled && $0.shortcut == shortcut }
    }

    func toggleActionsMenu() {
        isActionsMenuPresented.toggle()
    }

    // MARK: - Submenu navigation

    /// Tab: drill into the selected menu, or into the parent menu of the selected leaf.
    @discardableResult
    func enterSubmenuForSelection() -> Bool {
        guard let command = selectedCommand else {
            return false
        }

        switch command.action {
        case .submenu(let path):
            enterSubmenu(path: path)
            return true
        case .menu(let path) where path.count > 1:
            let parent = Array(path.dropLast())
            guard parent != submenuPathStack.last else {
                return false
            }
            enterSubmenu(path: parent)
            return true
        default:
            return false
        }
    }

    func enterSubmenu(path: [String]) {
        guard !path.isEmpty else {
            return
        }

        savedSearchStates.append((query, selectedIndex))
        submenuPathStack.append(path)
        rebuildScope(path)
        query = ""
    }

    @discardableResult
    func exitSubmenu() -> Bool {
        guard !submenuPathStack.isEmpty else {
            return false
        }

        submenuPathStack.removeLast()
        if let scope = submenuPathStack.last {
            rebuildScope(scope)
        } else {
            scopedSearchIndex = nil
            scopedCommands = []
        }

        let saved = savedSearchStates.popLast()
        query = saved?.query ?? ""
        if let saved {
            selectedIndex = min(saved.selectedIndex, max(results.count - 1, 0))
        }
        return true
    }

    private func rebuildScope(_ scope: [String]) {
        scopedCommands = commands.filter { command in
            command.menuPath.count > scope.count && command.menuPath.starts(with: scope)
        }
        scopedSearchIndex = search.makeIndex(for: scopedCommands)
    }

    private func refreshResults() {
        if let scope = submenuPathStack.last, let scopedSearchIndex {
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // Browsing a menu lists its direct children in menu order.
                results = scopedCommands
                    .filter { $0.isEnabled && $0.menuPath.count == scope.count + 1 }
                    .map { CommandSearchResult(command: $0, score: 0, matchSource: .discovery) }
            } else {
                results = search.search(query, in: scopedSearchIndex)
            }
        } else {
            results = search.search(query, in: searchIndex)
        }

        if selectedIndex >= results.count {
            selectedIndex = max(results.count - 1, 0)
        }
    }
}
