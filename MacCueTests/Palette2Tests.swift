import AppKit
import XCTest
@testable import MacCue

// MARK: - Actions panel keyboard routing

final class PaletteActionsRoutingTests: XCTestCase {
    private func makeViewModel() -> PaletteViewModel {
        PaletteViewModel(commands: [
            makePaletteCommand(id: "menu:app:Edit/Copy", title: "Copy", path: ["Edit", "Copy"], aliases: ["dup"]),
            makePaletteCommand(id: "menu:app:Edit/Paste", title: "Paste", path: ["Edit", "Paste"]),
        ])
    }

    func testCommandKOpensActionsForSelectionAndArrowsMoveInsideIt() {
        let viewModel = makeViewModel()

        XCTAssertEqual(viewModel.handle(.toggleActions), .handled)
        XCTAssertTrue(viewModel.isActionsMenuPresented)
        XCTAssertEqual(viewModel.actionTarget?.title, "Copy")

        XCTAssertEqual(viewModel.handle(.moveSelection(1)), .handled)
        XCTAssertEqual(viewModel.actionsSelectedIndex, 1)
        // The list selection must not move while the actions panel owns the arrows.
        XCTAssertEqual(viewModel.selectedCommand?.title, "Copy")

        XCTAssertEqual(viewModel.handle(.moveSelection(-5)), .handled)
        XCTAssertEqual(viewModel.actionsSelectedIndex, 0)
    }

    func testReturnActivatesSelectedAction() {
        let viewModel = makeViewModel()
        _ = viewModel.handle(.toggleActions)
        let copyIndex = try! XCTUnwrap(viewModel.availableActions.firstIndex(of: .copyMenuPath))
        _ = viewModel.handle(.moveSelection(copyIndex))

        let effect = viewModel.handle(.executeSelection)

        XCTAssertEqual(effect, .request(.commandAction(.copyMenuPath, viewModel.selectedCommand!)))
        XCTAssertFalse(viewModel.isActionsMenuPresented)
    }

    func testReturnOnRunExecutesTarget() {
        let viewModel = makeViewModel()
        _ = viewModel.handle(.toggleActions)

        XCTAssertEqual(viewModel.handle(.executeSelection), .execute(viewModel.selectedCommand!))
    }

    func testEscapeClosesActionsBeforeDismissingPalette() {
        let viewModel = makeViewModel()
        _ = viewModel.handle(.toggleActions)

        XCTAssertEqual(viewModel.handle(.dismiss), .handled)
        XCTAssertFalse(viewModel.isActionsMenuPresented)
        XCTAssertEqual(viewModel.handle(.dismiss), .dismiss)
    }

    func testFavoriteShortcutInsideActionsTargetsActionCommand() {
        let viewModel = makeViewModel()
        _ = viewModel.handle(.toggleActions)

        XCTAssertEqual(viewModel.handle(.toggleFavorite), .request(.commandAction(.toggleFavorite, viewModel.selectedCommand!)))
        XCTAssertFalse(viewModel.isActionsMenuPresented)
    }

    func testCommandShortcutClosesActionsAndRunsMatchingCommand() {
        let viewModel = makeViewModel()
        _ = viewModel.handle(.toggleActions)

        XCTAssertEqual(viewModel.handle(.executeShortcut("⌘C")), .execute(viewModel.selectedCommand!))
        XCTAssertFalse(viewModel.isActionsMenuPresented)
    }

    func testAliasEditorCommitsTrimmedAliases() {
        let viewModel = makeViewModel()
        let target = viewModel.selectedCommand!
        _ = viewModel.handle(.toggleActions)
        let aliasIndex = try! XCTUnwrap(viewModel.availableActions.firstIndex(of: .setAlias))
        _ = viewModel.handle(.moveSelection(aliasIndex))

        XCTAssertEqual(viewModel.handle(.executeSelection), .handled)
        XCTAssertTrue(viewModel.isEditingAlias)
        XCTAssertEqual(viewModel.aliasDraft, "dup")

        // Arrows are swallowed while typing; they must not move any selection.
        XCTAssertEqual(viewModel.handle(.moveSelection(1)), .handled)
        XCTAssertEqual(viewModel.selectedCommand, target)

        viewModel.aliasDraft = " dup , clone,, "
        XCTAssertEqual(viewModel.handle(.executeSelection), .request(.setAliases(target, ["dup", "clone"])))
        XCTAssertFalse(viewModel.isEditingAlias)
        XCTAssertFalse(viewModel.isActionsMenuPresented)
    }

