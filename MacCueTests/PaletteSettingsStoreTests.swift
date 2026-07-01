import XCTest
@testable import MacCue

final class PaletteSettingsStoreTests: XCTestCase {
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

    func testDefaultsMatchPaletteSettings() {
        let store = PaletteSettingsStore(defaults: defaults)

        XCTAssertTrue(store.showCheckedStatus)
        XCTAssertFalse(store.commandShortcutOpensSettings)
    }

    func testSettingShowCheckedStatusPersists() {
        let store = PaletteSettingsStore(defaults: defaults)

        store.setShowCheckedStatus(false)

        XCTAssertFalse(PaletteSettingsStore(defaults: defaults).showCheckedStatus)
    }

    func testSettingCommandShortcutOpensSettingsPersists() {
        let store = PaletteSettingsStore(defaults: defaults)

        store.setCommandShortcutOpensSettings(true)

        XCTAssertTrue(PaletteSettingsStore(defaults: defaults).commandShortcutOpensSettings)
    }
}
