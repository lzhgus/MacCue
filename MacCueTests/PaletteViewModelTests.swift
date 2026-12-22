import XCTest
@testable import MacCue

final class PaletteViewModelTests: XCTestCase {
    func testQueryChangeResetsSelectionToFirstResult() {
        let viewModel = PaletteViewModel(commands: [
            makeCommand(id: "copy", title: "Copy"),
            makeCommand(id: "copy-diagnostics", title: "Copy Diagnostics"),
        ])
        viewModel.moveSelection(by: 1)

        viewModel.query = "copy"

        XCTAssertEqual(viewModel.selectedCommand?.id, "copy")
    }

    func testUpdatingCommandsClearsPreviousQueryForNewPresentation() {
        let viewModel = PaletteViewModel(commands: [
            makeCommand(id: "copy", title: "Copy"),
        ])
        viewModel.query = "copy"

        viewModel.update(commands: [
            makeCommand(id: "close", title: "Close Window"),
        ])

        XCTAssertEqual(viewModel.query, "")
        XCTAssertEqual(viewModel.selectedCommand?.id, "close")
    }

    func testRequestSearchFocusPublishesNewRequest() {
        let viewModel = PaletteViewModel()
        let initialRequest = viewModel.searchFocusRequest

        viewModel.requestSearchFocus()

        XCTAssertGreaterThan(viewModel.searchFocusRequest, initialRequest)
    }

    func testFindsCommandMatchingShortcutInAllCommandsWhenFilteredOut() {
        let viewModel = PaletteViewModel(commands: [
            makeCommand(id: "settings", title: "Settings…", shortcut: "⌘,"),
            makeCommand(id: "copy", title: "Copy", shortcut: "⌘C"),
        ])
        viewModel.query = "copy"

        XCTAssertEqual(viewModel.command(matchingShortcut: "⌘,")?.id, "settings")
    }

    func testSelectedCommandIDTracksMovedSelection() {
        let viewModel = PaletteViewModel(commands: [
            makeCommand(id: "first", title: "First"),
            makeCommand(id: "second", title: "Second"),
        ])

        viewModel.moveSelection(by: 1)

        XCTAssertEqual(viewModel.selectedCommandID, "second")
    }

    func testUpdatingCommandsStoresPresentedApplicationName() {
        let viewModel = PaletteViewModel()

        viewModel.update(
            commands: [makeCommand(id: "chat", title: "Chat…")],
            appName: "Dia"
        )

        XCTAssertEqual(viewModel.appName, "Dia")
    }

    func testEveryQueryChangeResetsSelectionEvenWhenResultsKeepCount() {
        let viewModel = PaletteViewModel(commands: [
            makeCommand(id: "copy", title: "Copy"),
            makeCommand(id: "copy-link", title: "Copy Link"),
        ])
        viewModel.query = "cop"
        viewModel.moveSelection(by: 1)
        XCTAssertEqual(viewModel.selectedIndex, 1)

        viewModel.query = "copy"

        XCTAssertEqual(viewModel.selectedIndex, 0)
    }

    func testExposesPresentationStateDefaults() {
        let viewModel = PaletteViewModel()

        XCTAssertFalse(viewModel.isLoading)
        XCTAssertNil(viewModel.lastErrorMessage)
        XCTAssertFalse(viewModel.isTargetAppDisabled)
        XCTAssertFalse(viewModel.isAccessibilityMissing)
        XCTAssertFalse(viewModel.isActionsMenuPresented)
        XCTAssertEqual(viewModel.submenuPathStack, [])
    }

    func testReplaceCommandsKeepsQueryAndSelectedCommand() {
        let viewModel = PaletteViewModel(commands: [
            makeCommand(id: "copy", title: "Copy"),
            makeCommand(id: "copy-link", title: "Copy Link"),
        ])
        viewModel.query = "copy"
        viewModel.moveSelection(by: 1)

        viewModel.replaceCommands([
            makeCommand(id: "copy-path", title: "Copy Path"),
            makeCommand(id: "copy", title: "Copy"),
            makeCommand(id: "copy-link", title: "Copy Link"),
        ])

        XCTAssertEqual(viewModel.query, "copy")
        XCTAssertEqual(viewModel.selectedCommandID, "copy-link")
    }

    func testPageMoveJumpsByPageAndClamps() {
        let viewModel = PaletteViewModel(commands: (0..<20).map {
            makeCommand(id: "c\($0)", title: "Command \($0)")
        })
        viewModel.query = "command"

        viewModel.movePage(by: 1)
        XCTAssertEqual(viewModel.selectedIndex, PaletteViewModel.pageSize)

        viewModel.movePage(by: 5)
        XCTAssertEqual(viewModel.selectedIndex, viewModel.results.count - 1)

        viewModel.movePage(by: -10)
        XCTAssertEqual(viewModel.selectedIndex, 0)
    }