    func testEscapeInAliasEditorReturnsToActionsList() {
        let viewModel = makeViewModel()
        _ = viewModel.handle(.toggleActions)
        let aliasIndex = viewModel.availableActions.firstIndex(of: .setAlias)!
        _ = viewModel.activateAction(at: aliasIndex)

        XCTAssertEqual(viewModel.handle(.dismiss), .handled)
        XCTAssertFalse(viewModel.isEditingAlias)
        XCTAssertTrue(viewModel.isActionsMenuPresented)
    }

    func testEscapeInSubmenuGoesBackInsteadOfDismissing() {
        let viewModel = PaletteViewModel(commands: [
            makePaletteCommand(id: "submenu", title: "Open Recent", path: ["File", "Open Recent"], isSubmenu: true),
            makePaletteCommand(id: "a", title: "A.txt", path: ["File", "Open Recent", "A.txt"]),
        ])
        viewModel.enterSubmenu(path: ["File", "Open Recent"])

        XCTAssertEqual(viewModel.handle(.dismiss), .handled)
        XCTAssertTrue(viewModel.submenuPathStack.isEmpty)
        XCTAssertEqual(viewModel.handle(.dismiss), .dismiss)
    }

    func testUnknownShortcutIsLeftForTheTextField() {
        XCTAssertEqual(makeViewModel().handle(.executeShortcut("⌘Z")), .unhandled)
    }
}

// MARK: - Action lists and requests

final class PaletteCommandActionTests: XCTestCase {
    func testActionsDependOnCommandKind() {
        let menu = makePaletteCommand(id: "m", title: "Copy", path: ["Edit", "Copy"])
        let submenu = makePaletteCommand(id: "s", title: "Recent", path: ["File", "Recent"], isSubmenu: true)
        let custom = makeCustomPaletteCommand(CustomCommand(id: "1", title: "Deploy", kind: .shellScript, payload: "make"))

        XCTAssertEqual(PaletteCommandAction.actions(for: nil), [.openSettings])
        XCTAssertEqual(PaletteCommandAction.actions(for: menu), [.run, .toggleFavorite, .setAlias, .copyMenuPath, .hideInApp, .openSettings])
        XCTAssertEqual(PaletteCommandAction.actions(for: submenu), [.run, .copyMenuPath, .hideInApp, .openSettings])
        XCTAssertEqual(PaletteCommandAction.actions(for: custom), [.run, .toggleFavorite, .editCommand, .duplicateCommand, .deleteCommand])
    }

    func testRequestsThatOpenAnotherWindowClosePalette() {
        let command = makePaletteCommand(id: "m", title: "Copy", path: ["Edit", "Copy"])

        XCTAssertTrue(PaletteRequest.openSettings.closesPalette)
        XCTAssertTrue(PaletteRequest.commandAction(.editCommand, command).closesPalette)
        XCTAssertFalse(PaletteRequest.commandAction(.hideInApp, command).closesPalette)
        XCTAssertFalse(PaletteRequest.setAliases(command, []).closesPalette)
    }
}

// MARK: - Grouping

