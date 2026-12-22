import XCTest
@testable import MacCue

final class MacCueURLRouteTests: XCTestCase {
    private func route(_ string: String) -> MacCueURLRoute? {
        URL(string: string).flatMap(MacCueURLRoute.init(url:))
    }

    func testPaletteRoutes() {
        XCTAssertEqual(route("maccue://palette"), .palette)
        XCTAssertEqual(route("maccue://open"), .palette)
        XCTAssertEqual(route("MACCUE://Palette"), .palette)
        XCTAssertEqual(route("maccue:///palette"), .palette)
        XCTAssertEqual(route("maccue:palette"), .palette)
    }

    func testSettingsRoutesWithEveryTab() {
        XCTAssertEqual(route("maccue://settings"), .settings(.general))
        for tab in SettingsTab.allCases {
            XCTAssertEqual(route("maccue://settings?tab=\(tab.rawValue)"), .settings(tab), tab.rawValue)
            XCTAssertEqual(route("maccue://settings?tab=\(tab.rawValue.uppercased())"), .settings(tab), tab.rawValue)
        }
    }

    func testTabNameVariants() {
        XCTAssertEqual(route("maccue://settings?tab=search-history"), .settings(.searchHistory))
        XCTAssertEqual(route("maccue://settings?tab=search_history"), .settings(.searchHistory))
        XCTAssertEqual(route("maccue://settings?tab=history"), .settings(.searchHistory))
        XCTAssertEqual(route("maccue://Settings?TAB=About"), .settings(.about))
    }

    func testUnknownTabFallsBackToGeneral() {
        XCTAssertEqual(route("maccue://settings?tab=nope"), .settings(.general))
        XCTAssertEqual(route("maccue://settings?tab="), .settings(.general))
    }

    func testRejectsOtherSchemesAndDestinations() {
        XCTAssertNil(route("https://palette"))
        XCTAssertNil(route("maccue://"))
        XCTAssertNil(route("maccue://quit"))
        XCTAssertNil(route("file:///settings"))
    }
}

final class CommandEditorDraftScopeTests: XCTestCase {
    private let scoped = CustomCommand(id: "1", title: "Build", kind: .shellScript, payload: "make", appScope: "com.apple.dt.Xcode", aliases: ["b"])

    func testEditingKeepsOriginalScopeWithoutCurrentApp() {
        let command = CommandEditorDraft(command: scoped).makeCommand(currentBundleID: nil)

        XCTAssertEqual(command?.appScope, "com.apple.dt.Xcode")
        XCTAssertEqual(command?.id, "1")
    }

    func testEditingKeepsOriginalScopeWhenAnotherAppIsCurrent() {
        let command = CommandEditorDraft(command: scoped).makeCommand(currentBundleID: "com.apple.finder")

        XCTAssertEqual(command?.appScope, "com.apple.dt.Xcode")
    }

    func testUncheckingScopeMakesCommandGlobal() {
        var draft = CommandEditorDraft(command: scoped)
        draft.usesCurrentApplication = false

        XCTAssertNil(draft.makeCommand(currentBundleID: "com.apple.finder")?.appScope)
    }

    func testNewScopedCommandUsesCurrentAppAndNeedsOne() {
        var draft = CommandEditorDraft()
        draft.title = " Reveal "
        draft.payload = "open ."
        draft.aliases = "r, , rev "
        draft.usesCurrentApplication = true

        XCTAssertNil(draft.makeCommand(currentBundleID: nil))
        XCTAssertFalse(draft.canSave(currentBundleID: nil))

        let command = draft.makeCommand(currentBundleID: "com.apple.finder")
        XCTAssertEqual(command?.appScope, "com.apple.finder")
        XCTAssertEqual(command?.title, "Reveal")
        XCTAssertEqual(command?.aliases, ["r", "rev"])
    }

    func testViewModelSavesScopedEditWithoutCurrentApp() {
        let suiteName = "MacCueTests.Draft.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: { nil },
            accessibilityPermissionProvider: { true },
            historyStore: CommandHistoryStore(userDefaults: defaults),
            customCommandStore: CustomCommandStore(defaults: defaults),
            paletteSettingsStore: PaletteSettingsStore(defaults: defaults),
            hotKeyDescriptionProvider: { nil }
        )
        viewModel.saveCustomCommand(scoped)
        var draft = CommandEditorDraft(command: scoped)
        draft.title = "Build All"

        XCTAssertTrue(viewModel.saveCustomCommand(from: draft))

        XCTAssertEqual(viewModel.customCommands.map(\.title), ["Build All"])
        XCTAssertEqual(viewModel.customCommands.first?.appScope, "com.apple.dt.Xcode")
    }
}

final class AppearanceAndEntryPointTests: XCTestCase {
    func testSettingsControllerRemembersAppearanceBeforeWindowExists() {
        let controller = SettingsWindowController.shared
        let original = controller.appearanceMode
        defer { controller.applyAppearance(original) }

        controller.applyAppearance(.dark)

        XCTAssertEqual(controller.appearanceMode, .dark)
    }

    func testOnboardingWindowStartsInRequestedAppearance() {
        let viewModel = OnboardingViewModel(
            accessibilityPermissionProvider: { false },
            hotKeyDescriptionProvider: { nil },
            launchAtLoginService: LaunchAtLoginService(service: StubLoginItem())
        )
        let controller = OnboardingWindowController(
            viewModel: viewModel,
            appearanceMode: .light,
            onOpenAccessibilitySettings: {},
            onTryMacCue: {}
        )

        XCTAssertEqual(controller.window?.appearance?.name, .aqua)
        controller.applyAppearance(.dark)
        XCTAssertEqual(controller.window?.appearance?.name, .darkAqua)
        XCTAssertFalse(viewModel.isPolling, "Polling only starts when the window is shown")
    }

    func testInfoPlistRegistersURLScheme() throws {
        let types = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertTrue(schemes.contains(MacCueURLRoute.scheme))
    }
}

import ServiceManagement
private final class StubLoginItem: LoginItemRegistering {
    var status: SMAppService.Status = .notRegistered
    func register() throws {}
    func unregister() throws {}
}