    func testToggleActionsMenu() {
        let viewModel = PaletteViewModel()

        viewModel.toggleActionsMenu()
        XCTAssertTrue(viewModel.isActionsMenuPresented)
        viewModel.toggleActionsMenu()
        XCTAssertFalse(viewModel.isActionsMenuPresented)
    }

    // MARK: - Submenus

    func testEnteringSubmenuListsDirectChildrenInMenuOrder() {
        let viewModel = PaletteViewModel(commands: menuTree())

        viewModel.enterSubmenu(path: ["File", "Open Recent"])

        XCTAssertEqual(viewModel.submenuPathStack, [["File", "Open Recent"]])
        XCTAssertEqual(viewModel.results.map(\.command.id), ["recent-b", "recent-a", "clear"])
    }

    func testSearchInsideSubmenuIsScopedToDescendants() {
        let viewModel = PaletteViewModel(commands: menuTree())
        viewModel.enterSubmenu(path: ["File", "Open Recent"])

        viewModel.query = "a"

        XCTAssertFalse(viewModel.results.contains { $0.command.id == "save" })
        XCTAssertTrue(viewModel.results.contains { $0.command.id == "recent-a" })
    }

    func testExitSubmenuRestoresQueryAndSelection() {
        let viewModel = PaletteViewModel(commands: menuTree())
        viewModel.query = "file"
        viewModel.moveSelection(by: 1)
        let previousSelection = viewModel.selectedCommandID

        viewModel.enterSubmenu(path: ["File", "Open Recent"])
        viewModel.query = "clear"
        XCTAssertTrue(viewModel.exitSubmenu())

        XCTAssertEqual(viewModel.query, "file")
        XCTAssertEqual(viewModel.selectedCommandID, previousSelection)
        XCTAssertEqual(viewModel.submenuPathStack, [])
        XCTAssertFalse(viewModel.exitSubmenu())
    }

    func testTabOnSubmenuEntersItAndTabOnLeafEntersItsParentMenu() {
        let viewModel = PaletteViewModel(commands: menuTree())
        viewModel.query = "open recent"
        XCTAssertEqual(viewModel.selectedCommandID, "recent-menu")

        XCTAssertTrue(viewModel.enterSubmenuForSelection())
        XCTAssertEqual(viewModel.submenuPathStack.last, ["File", "Open Recent"])

        viewModel.exitSubmenu()
        viewModel.query = "save"
        XCTAssertEqual(viewModel.selectedCommandID, "save")
        XCTAssertTrue(viewModel.enterSubmenuForSelection())
        XCTAssertEqual(viewModel.submenuPathStack.last, ["File"])
        XCTAssertEqual(viewModel.results.map(\.command.id), ["save", "recent-menu"])
    }

    func testNewPresentationClearsSubmenuStack() {
        let viewModel = PaletteViewModel(commands: menuTree())
        viewModel.enterSubmenu(path: ["File"])

        viewModel.update(commands: menuTree())

        XCTAssertEqual(viewModel.submenuPathStack, [])
    }

    private func menuTree() -> [Command] {
        [
            makeCommand(id: "save", title: "Save", path: ["File", "Save"]),
            makeCommand(id: "recent-menu", title: "Open Recent", path: ["File", "Open Recent"], isSubmenu: true),
            makeCommand(id: "recent-b", title: "Beta.txt", path: ["File", "Open Recent", "Beta.txt"]),
            makeCommand(id: "recent-a", title: "Alpha.txt", path: ["File", "Open Recent", "Alpha.txt"]),
            makeCommand(id: "clear", title: "Clear Menu", path: ["File", "Open Recent", "Clear Menu"]),
        ]
    }

    private func makeCommand(
        id: String,
        title: String,
        shortcut: String = "⌘C",
        path: [String]? = nil,
        isSubmenu: Bool = false
    ) -> Command {
        let menuPath = path ?? ["Edit", title]
        return Command(
            id: id,
            source: .menu,
            appScope: "com.example.app",
            title: title,
            subtitle: nil,
            menuPath: path ?? ["Edit"],
            shortcut: path == nil ? shortcut : nil,
            aliases: [],
            searchTokens: [],
            isEnabled: true,
            isChecked: false,
            rankSignals: .init(),
            action: isSubmenu ? .submenu(path: menuPath) : .menu(path: menuPath)
        )
    }
}
