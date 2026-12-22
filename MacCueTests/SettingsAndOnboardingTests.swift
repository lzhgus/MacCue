import ServiceManagement
import XCTest
@testable import MacCue

private final class FakeLoginItem: LoginItemRegistering {
    var status: SMAppService.Status
    var registerError: Error?

    init(status: SMAppService.Status = .notRegistered) {
        self.status = status
    }

    func register() throws {
        if let registerError {
            throw registerError
        }
        status = .enabled
    }

    func unregister() throws {
        status = .notRegistered
    }
}

private struct FakeError: LocalizedError {
    var errorDescription: String? { "Operation not permitted" }
}

final class SettingsViewModelPhase2Tests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var tempDirectory: URL!
    private var paletteSettings: PaletteSettingsStore!
    private var rulesStore: RulesStore!
    private var customStore: CustomCommandStore!

    override func setUpWithError() throws {
        suiteName = "MacCueTests.Settings2.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        paletteSettings = PaletteSettingsStore(defaults: defaults)
        rulesStore = RulesStore(defaults: defaults)
        customStore = CustomCommandStore(defaults: defaults)
        tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    private func makeViewModel(
        loginItem: FakeLoginItem = FakeLoginItem(),
        hotKey: String? = "⇧⌘P",
        menuItems: [ScannedMenuItem] = [],
        resetHandler: @escaping (@escaping (Bool) -> Void) -> Void = { $0(true) },
        initialTab: SettingsTab = .general,
        editingCustomCommandID: String? = nil
    ) -> SettingsViewModel {
        SettingsViewModel(
            store: rulesStore,
            currentApplicationProvider: { CurrentApplicationContext(name: "Example", bundleID: "com.example.app") },
            menuItemsProvider: { menuItems },
            accessibilityPermissionProvider: { true },
            historyStore: CommandHistoryStore(userDefaults: defaults),
            customCommandStore: customStore,
            paletteSettingsStore: paletteSettings,
            launchAtLoginService: LaunchAtLoginService(service: loginItem),
            hotKeyDescriptionProvider: { hotKey },
            resetAccessibilityHandler: resetHandler,
            initialTab: initialTab,
            editingCustomCommandID: editingCustomCommandID
        )
    }

    func testLaunchAtLoginToggleAndApprovalState() {
        let loginItem = FakeLoginItem()
        let viewModel = makeViewModel(loginItem: loginItem)
        XCTAssertFalse(viewModel.launchAtLoginEnabled)

        viewModel.setLaunchAtLogin(true)
        XCTAssertTrue(viewModel.launchAtLoginEnabled)

        loginItem.status = .requiresApproval
        viewModel.refresh()
        XCTAssertTrue(viewModel.launchAtLoginRequiresApproval)
        XCTAssertFalse(viewModel.launchAtLoginEnabled)
    }

    func testLaunchAtLoginFailureIsSurfaced() {
        let loginItem = FakeLoginItem()
        loginItem.registerError = FakeError()
        let viewModel = makeViewModel(loginItem: loginItem)

        viewModel.setLaunchAtLogin(true)

        XCTAssertEqual(viewModel.launchAtLoginError, "Operation not permitted")
        XCTAssertFalse(viewModel.launchAtLoginEnabled)
    }

    func testBackupExportThenReplaceImportRoundTrips() {
        let viewModel = makeViewModel()
        viewModel.setDensity(.compact)
        viewModel.saveCustomCommand(CustomCommand(id: "1", title: "Deploy", kind: .shellScript, payload: "make"))
        let url = tempDirectory.appendingPathComponent("backup.json")

        viewModel.exportBackup(to: url)
        XCTAssertEqual(viewModel.backupResult?.isError, false)

        viewModel.removeCustomCommand(id: "1")
        viewModel.setDensity(.comfortable)
        viewModel.importBackup(from: url, strategy: .replace)

        XCTAssertEqual(viewModel.backupResult?.isError, false)
        XCTAssertEqual(viewModel.customCommands.map(\.title), ["Deploy"])
        XCTAssertEqual(viewModel.density, .compact)
    }

    func testMergeImportKeepsExistingCommands() {
        let viewModel = makeViewModel()
        viewModel.saveCustomCommand(CustomCommand(id: "1", title: "Deploy", kind: .shellScript, payload: "make"))
        let url = tempDirectory.appendingPathComponent("backup.json")
        viewModel.exportBackup(to: url)
        viewModel.removeCustomCommand(id: "1")
        viewModel.saveCustomCommand(CustomCommand(id: "2", title: "Lint", kind: .shellScript, payload: "lint"))

        viewModel.importBackup(from: url, strategy: .merge)

        XCTAssertEqual(Set(viewModel.customCommands.map(\.title)), ["Deploy", "Lint"])
    }

    func testImportingGarbageReportsErrorAndChangesNothing() throws {
        let viewModel = makeViewModel()
        viewModel.saveCustomCommand(CustomCommand(id: "1", title: "Deploy", kind: .shellScript, payload: "make"))
        let url = tempDirectory.appendingPathComponent("bad.json")
        try Data("{\"hello\": 1}".utf8).write(to: url)

        viewModel.importBackup(from: url, strategy: .replace)

        XCTAssertEqual(viewModel.backupResult?.isError, true)
        XCTAssertEqual(viewModel.customCommands.map(\.title), ["Deploy"])
    }

    func testHotKeyConflictsComeFromCurrentAppMenus() {
        let conflicting = ScannedMenuItem(id: "palette", title: "Command Palette", menuPath: ["View", "Command Palette"], shortcut: "⌘⇧P", isEnabled: true, isChecked: false, children: [], element: nil)
        let viewModel = makeViewModel(menuItems: [conflicting])

        XCTAssertEqual(viewModel.hotKeyDescription, "⇧⌘P")
        XCTAssertEqual(viewModel.hotKeyConflicts, ["View › Command Palette"])
    }

    func testMenusScannedLaterReplaceEmptyInitialMenus() {
        let viewModel = makeViewModel()
        XCTAssertTrue(viewModel.menuRuleCandidates.isEmpty)

        viewModel.replaceMenuItems([
            ScannedMenuItem(id: "copy", title: "Copy", menuPath: ["Edit", "Copy"], shortcut: "⌘C", isEnabled: true, isChecked: false, children: [], element: nil),
        ])

        XCTAssertEqual(viewModel.menuRuleCandidates.map(\.targetPath), [["Edit", "Copy"]])
        XCTAssertEqual(viewModel.menuCommandSettings.map(\.targetPath), [["Edit", "Copy"]])
    }

    func testPaletteSettingsAreWrittenThrough() {
        let viewModel = makeViewModel()

        viewModel.setAppearanceMode(.dark)
        viewModel.setShowMenuPaths(false)
        viewModel.setShowKeyboardShortcuts(false)
        viewModel.setEnableBuiltInSystemCommands(true)
        viewModel.setRecordUsageHistory(false)

        XCTAssertEqual(paletteSettings.appearanceMode, .dark)
        XCTAssertEqual(viewModel.appearanceMode, .dark)
        XCTAssertFalse(paletteSettings.showMenuPaths)
        XCTAssertFalse(paletteSettings.showKeyboardShortcuts)
        XCTAssertTrue(paletteSettings.enableBuiltInSystemCommands)
        XCTAssertTrue(viewModel.enableBuiltInSystemCommands)
        XCTAssertFalse(paletteSettings.recordUsageHistory)
    }

    func testBuiltInSystemCommandsAreOffByDefault() {
        XCTAssertFalse(makeViewModel().enableBuiltInSystemCommands)
    }

    func testResetAccessibilityUsesInjectedHandler() {
        var calls = 0
        let viewModel = makeViewModel(resetHandler: { completion in
            calls += 1
            completion(true)
        })

        viewModel.resetAccessibilityPermission()

        XCTAssertEqual(calls, 1)
    }

    func testDuplicateAndEnableToggleForCustomCommands() {
        let viewModel = makeViewModel()
        viewModel.saveCustomCommand(CustomCommand(id: "1", title: "Deploy", kind: .shellScript, payload: "make"))

        viewModel.duplicateCustomCommand(id: "1")
        viewModel.setCustomCommandEnabled(id: "1", isEnabled: false)

        XCTAssertEqual(viewModel.customCommands.map(\.title), ["Deploy", "Deploy Copy"])
        XCTAssertEqual(viewModel.customCommands.first { $0.id == "1" }?.isEnabled, false)
    }

    func testOpensOnRequestedTabAndCommand() {
        let viewModel = makeViewModel(initialTab: .commands, editingCustomCommandID: "1")

        XCTAssertEqual(viewModel.selectedTab, .commands)
        XCTAssertEqual(viewModel.editingCustomCommandID, "1")
    }
}

