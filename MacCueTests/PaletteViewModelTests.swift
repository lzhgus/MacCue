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

    private func makeCommand(id: String, title: String, shortcut: String = "⌘C") -> Command {
        Command(
            id: id,
            source: .menu,
            appScope: "com.example.app",
            title: title,
            subtitle: nil,
            menuPath: ["Edit"],
            shortcut: shortcut,
            aliases: [],
            searchTokens: [],
            isEnabled: true,
            isChecked: false,
            rankSignals: .init(),
            action: .menu(path: ["Edit", title])
        )
    }
}