final class PaletteGroupingTests: XCTestCase {
    func testEmptyRootQueryGroupsFavoritesRecentAndCommands() {
        let now = Date()
        let viewModel = PaletteViewModel(commands: [
            // Discovery lists unused commands only when they have a shortcut.
            makePaletteCommand(id: "plain", title: "Plain", shortcut: "⌘L"),
            makePaletteCommand(id: "hidden", title: "No Shortcut"),
            makePaletteCommand(id: "old", title: "Old", signals: CommandRankSignals(usageCount: 1, lastUsedAt: now.addingTimeInterval(-100))),
            makePaletteCommand(id: "fav", title: "Fav", signals: CommandRankSignals(isFavorite: true)),
            makePaletteCommand(id: "new", title: "New", signals: CommandRankSignals(usageCount: 1, lastUsedAt: now)),
        ])

        XCTAssertEqual(viewModel.sections.map(\.title), ["Favorites", "Recent", "Commands"])
        XCTAssertEqual(viewModel.results.map(\.command.id), ["fav", "new", "old", "plain"])
        XCTAssertEqual(viewModel.sections.map(\.range), [0..<1, 1..<3, 3..<4])
        XCTAssertEqual(viewModel.selectedCommand?.id, "fav")
    }

    func testSearchingDropsSections() {
        let viewModel = PaletteViewModel(commands: [
            makePaletteCommand(id: "fav", title: "Copy", signals: CommandRankSignals(isFavorite: true)),
        ])

        viewModel.query = "co"

        XCTAssertTrue(viewModel.sections.isEmpty)
        XCTAssertEqual(viewModel.results.count, 1)
    }
}

// MARK: - Layout & scrolling

final class PaletteLayoutTests: XCTestCase {
    private let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)

    func testHeightGrowsWithRowsUntilDensityCap() {
        func height(_ rows: Int, _ density: PaletteDensity) -> CGFloat {
            PaletteLayout.totalHeight(.init(rowCount: rows, density: density))
        }

        XCTAssertLessThan(height(2, .comfortable), height(5, .comfortable))
        XCTAssertEqual(height(8, .comfortable), height(40, .comfortable))
        XCTAssertLessThan(height(7, .comfortable), height(8, .comfortable))
        XCTAssertEqual(height(11, .compact), height(40, .compact))
        XCTAssertLessThan(height(10, .compact), height(11, .compact))
        XCTAssertEqual(height(40, .comfortable), PaletteLayout.maximumHeight(density: .comfortable) - PaletteLayout.breadcrumbHeight - PaletteLayout.accessibilityBannerHeight - PaletteLayout.errorBannerHeight)
    }

    func testEmptyStateAndActionsPanelHaveMinimumHeights() {
        let empty = PaletteLayout.listHeight(.init(rowCount: 0, showsEmptyState: true, density: .comfortable))
        XCTAssertEqual(empty, PaletteLayout.emptyStateHeight)

        let withActions = PaletteLayout.listHeight(.init(rowCount: 1, actionsRowCount: 6, density: .compact))
        XCTAssertGreaterThanOrEqual(withActions, 6 * PaletteLayout.actionRowHeight + PaletteLayout.actionsPanelPadding)
    }

    func testResizingKeepsTopEdgeFixed() {
        let current = NSRect(x: 390, y: 400, width: 660, height: 300)

        let grown = PaletteLayout.frame(contentHeight: 450, currentFrame: current, visibleFrame: screen, maximumHeight: 500)
        let shrunk = PaletteLayout.frame(contentHeight: 150, currentFrame: current, visibleFrame: screen, maximumHeight: 500)

        XCTAssertEqual(grown.maxY, current.maxY)
        XCTAssertEqual(shrunk.maxY, current.maxY)
        XCTAssertEqual(grown.height, 450)
        XCTAssertEqual(shrunk.height, 150)
        XCTAssertEqual(grown.minX, current.minX)
    }

    func testInitialPlacementIsAboveCenterAndLeavesRoomToGrow() {
        let maximum = PaletteLayout.maximumHeight(density: .comfortable)
        for visible in [screen, NSRect(x: 0, y: 0, width: 800, height: 575), NSRect(x: -1280, y: 200, width: 1280, height: 776)] {
            let small = PaletteLayout.frame(contentHeight: 200, currentFrame: nil, visibleFrame: visible, maximumHeight: maximum)
            let full = PaletteLayout.frame(contentHeight: maximum, currentFrame: small, visibleFrame: visible, maximumHeight: maximum)

            XCTAssertEqual(small.midX, visible.midX, accuracy: 1)
            XCTAssertGreaterThan(small.midY, visible.midY, "\(small) in \(visible)")
            // Growing to the tallest palette must not move the top edge or leave the screen.
            XCTAssertEqual(full.maxY, small.maxY)
            XCTAssertTrue(visible.insetBy(dx: 0, dy: PaletteLayout.screenMargin - 1).contains(full), "\(full) in \(visible)")
        }
    }

    func testFrameIsPulledBackOnScreenWhenGrowthWouldOverflow() {
        let nearBottom = NSRect(x: 100, y: 20, width: 660, height: 100)

        let frame = PaletteLayout.frame(contentHeight: 400, currentFrame: nearBottom, visibleFrame: screen, maximumHeight: 500)

        XCTAssertEqual(frame.minY, screen.minY + PaletteLayout.screenMargin)
        XCTAssertEqual(frame.height, 400)
    }

    func testTallContentIsClampedToScreen() {
        let tiny = NSRect(x: 0, y: 0, width: 800, height: 300)

        let frame = PaletteLayout.frame(contentHeight: 600, currentFrame: nil, visibleFrame: tiny, maximumHeight: 600)

        XCTAssertEqual(frame.height, 300 - 2 * PaletteLayout.screenMargin)
        XCTAssertTrue(tiny.contains(frame))
    }

    func testScrollOnlyWhenSelectionLeavesViewport() {
        XCTAssertEqual(PaletteScrollPolicy.decision(selectedRowFrame: 10...58, viewportHeight: 300, isMovingDown: true), .none)
        XCTAssertEqual(PaletteScrollPolicy.decision(selectedRowFrame: 280...328, viewportHeight: 300, isMovingDown: true), .alignBottom)
        XCTAssertEqual(PaletteScrollPolicy.decision(selectedRowFrame: -20...28, viewportHeight: 300, isMovingDown: false), .alignTop)
        XCTAssertEqual(PaletteScrollPolicy.decision(selectedRowFrame: nil, viewportHeight: 300, isMovingDown: false), .alignTop)
    }

    func testViewModelLayoutInputReflectsState() {
        let viewModel = PaletteViewModel(commands: [makePaletteCommand(id: "a", title: "Copy")])
        viewModel.lastErrorMessage = "Boom"
        _ = viewModel.handle(.toggleActions)

        let input = viewModel.layoutInput(density: .compact)

        XCTAssertEqual(input.rowCount, 1)
        XCTAssertTrue(input.showsError)
        XCTAssertEqual(input.actionsRowCount, viewModel.availableActions.count)
        XCTAssertEqual(input.density, .compact)
    }
}