final class OnboardingViewModelTests: XCTestCase {
    func testMovesToReadyWhenPermissionIsGranted() {
        var isTrusted = false
        let viewModel = OnboardingViewModel(
            accessibilityPermissionProvider: { isTrusted },
            hotKeyDescriptionProvider: { "⇧⌘P" },
            launchAtLoginService: LaunchAtLoginService(service: FakeLoginItem())
        )
        XCTAssertEqual(viewModel.step, .needsAccessibility)

        viewModel.startPolling()
        XCTAssertTrue(viewModel.isPolling)

        viewModel.refreshPermission()
        XCTAssertEqual(viewModel.step, .needsAccessibility)

        isTrusted = true
        viewModel.refreshPermission()
        XCTAssertEqual(viewModel.step, .ready)
        XCTAssertFalse(viewModel.isPolling, "Polling stops once permission lands")
    }

    func testAlreadyTrustedStartsReadyAndNeverPolls() {
        let viewModel = OnboardingViewModel(
            accessibilityPermissionProvider: { true },
            hotKeyDescriptionProvider: { nil },
            launchAtLoginService: LaunchAtLoginService(service: FakeLoginItem())
        )

        viewModel.startPolling()

        XCTAssertEqual(viewModel.step, .ready)
        XCTAssertFalse(viewModel.isPolling)
        XCTAssertEqual(viewModel.hotKeyKeycaps, MenuShortcutFormatter.displayTokens(for: "⇧⌘P"))
    }

    func testLaunchAtLoginToggle() {
        let viewModel = OnboardingViewModel(
            accessibilityPermissionProvider: { true },
            hotKeyDescriptionProvider: { "⌥Space" },
            launchAtLoginService: LaunchAtLoginService(service: FakeLoginItem())
        )

        viewModel.setLaunchAtLogin(true)

        XCTAssertTrue(viewModel.launchAtLoginEnabled)
        XCTAssertNil(viewModel.launchAtLoginError)
    }
}
