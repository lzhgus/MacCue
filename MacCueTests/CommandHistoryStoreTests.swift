import XCTest
@testable import MacCue

final class CommandHistoryStoreTests: XCTestCase {
    private var suiteName: String!
    private var userDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "MacCueTests.CommandHistoryStore.\(UUID().uuidString)"
        userDefaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        userDefaults.removePersistentDomain(forName: suiteName)
        userDefaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testDefaultRankSignalsAreEmpty() {
        let store = makeStore()

        XCTAssertEqual(store.rankSignals(for: "menu:copy"), CommandRankSignals())
    }

    func testRecordUsageIncrementsCountAndStoresLastUsedDate() {
        let store = makeStore()
        let firstDate = Date(timeIntervalSince1970: 100)
        let secondDate = Date(timeIntervalSince1970: 200)

        store.recordUsage(for: "menu:copy", at: firstDate)
        store.recordUsage(for: "menu:copy", at: secondDate)

        XCTAssertEqual(
            store.rankSignals(for: "menu:copy"),
            CommandRankSignals(isFavorite: false, usageCount: 2, lastUsedAt: secondDate)
        )
    }

    func testEntriesReturnStoredUsageSortedByMostRecentUse() {
        let store = makeStore()

        store.recordUsage(for: "menu:older", at: Date(timeIntervalSince1970: 100))
        store.recordUsage(for: "menu:newer", at: Date(timeIntervalSince1970: 200))

        XCTAssertEqual(
            store.entries(),
            [
                CommandHistoryEntry(
                    commandID: "menu:newer",
                    usageCount: 1,
                    lastUsedAt: Date(timeIntervalSince1970: 200),
                    isFavorite: false
                ),
                CommandHistoryEntry(
                    commandID: "menu:older",
                    usageCount: 1,
                    lastUsedAt: Date(timeIntervalSince1970: 100),
                    isFavorite: false
                )
            ]
        )
    }

    func testFavoriteCanBeSetWithoutUsageHistory() {
        let store = makeStore()

        store.setFavorite(true, for: "menu:copy")

        XCTAssertEqual(
            store.rankSignals(for: "menu:copy"),
            CommandRankSignals(isFavorite: true, usageCount: 0, lastUsedAt: nil)
        )
    }

    func testClearRemovesUsageAndFavorites() {
        let store = makeStore()

        store.recordUsage(for: "menu:copy", at: Date(timeIntervalSince1970: 100))
        store.setFavorite(true, for: "menu:copy")
        store.clear()

        XCTAssertEqual(store.rankSignals(for: "menu:copy"), CommandRankSignals())
    }

    private func makeStore() -> CommandHistoryStore {
        CommandHistoryStore(userDefaults: userDefaults, storageKey: "history")
    }
}