// MARK: - Request handler (favorite, alias, hide, copy, duplicate, delete)

final class PaletteRequestHandlerTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var rulesStore: RulesStore!
    private var customStore: CustomCommandStore!
    private var historyStore: CommandHistoryStore!
    private var pasteboard: NSPasteboard!
    private var handler: PaletteRequestHandler!

    override func setUp() {
        super.setUp()
        suiteName = "MacCueTests.Requests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        rulesStore = RulesStore(defaults: defaults)
        customStore = CustomCommandStore(defaults: defaults)
        historyStore = CommandHistoryStore(userDefaults: defaults)
        // A private pasteboard keeps tests off the user's clipboard.
        pasteboard = NSPasteboard(name: NSPasteboard.Name("MacCueTests.\(UUID().uuidString)"))
        handler = PaletteRequestHandler(rulesStore: rulesStore, customCommandStore: customStore, historyStore: historyStore, pasteboard: pasteboard)
    }

    override func tearDown() {
        pasteboard.releaseGlobally()
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testHideMenuItemAddsScopedRuleOnce() {
        let command = makePaletteCommand(id: "m", title: "Copy", path: ["Edit", "Copy"])

        XCTAssertEqual(handler.handle(.hideInApp, command: command), .refreshPalette)
        XCTAssertEqual(handler.handle(.hideInApp, command: command), .none)

        XCTAssertEqual(rulesStore.menuBlacklistRules.count, 1)
        let rule = rulesStore.menuBlacklistRules[0]
        XCTAssertEqual(rule.appScope, "com.example.app")
        XCTAssertEqual(rule.targetPath, ["Edit", "Copy"])
        XCTAssertEqual(rule.mode, .excludeSelf)
    }

    func testHideSubmenuHidesItsChildrenToo() {
        let command = makePaletteCommand(id: "s", title: "Recent", path: ["File", "Recent"], isSubmenu: true)

        _ = handler.handle(.hideInApp, command: command)

        XCTAssertEqual(rulesStore.menuBlacklistRules.first?.mode, .excludeSelfAndChildren)
    }

    func testHiddenItemDisappearsFromRebuiltCommands() {
        let item = ScannedMenuItem(id: "copy", title: "Copy", menuPath: ["Edit", "Copy"], shortcut: "⌘C", isEnabled: true, isChecked: false, children: [], element: nil)
        let commands = { CommandIndex().commands(from: [item], customCommands: [], appScope: "com.example.app", menuBlacklistRules: self.rulesStore.menuBlacklistRules) }
        let command = try! XCTUnwrap(commands().first { $0.title == "Copy" })

        _ = handler.handle(.hideInApp, command: command)

        XCTAssertFalse(commands().contains { $0.title == "Copy" })
    }

    func testSetAliasesOnMenuCommandStoresAliasRule() {
        let command = makePaletteCommand(id: "m", title: "Copy", path: ["Edit", "Copy"])

        XCTAssertEqual(handler.setAliases(["dup"], for: command), .refreshPalette)

        XCTAssertEqual(rulesStore.aliases(forMenuPath: ["Edit", "Copy"], appScope: "com.example.app"), ["dup"])
    }

    func testSetAliasesOnCustomCommandUpdatesStoredCommand() {
        let custom = CustomCommand(id: "1", title: "Deploy", kind: .shellScript, payload: "make")
        customStore.save(custom)

        XCTAssertEqual(handler.setAliases(["ship"], for: makeCustomPaletteCommand(custom)), .refreshPalette)

        XCTAssertEqual(customStore.customCommands.first?.aliases, ["ship"])
    }

    func testToggleFavoriteFlips() {
        let command = makePaletteCommand(id: "menu:x", title: "Copy", path: ["Edit", "Copy"])

        _ = handler.handle(.toggleFavorite, command: command)
        XCTAssertTrue(historyStore.rankSignals(for: "menu:x").isFavorite)
        _ = handler.handle(.toggleFavorite, command: command)
        XCTAssertFalse(historyStore.rankSignals(for: "menu:x").isFavorite)
    }

    func testCopyMenuPathWritesPathToPasteboard() {
        let command = makePaletteCommand(id: "m", title: "Copy", path: ["Edit", "Copy"])

        XCTAssertEqual(handler.handle(.copyMenuPath, command: command), .none)

        XCTAssertEqual(pasteboard.string(forType: .string), "Edit › Copy")
    }

    func testCustomCommandEditDuplicateDelete() {
        let custom = CustomCommand(id: "1", title: "Deploy", kind: .shellScript, payload: "make", aliases: ["d"])
        customStore.save(custom)
        let command = makeCustomPaletteCommand(custom)

        XCTAssertEqual(handler.handle(.editCommand, command: command), .openSettings(tab: .commands, editingCustomCommandID: "1"))

        XCTAssertEqual(handler.handle(.duplicateCommand, command: command), .refreshPalette)
        XCTAssertEqual(customStore.customCommands.map(\.title), ["Deploy", "Deploy Copy"])
        XCTAssertNotEqual(customStore.customCommands[1].id, "1")

        XCTAssertEqual(handler.handle(.deleteCommand, command: command), .confirmDelete(custom))
        XCTAssertEqual(customStore.customCommands.count, 2, "Deleting waits for confirmation")
        handler.deleteCustomCommand(id: "1")
        XCTAssertEqual(customStore.customCommands.map(\.title), ["Deploy Copy"])
    }
}

