import AppKit

final class PaletteViewModel: ObservableObject {
    static let pageSize = 8
    static let recentGroupLimit = 5

    @Published var query = "" {
        didSet {
            // SwiftUI's text field re-assigns an unchanged value on focus changes; that must not
            // move the selection.
            guard query != oldValue else {
                return
            }
            // Any query edit restarts selection at the top result.
            selectedIndex = 0
            refreshResults()
        }
    }

    @Published private(set) var results: [CommandSearchResult] = []
    /// Group headers for `results`; empty unless browsing the root list with no query.
    @Published private(set) var sections: [PaletteSection] = []
    @Published private(set) var selectedIndex = 0
    @Published private(set) var searchFocusRequest = 0
    @Published private(set) var appName: String?
    @Published private(set) var appIcon: NSImage?
    @Published private(set) var hoveredCommandID: String?

    @Published var isLoading = false
    @Published var lastErrorMessage: String?
    @Published var isTargetAppDisabled = false
    @Published var isAccessibilityMissing = false
    @Published private(set) var isActionsMenuPresented = false
    @Published private(set) var actionTarget: Command?
    @Published private(set) var actionsSelectedIndex = 0
    @Published private(set) var isEditingAlias = false
    @Published var aliasDraft = ""
    /// Drill-in stack; the last element is the menu path currently being browsed.
    @Published private(set) var submenuPathStack: [[String]] = []

    private var commands: [Command]
    private let search = CommandSearch()
    private var searchIndex: CommandSearchIndex
    private var scopedCommands: [Command] = []
    private var scopedSearchIndex: CommandSearchIndex?
    private var savedSearchStates: [(query: String, selectedIndex: Int)] = []
    /// Pointer position at the last accepted hover; a hover event at the same position comes from
    /// content scrolling under a still mouse and must not steal the highlight from the keyboard.
    private var lastPointerLocation: CGPoint?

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

    var breadcrumb: [String] {
        submenuPathStack.last ?? []
    }

    var availableActions: [PaletteCommandAction] {
        PaletteCommandAction.actions(for: actionTarget)
    }

    /// The "Open Accessibility Settings" row added when MacCue cannot read menus.
    static let accessibilityPromptCommandID = "custom.accessibility"

    /// Commands that work without Accessibility (custom and built-in system commands).
    var hasCommandsBesidesAccessibilityPrompt: Bool {
        commands.contains { $0.id != Self.accessibilityPromptCommandID }
    }

    /// Without Accessibility, a compact banner replaces the full-panel guide as soon as there is
    /// anything else to search or show.
    var showsAccessibilityBanner: Bool {
        isAccessibilityMissing && emptyState != .accessibilityMissing
    }

    var hasMenuCommands: Bool {
        commands.contains { $0.source == .menu }
    }

    var emptyState: PaletteEmptyState? {
        let isQueryEmpty = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if isAccessibilityMissing, isQueryEmpty, !hasCommandsBesidesAccessibilityPrompt {
            return .accessibilityMissing
        }
        if isTargetAppDisabled {
            return .appDisabled
        }
        guard results.isEmpty else {
            return nil
        }
        if isLoading {
            return .loading
        }
        if !isQueryEmpty {
            return .noMatches
        }
        return .noMenus
    }

    func layoutInput(density: PaletteDensity) -> PaletteLayout.Input {
        PaletteLayout.Input(
            rowCount: results.count,
            sectionCount: sections.count,
            showsBreadcrumb: !submenuPathStack.isEmpty,
            showsAccessibilityBanner: showsAccessibilityBanner,
            showsError: lastErrorMessage != nil,
            showsEmptyState: emptyState != nil,
            actionsRowCount: isActionsMenuPresented ? availableActions.count : 0,
            isEditingAlias: isEditingAlias,
            density: density
        )
    }

    // MARK: - Presentation

    /// Starts a new presentation: replaces commands and clears query, scope and transient state.
    func update(commands: [Command], appName: String? = nil, appIcon: NSImage? = nil) {
        self.commands = commands
        self.appName = appName
        self.appIcon = appIcon
        searchIndex = search.makeIndex(for: commands)
        submenuPathStack = []
        savedSearchStates = []
        scopedSearchIndex = nil
        dismissActionsMenu()
        hoveredCommandID = nil
        lastPointerLocation = nil
        resetQuery(to: "")
    }

