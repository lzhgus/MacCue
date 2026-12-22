import XCTest
@testable import MacCue

final class StoreCachingAndServicesTests: XCTestCase {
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

    // MARK: - Decoded cache

    func testCacheReusesDecodedValueUntilStoredBytesChange() {
        let cache = DecodedDefaultsCache()
        cache.set(["a": 1], forKey: "k", in: defaults)
        XCTAssertEqual(cache.value([String: Int].self, forKey: "k", in: defaults), ["a": 1])

        // A write that bypasses this cache (e.g. another store instance) must be observed.
        defaults.set(try! JSONEncoder().encode(["b": 2]), forKey: "k")
        XCTAssertEqual(cache.value([String: Int].self, forKey: "k", in: defaults), ["b": 2])

        cache.remove(forKey: "k", in: defaults)
        XCTAssertNil(cache.value([String: Int].self, forKey: "k", in: defaults))
        XCTAssertNil(defaults.data(forKey: "k"))
    }

    func testHistoryWritesFromOneInstanceAreVisibleToAnother() {
        let first = CommandHistoryStore(userDefaults: defaults)
        let second = CommandHistoryStore(userDefaults: defaults)
        XCTAssertEqual(second.rankSignals(for: "menu:x").usageCount, 0)

        first.recordUsage(for: "menu:x")
        first.setFavorite(true, for: "menu:x")

        XCTAssertEqual(second.rankSignals(for: "menu:x").usageCount, 1)
        XCTAssertTrue(second.rankSignals(for: "menu:x").isFavorite)

        second.clear()
        XCTAssertEqual(first.rankSignals(for: "menu:x").usageCount, 0)
    }

    func testHistoryKeepsLegacyStorageFormat() throws {
        let legacy = #"{"menu:legacy":{"usageCount":3,"isFavorite":true}}"#
        defaults.set(Data(legacy.utf8), forKey: "MacCue.commandHistory")

        let store = CommandHistoryStore(userDefaults: defaults)

        XCTAssertEqual(store.rankSignals(for: "menu:legacy").usageCount, 3)
        XCTAssertTrue(store.rankSignals(for: "menu:legacy").isFavorite)

        store.recordUsage(for: "menu:legacy", at: Date(timeIntervalSince1970: 0))
        let stored = try XCTUnwrap(defaults.data(forKey: "MacCue.commandHistory"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: stored) as? [String: [String: Any]])
        XCTAssertEqual(json["menu:legacy"]?["usageCount"] as? Int, 4)
    }

    func testCopiesOfRulesStoreShareWrites() {
        let original = RulesStore(defaults: defaults)
        let copy = original

        copy.setBehavior(.disabled, for: "com.example.app")
        XCTAssertEqual(original.behavior(for: "com.example.app"), .disabled)

        RulesStore(defaults: defaults).setBehavior(.auto, for: "com.example.app")
        XCTAssertEqual(original.behavior(for: "com.example.app"), .auto)
    }

    func testRulesStoreReplacesAllAppBehaviors() {
        let store = RulesStore(defaults: defaults)
        store.setBehavior(.disabled, for: "old")

        store.setAppBehaviorSettings([AppBehaviorSetting(bundleID: "new", behavior: .auto)])

        XCTAssertEqual(store.appBehaviorSettings, [AppBehaviorSetting(bundleID: "new", behavior: .auto)])
    }

    func testCustomCommandStoreReplaceAllAndCrossInstanceVisibility() {
        let first = CustomCommandStore(defaults: defaults)
        let second = CustomCommandStore(defaults: defaults)
        first.save(CustomCommand(id: "a", title: "A", kind: .open, payload: "/"))
        XCTAssertEqual(second.customCommands.map(\.id), ["a"])

        second.replaceAll([CustomCommand(id: "b", title: "B", kind: .open, payload: "/")])

        XCTAssertEqual(first.customCommands.map(\.id), ["b"])
    }

    // MARK: - Palette settings

    func testNewPaletteSettingsDefaults() {
        let store = PaletteSettingsStore(defaults: defaults)

        XCTAssertEqual(store.appearanceMode, .system)
        XCTAssertEqual(store.density, .comfortable)
        XCTAssertTrue(store.showMenuPaths)
        XCTAssertTrue(store.showKeyboardShortcuts)
        XCTAssertFalse(store.enableBuiltInSystemCommands)
        XCTAssertTrue(store.recordUsageHistory)
    }

    func testNewPaletteSettingsPersist() {
        let store = PaletteSettingsStore(defaults: defaults)
        store.setAppearanceMode(.dark)
        store.setDensity(.compact)
        store.setShowMenuPaths(false)
        store.setShowKeyboardShortcuts(false)
        store.setEnableBuiltInSystemCommands(true)
        store.setRecordUsageHistory(false)

        let reloaded = PaletteSettingsStore(defaults: defaults)

        XCTAssertEqual(reloaded.snapshot, store.snapshot)
        XCTAssertEqual(reloaded.appearanceMode, .dark)
        XCTAssertEqual(reloaded.density, .compact)
        XCTAssertFalse(reloaded.recordUsageHistory)
    }

    func testUnknownStoredEnumFallsBackToDefault() {
        defaults.set("sepia", forKey: "paletteSettings.appearanceMode")

        XCTAssertEqual(PaletteSettingsStore(defaults: defaults).appearanceMode, .system)
    }

    // MARK: - Accessibility reset

    func testResetAccessibilityRunsTCCUtilForBundle() {
        var invocations: [[String]] = []
        let finished = expectation(description: "reset")
        let service = AccessibilityPermissionService(bundleIdentifier: "com.maccue.app") { path, arguments in
            invocations.append([path] + arguments)
            return 0
        }

        service.resetAccessibilityPermission { succeeded in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertTrue(succeeded)
            finished.fulfill()
        }

        wait(for: [finished], timeout: 2)
        XCTAssertEqual(invocations, [["/usr/bin/tccutil", "reset", "Accessibility", "com.maccue.app"]])
    }

    func testResetAccessibilityReportsFailures() {
        let finished = expectation(description: "reset")
        let service = AccessibilityPermissionService(bundleIdentifier: "com.maccue.app") { _, _ in 1 }

        service.resetAccessibilityPermission { succeeded in
            XCTAssertFalse(succeeded)
            finished.fulfill()
        }

        wait(for: [finished], timeout: 2)
    }

    func testResetAccessibilityWithoutBundleIdentifierDoesNothing() {
        var didRun = false
        let service = AccessibilityPermissionService(bundleIdentifier: nil) { _, _ in
            didRun = true
            return 0
        }
        var result: Bool?

        service.resetAccessibilityPermission { result = $0 }

        XCTAssertEqual(result, false)
        XCTAssertFalse(didRun)
    }
}