// MARK: - Window controller & appearance

final class PaletteWindowAppearanceTests: XCTestCase {
    func testAppearanceModeMapping() {
        XCTAssertNil(MacCueTheme.nsAppearance(for: .system))
        XCTAssertEqual(MacCueTheme.nsAppearance(for: .light)?.name, .aqua)
        XCTAssertEqual(MacCueTheme.nsAppearance(for: .dark)?.name, .darkAqua)
    }

    func testPaletteWindowAppliesAppearanceLive() {
        let suiteName = "MacCueTests.Appearance.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = PaletteSettingsStore(defaults: defaults)
        store.setAppearanceMode(.dark)
        let controller = PaletteWindowController(settingsStore: store, onExecute: { _ in })

        XCTAssertEqual(controller.window?.appearance?.name, .darkAqua)
        controller.applyAppearance(.system)
        XCTAssertNil(controller.window?.appearance)
    }

    func testRequestsFromViewAreForwarded() {
        var requests: [PaletteRequest] = []
        let controller = PaletteWindowController(onExecute: { _ in }, onRequest: { requests.append($0) })
        controller.viewModel.update(commands: [makePaletteCommand(id: "a", title: "Copy")])

        // Keyboard and clicks both funnel through the view model's effects.
        let effect = controller.viewModel.handle(.toggleFavorite)
        XCTAssertEqual(effect, .request(.commandAction(.toggleFavorite, controller.viewModel.selectedCommand!)))
        XCTAssertTrue(requests.isEmpty, "Nothing is forwarded until the controller applies the effect")
    }
}

