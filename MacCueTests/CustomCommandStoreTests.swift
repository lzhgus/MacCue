import XCTest
@testable import MacCue

final class CustomCommandStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "MacCueTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testDefaultsToNoCommands() {
        let store = CustomCommandStore(defaults: defaults)

        XCTAssertTrue(store.customCommands.isEmpty)
    }

    func testSavingCommandPersistsAndUpdatesExistingCommand() {
        let store = CustomCommandStore(defaults: defaults)
        let command = CustomCommand(
            id: "docs",
            title: "Open Docs",
            kind: .open,
            payload: "https://example.com",
            aliases: ["docs"]
        )

        store.save(command)
        var updatedCommand = command
        updatedCommand.title = "Open Product Docs"
        store.save(updatedCommand)

        let reloadedStore = CustomCommandStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.customCommands, [updatedCommand])
    }

    func testRemovingCommandPersists() {
        let store = CustomCommandStore(defaults: defaults)
        store.save(CustomCommand(id: "docs", title: "Open Docs", kind: .open, payload: "https://example.com"))

        store.remove(id: "docs")

        XCTAssertTrue(CustomCommandStore(defaults: defaults).customCommands.isEmpty)
    }
}
