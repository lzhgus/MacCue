import XCTest
@testable import MacCue

final class RulesStoreTests: XCTestCase {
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

    func testDefaultAppBehaviorIsEnabled() {
        let store = RulesStore(defaults: defaults)

        XCTAssertEqual(store.behavior(for: "com.example.app"), .enabled)
    }

    func testDefaultAppBehaviorPersistsAndAppliesToUnconfiguredApps() {
        let store = RulesStore(defaults: defaults)

        store.setDefaultBehavior(.disabled)

        let reloadedStore = RulesStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.defaultBehavior, .disabled)
        XCTAssertEqual(reloadedStore.behavior(for: "com.example.other"), .disabled)
    }

    func testSpecificAppBehaviorOverridesDefaultBehavior() {
        let store = RulesStore(defaults: defaults)

        store.setDefaultBehavior(.disabled)
        store.setBehavior(.enabled, for: "com.example.app")

        let reloadedStore = RulesStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.behavior(for: "com.example.app"), .enabled)
    }

    func testDisabledAppRulePersists() {
        let store = RulesStore(defaults: defaults)
        store.setBehavior(.disabled, for: "com.example.app")

        let reloadedStore = RulesStore(defaults: defaults)

        XCTAssertEqual(reloadedStore.behavior(for: "com.example.app"), .disabled)
    }

    func testAppBehaviorSettingsAreListedByBundleID() {
        let store = RulesStore(defaults: defaults)
        store.setBehavior(.disabled, for: "com.example.zed")
        store.setBehavior(.auto, for: "com.example.alpha")

        let reloadedStore = RulesStore(defaults: defaults)

        XCTAssertEqual(
            reloadedStore.appBehaviorSettings,
            [
                AppBehaviorSetting(bundleID: "com.example.alpha", behavior: .auto),
                AppBehaviorSetting(bundleID: "com.example.zed", behavior: .disabled),
            ]
        )
    }

    func testRemovingAppBehaviorRestoresDefaultBehavior() {
        let store = RulesStore(defaults: defaults)
        store.setBehavior(.disabled, for: "com.example.app")
        store.removeBehavior(for: "com.example.app")

        let reloadedStore = RulesStore(defaults: defaults)

        XCTAssertEqual(reloadedStore.behavior(for: "com.example.app"), .enabled)
        XCTAssertTrue(reloadedStore.appBehaviorSettings.isEmpty)
    }

    func testMenuBlacklistRulesPersist() {
        let store = RulesStore(defaults: defaults)
        let rule = MenuBlacklistRule(
            appScope: "com.example.app",
            targetPath: ["Help"],
            mode: .excludeSelfAndChildren
        )
        store.setMenuBlacklistRules([rule])

        let reloadedStore = RulesStore(defaults: defaults)

        XCTAssertEqual(reloadedStore.menuBlacklistRules, [rule])
    }

    func testMenuCommandAliasRulesPersist() {
        let store = RulesStore(defaults: defaults)
        let rule = MenuCommandAliasRule(
            appScope: "com.example.app",
            targetPath: ["File", "Open"],
            aliases: ["openfile", "project"]
        )

        store.setMenuCommandAliasRules([rule])

        let reloadedStore = RulesStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.menuCommandAliasRules, [rule])
        XCTAssertEqual(
            reloadedStore.aliases(forMenuPath: ["File", "Open"], appScope: "com.example.app"),
            ["openfile", "project"]
        )
    }

    func testEmptyMenuCommandAliasesRemoveRule() {
        let store = RulesStore(defaults: defaults)
        store.setMenuCommandAliasRule(
            appScope: "com.example.app",
            targetPath: ["File", "Open"],
            aliases: ["openfile"]
        )

        store.setMenuCommandAliasRule(
            appScope: "com.example.app",
            targetPath: ["File", "Open"],
            aliases: []
        )

        XCTAssertTrue(RulesStore(defaults: defaults).menuCommandAliasRules.isEmpty)
    }
}