// MARK: - Helpers

func makePaletteCommand(
    id: String,
    title: String,
    path: [String]? = nil,
    isSubmenu: Bool = false,
    aliases: [String] = [],
    shortcut: String? = nil,
    signals: CommandRankSignals = CommandRankSignals()
) -> Command {
    let menuPath = path ?? ["Edit", title]
    return Command(
        id: id,
        source: .menu,
        appScope: "com.example.app",
        title: title,
        subtitle: menuPath.dropLast().joined(separator: " › "),
        menuPath: menuPath,
        shortcut: shortcut ?? (title == "Copy" ? "⌘C" : nil),
        aliases: aliases,
        searchTokens: [],
        isEnabled: true,
        isChecked: false,
        rankSignals: signals,
        action: isSubmenu ? .submenu(path: menuPath) : .menu(path: menuPath)
    )
}

func makeCustomPaletteCommand(_ custom: CustomCommand) -> Command {
    Command(
        id: "custom:\(custom.id)",
        source: .custom,
        appScope: custom.appScope,
        title: custom.title,
        subtitle: nil,
        menuPath: [],
        shortcut: nil,
        aliases: custom.aliases,
        searchTokens: [],
        isEnabled: true,
        isChecked: false,
        rankSignals: CommandRankSignals(),
        action: .custom(custom)
    )
}

final class PaletteQueryReassignmentTests: XCTestCase {
    func testReassigningSameQueryKeepsSelection() {
        let viewModel = PaletteViewModel(commands: [
            makePaletteCommand(id: "a", title: "Copy"),
            makePaletteCommand(id: "b", title: "Cut", shortcut: "⌘X"),
        ])
        viewModel.moveSelection(by: 1)

        // SwiftUI's TextField writes the unchanged value back on focus changes.
        viewModel.query = viewModel.query

        XCTAssertEqual(viewModel.selectedIndex, 1)
    }

    func testEnteringAndLeavingSubmenuWithEmptyQueryRefreshesResults() {
        let viewModel = PaletteViewModel(commands: [
            makePaletteCommand(id: "recent", title: "Open Recent", path: ["File", "Open Recent"], isSubmenu: true, shortcut: "⌥⌘O"),
            makePaletteCommand(id: "a", title: "A.txt", path: ["File", "Open Recent", "A.txt"]),
        ])
        XCTAssertEqual(viewModel.results.map(\.command.id), ["recent"])

        viewModel.enterSubmenu(path: ["File", "Open Recent"])
        XCTAssertEqual(viewModel.results.map(\.command.id), ["a"])

        viewModel.exitSubmenu()
        XCTAssertEqual(viewModel.results.map(\.command.id), ["recent"])
    }
}