    /// Sets the query and always rebuilds results, even when the text is unchanged
    /// (the scope or command list may have changed underneath it).
    private func resetQuery(to newQuery: String) {
        if query == newQuery {
            selectedIndex = 0
            refreshResults()
        } else {
            query = newQuery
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
        if let target = actionTarget {
            actionTarget = commands.first { $0.id == target.id } ?? target
        }
    }

    func requestSearchFocus() {
        searchFocusRequest += 1
    }

    func command(matchingShortcut shortcut: String) -> Command? {
        commands
            .first { $0.isEnabled && $0.shortcut == shortcut }
    }

    // MARK: - Selection & hover

    func moveSelection(by delta: Int) {
        // Keyboard navigation owns the highlight until the mouse genuinely moves again.
        hoveredCommandID = nil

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

    func select(commandID: String) {
        if let index = results.firstIndex(where: { $0.command.id == commandID }) {
            selectedIndex = index
        }
    }

    /// Pointer entered (`isInside == true`) or left a row. Ignored unless the pointer really moved.
    func updateHover(commandID: String, isInside: Bool, pointerLocation: CGPoint) {
        if isInside {
            guard pointerLocation != lastPointerLocation else {
                return
            }
            lastPointerLocation = pointerLocation
            hoveredCommandID = commandID
        } else if hoveredCommandID == commandID {
            hoveredCommandID = nil
        }
    }

    // MARK: - Actions panel

    func toggleActionsMenu() {
        if isActionsMenuPresented {
            dismissActionsMenu()
        } else {
            presentActions(for: selectedCommand)
        }
    }

    func presentActions(for command: Command?) {
        if let command {
            select(commandID: command.id)
        }
        actionTarget = command
        actionsSelectedIndex = 0
        isEditingAlias = false
        isActionsMenuPresented = true
    }

    func dismissActionsMenu() {
        isActionsMenuPresented = false
        isEditingAlias = false
        actionTarget = nil
        actionsSelectedIndex = 0
        aliasDraft = ""
    }

    func moveActionSelection(by delta: Int) {
        let count = availableActions.count
        guard count > 0 else {
            return
        }
        actionsSelectedIndex = min(max(actionsSelectedIndex + delta, 0), count - 1)
    }

    /// Runs the action at `index` in `availableActions` (keyboard Return or a click).
    func activateAction(at index: Int) -> PaletteEffect {
        let actions = availableActions
        guard actions.indices.contains(index) else {
            return .handled
        }
        actionsSelectedIndex = index
        let target = actionTarget

        switch actions[index] {
        case .setAlias:
            guard let target else {
                return .handled
            }
            aliasDraft = target.aliases.joined(separator: ", ")
            isEditingAlias = true
            return .handled
        case .run:
            dismissActionsMenu()
            guard let target else {
                return .handled
            }
            return run(target)
        case .openSettings:
            dismissActionsMenu()
            return .request(.openSettings)
        case let action:
            dismissActionsMenu()
            guard let target else {
                return .handled
            }
            return .request(.commandAction(action, target))
        }
    }

    func commitAliasDraft() -> PaletteEffect {
        guard isEditingAlias, let target = actionTarget else {
            return .handled
        }

        let aliases = aliasDraft
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        dismissActionsMenu()
        requestSearchFocus()
        return .request(.setAliases(target, aliases))
    }

    func cancelAliasEditing() {
        isEditingAlias = false
        aliasDraft = ""
        requestSearchFocus()
    }

    // MARK: - Keyboard

    /// Interprets a routed key for the current mode (alias editor, actions panel, or list).
    func handle(_ action: PaletteKeyboardAction) -> PaletteEffect {
        if isEditingAlias {
            return handleInAliasEditor(action)
        }
        if isActionsMenuPresented {
            return handleInActionsMenu(action)
        }
        return handleInList(action)
    }

    private func handleInAliasEditor(_ action: PaletteKeyboardAction) -> PaletteEffect {
        switch action {
        case .executeSelection:
            return commitAliasDraft()
        case .dismiss:
            cancelAliasEditing()
            return .handled
        case .toggleActions:
            dismissActionsMenu()
            requestSearchFocus()
            return .handled
        case .moveSelection, .pageMove, .enterSubmenu, .exitSubmenu:
            return .handled
        case .executeShortcut, .toggleFavorite, .openSettings:
            return .unhandled
        }
    }

    private func handleInActionsMenu(_ action: PaletteKeyboardAction) -> PaletteEffect {
        switch action {
        case .moveSelection(let delta):
            moveActionSelection(by: delta)
            return .handled
        case .pageMove(let pages):
            moveActionSelection(by: pages * availableActions.count)
            return .handled
        case .executeSelection:
            return activateAction(at: actionsSelectedIndex)
        case .dismiss, .toggleActions:
            dismissActionsMenu()
            return .handled
        case .enterSubmenu, .exitSubmenu:
            return .handled
        case .toggleFavorite:
            guard let target = actionTarget, !target.isSubmenu else {
                return .handled
            }
            dismissActionsMenu()
            return .request(.commandAction(.toggleFavorite, target))
        case .openSettings:
            dismissActionsMenu()
            return .request(.openSettings)
        case .executeShortcut:
            dismissActionsMenu()
            return handleInList(action)
        }
    }

    private func handleInList(_ action: PaletteKeyboardAction) -> PaletteEffect {
        switch action {
        case .moveSelection(let delta):
            moveSelection(by: delta)
            return .handled
        case .pageMove(let pages):
            movePage(by: pages)
            return .handled
        case .executeSelection:
            guard let command = selectedCommand else {
                return .handled
            }
            return run(command)
        case .executeShortcut(let shortcut):
            guard let command = command(matchingShortcut: shortcut) else {
                return .unhandled
            }
            return .execute(command)
        case .enterSubmenu:
            // Consumed even when there is nothing to enter, so Tab never moves focus out of the field.
            enterSubmenuForSelection()
            return .handled
        case .exitSubmenu:
            exitSubmenu()
            return .handled
        case .toggleActions:
            presentActions(for: selectedCommand)
            return .handled
        case .toggleFavorite:
            guard let command = selectedCommand, !command.isSubmenu else {
                return .handled
            }
            return .request(.commandAction(.toggleFavorite, command))
        case .openSettings:
            return .request(.openSettings)
        case .dismiss:
            return exitSubmenu() ? .handled : .dismiss
        }
    }

    /// Return / click on a row: submenus drill in, everything else executes.
    func run(_ command: Command) -> PaletteEffect {
        if case .submenu(let path) = command.action {
            enterSubmenu(path: path)
            return .handled
        }
        return .execute(command)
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
        resetQuery(to: "")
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
        resetQuery(to: saved?.query ?? "")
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

    // MARK: - Results

    private func refreshResults() {
        var newSections: [PaletteSection] = []
        let isQueryEmpty = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        if let scope = submenuPathStack.last, let scopedSearchIndex {
            if isQueryEmpty {
                // Browsing a menu lists its direct children in menu order.
                results = scopedCommands
                    .filter { $0.isEnabled && $0.menuPath.count == scope.count + 1 }
                    .map { CommandSearchResult(command: $0, score: 0, matchSource: .discovery) }
            } else {
                results = search.search(query, in: scopedSearchIndex)
            }
        } else if isQueryEmpty {
            (results, newSections) = Self.grouped(search.search("", in: searchIndex))
        } else {
            results = search.search(query, in: searchIndex)
        }

        sections = newSections
        if selectedIndex >= results.count {
            selectedIndex = max(results.count - 1, 0)
        }
    }

    /// Splits discovery results into Favorites, Recent (newest first) and Commands,
    /// reordering them so section ranges are contiguous for keyboard navigation.
    static func grouped(_ results: [CommandSearchResult]) -> ([CommandSearchResult], [PaletteSection]) {
        let favorites = results.filter { $0.command.rankSignals.isFavorite }
        let recent = Array(results
            .filter { !$0.command.rankSignals.isFavorite && $0.command.rankSignals.lastUsedAt != nil }
            .sorted { ($0.command.rankSignals.lastUsedAt ?? .distantPast) > ($1.command.rankSignals.lastUsedAt ?? .distantPast) }
            .prefix(recentGroupLimit))
        let recentIDs = Set(recent.map(\.command.id))
        let others = results.filter { !$0.command.rankSignals.isFavorite && !recentIDs.contains($0.command.id) }

        var ordered: [CommandSearchResult] = []
        var sections: [PaletteSection] = []
        for (title, group) in [("Favorites", favorites), ("Recent", recent), ("Commands", others)] where !group.isEmpty {
            sections.append(PaletteSection(title: title, range: ordered.count..<(ordered.count + group.count)))
            ordered += group
        }
        return (ordered, sections)
    }
}
