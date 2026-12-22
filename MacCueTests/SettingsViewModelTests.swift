import XCTest
import SwiftUI
@testable import MacCue

final class SettingsViewModelTests: XCTestCase {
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

    func testRefreshLoadsCurrentApplicationAndStoredRules() {
        let store = RulesStore(defaults: defaults)
        store.setDefaultBehavior(.auto)
        store.setBehavior(.disabled, for: "com.example.app")
        store.setMenuBlacklistRules([
            MenuBlacklistRule(
                appScope: "com.example.app",
                targetPath: ["Help"],
                mode: .excludeSelfAndChildren
            )
        ])

        let viewModel = SettingsViewModel(
            store: store,
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            }
        )

        XCTAssertEqual(viewModel.currentApplication?.bundleID, "com.example.app")
        XCTAssertEqual(viewModel.defaultBehavior, .auto)
        XCTAssertEqual(viewModel.currentBehavior, .disabled)
        XCTAssertEqual(viewModel.appBehaviorSettings.count, 1)
        XCTAssertEqual(viewModel.menuBlacklistRules.count, 1)
    }

    func testRefreshLoadsAccessibilityPermissionStatus() {
        var isTrusted = false
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: { nil },
            accessibilityPermissionProvider: { isTrusted }
        )

        XCTAssertFalse(viewModel.isAccessibilityTrusted)

        isTrusted = true
        viewModel.refresh()

        XCTAssertTrue(viewModel.isAccessibilityTrusted)
    }

    func testSettingDefaultBehaviorPersists() {
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            }
        )

        viewModel.setDefaultBehavior(.disabled)

        let reloadedStore = RulesStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.defaultBehavior, .disabled)
        XCTAssertEqual(viewModel.defaultBehavior, .disabled)
    }

    func testSettingCurrentApplicationBehaviorPersists() {
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            }
        )

        viewModel.setBehaviorForCurrentApplication(.disabled)

        let reloadedStore = RulesStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.behavior(for: "com.example.app"), .disabled)
        XCTAssertEqual(viewModel.currentBehavior, .disabled)
    }

    func testSettingListedApplicationBehaviorPersists() {
        let store = RulesStore(defaults: defaults)
        store.setDefaultBehavior(.disabled)
        store.setBehavior(.disabled, for: "com.example.app")
        let viewModel = SettingsViewModel(
            store: store,
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Current", bundleID: "com.example.current")
            }
        )

        viewModel.setBehavior(.enabled, for: "com.example.app")

        let reloadedStore = RulesStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.behavior(for: "com.example.app"), .enabled)
        XCTAssertEqual(viewModel.appBehaviorSettings.first?.behavior, .enabled)
    }

    func testAddingBlacklistRuleParsesPathForCurrentApplication() {
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            }
        )

        viewModel.addBlacklistRuleForCurrentApplication(
            path: "File > Open Recent",
            mode: .excludeSelfAndChildren
        )

        let rule = RulesStore(defaults: defaults).menuBlacklistRules.first
        XCTAssertEqual(rule?.appScope, "com.example.app")
        XCTAssertEqual(rule?.targetPath, ["File", "Open Recent"])
        XCTAssertEqual(rule?.mode, .excludeSelfAndChildren)
    }

    func testLoadsMenuRuleCandidatesFromCurrentApplicationMenuItems() {
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            menuItemsProvider: {
                [
                    ScannedMenuItem(
                        id: "file",
                        title: "File",
                        menuPath: ["File"],
                        shortcut: nil,
                        isEnabled: true,
                        isChecked: false,
                        children: [
                            ScannedMenuItem(
                                id: "file-open-recent",
                                title: "Open Recent",
                                menuPath: ["File", "Open Recent"],
                                shortcut: nil,
                                isEnabled: true,
                                isChecked: false,
                                children: [],
                                element: nil
                            )
                        ],
                        element: nil
                    )
                ]
            }
        )

        XCTAssertEqual(viewModel.menuRuleCandidates.map(\.title), ["File", "File > Open Recent"])
    }

    func testAddingBlacklistRuleFromCandidatePersistsRuleForCurrentApplication() {
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            menuItemsProvider: {
                [
                    ScannedMenuItem(
                        id: "file-open-recent",
                        title: "Open Recent",
                        menuPath: ["File", "Open Recent"],
                        shortcut: nil,
                        isEnabled: true,
                        isChecked: false,
                        children: [],
                        element: nil
                    )
                ]
            }
        )

        viewModel.addBlacklistRuleForCurrentApplication(
            candidateID: "File\u{1F}Open Recent",
            mode: .excludeChildren
        )

        let rule = RulesStore(defaults: defaults).menuBlacklistRules.first
        XCTAssertEqual(rule?.appScope, "com.example.app")
        XCTAssertEqual(rule?.targetPath, ["File", "Open Recent"])
        XCTAssertEqual(rule?.mode, .excludeChildren)
    }

    func testLoadsMenuCommandSettingsWithAliasesAndFavoriteState() {
        let store = RulesStore(defaults: defaults)
        store.setMenuCommandAliasRule(
            appScope: "com.example.app",
            targetPath: ["File", "Open"],
            aliases: ["project"]
        )
        let historyStore = CommandHistoryStore(userDefaults: defaults, storageKey: "history")
        historyStore.setFavorite(true, for: "menu:com.example.app:File/Open")

        let viewModel = SettingsViewModel(
            store: store,
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            menuItemsProvider: {
                [
                    ScannedMenuItem(
                        id: "file-open",
                        title: "Open",
                        menuPath: ["File", "Open"],
                        shortcut: nil,
                        isEnabled: true,
                        isChecked: false,
                        children: [],
                        element: nil
                    )
                ]
            },
            historyStore: historyStore
        )

        XCTAssertEqual(viewModel.menuCommandSettings.count, 1)
        XCTAssertEqual(viewModel.menuCommandSettings.first?.title, "File > Open")
        XCTAssertEqual(viewModel.menuCommandSettings.first?.aliases, ["project"])
        XCTAssertEqual(viewModel.menuCommandSettings.first?.isFavorite, true)
    }

    func testSettingMenuCommandAliasesPersistsForCurrentApplication() {
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            menuItemsProvider: {
                [
                    ScannedMenuItem(
                        id: "file-open",
                        title: "Open",
                        menuPath: ["File", "Open"],
                        shortcut: nil,
                        isEnabled: true,
                        isChecked: false,
                        children: [],
                        element: nil
                    )
                ]
            }
        )

        viewModel.setMenuCommandAliases(candidateID: "File\u{1F}Open", aliases: ["project", "openfile"])

        XCTAssertEqual(
            RulesStore(defaults: defaults).aliases(forMenuPath: ["File", "Open"], appScope: "com.example.app"),
            ["project", "openfile"]
        )
        XCTAssertEqual(viewModel.menuCommandSettings.first?.aliases, ["project", "openfile"])
    }

    func testSettingMenuCommandFavoritePersistsForCurrentApplication() {
        let historyStore = CommandHistoryStore(userDefaults: defaults, storageKey: "history")
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            menuItemsProvider: {
                [
                    ScannedMenuItem(
                        id: "file-open",
                        title: "Open",
                        menuPath: ["File", "Open"],
                        shortcut: nil,
                        isEnabled: true,
                        isChecked: false,
                        children: [],
                        element: nil
                    )
                ]
            },
            historyStore: historyStore
        )

        viewModel.setMenuCommandFavorite(candidateID: "File\u{1F}Open", isFavorite: true)

        XCTAssertTrue(historyStore.rankSignals(for: "menu:com.example.app:File/Open").isFavorite)
        XCTAssertTrue(viewModel.menuCommandSettings.first?.isFavorite == true)
    }

    func testClearHistoryCallsHistoryStore() {
        let historyStore = CommandHistoryStore(userDefaults: defaults, storageKey: "history")
        historyStore.recordUsage(for: "menu:example:File/Open")
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            historyStore: historyStore
        )

        viewModel.clearHistory()

        XCTAssertEqual(historyStore.rankSignals(for: "menu:example:File/Open").usageCount, 0)
    }

    func testRefreshLoadsCommandHistoryEntries() {
        let historyStore = CommandHistoryStore(userDefaults: defaults, storageKey: "history")
        historyStore.recordUsage(for: "menu:example:File/Open", at: Date(timeIntervalSince1970: 100))

        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            historyStore: historyStore
        )

        XCTAssertEqual(
            viewModel.commandHistoryEntries,
            [
                CommandHistoryEntry(
                    commandID: "menu:example:File/Open",
                    usageCount: 1,
                    lastUsedAt: Date(timeIntervalSince1970: 100),
                    isFavorite: false
                )
            ]
        )
    }

    func testRefreshLoadsPaletteSettings() {
        let paletteSettingsStore = PaletteSettingsStore(defaults: defaults)
        paletteSettingsStore.setShowCheckedStatus(false)
        paletteSettingsStore.setCommandShortcutOpensSettings(true)

        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            paletteSettingsStore: paletteSettingsStore
        )

        XCTAssertFalse(viewModel.showCheckedStatus)
        XCTAssertTrue(viewModel.commandShortcutOpensSettings)
    }

    func testSettingPaletteOptionsPersists() {
        let paletteSettingsStore = PaletteSettingsStore(defaults: defaults)
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            paletteSettingsStore: paletteSettingsStore
        )

        viewModel.setShowCheckedStatus(false)
        viewModel.setCommandShortcutOpensSettings(true)

        let reloadedStore = PaletteSettingsStore(defaults: defaults)
        XCTAssertFalse(reloadedStore.showCheckedStatus)
        XCTAssertTrue(reloadedStore.commandShortcutOpensSettings)
        XCTAssertFalse(viewModel.showCheckedStatus)
        XCTAssertTrue(viewModel.commandShortcutOpensSettings)
    }

    func testRefreshLoadsCustomCommands() {
        let customCommandStore = CustomCommandStore(defaults: defaults)
        let command = CustomCommand(id: "docs", title: "Open Docs", kind: .open, payload: "https://example.com")
        customCommandStore.save(command)

        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            customCommandStore: customCommandStore
        )

        XCTAssertEqual(viewModel.customCommands, [command])
    }

    func testSavingCustomCommandPersists() {
        let customCommandStore = CustomCommandStore(defaults: defaults)
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            customCommandStore: customCommandStore
        )
        let command = CustomCommand(id: "docs", title: "Open Docs", kind: .open, payload: "https://example.com")

        viewModel.saveCustomCommand(command)

        XCTAssertEqual(CustomCommandStore(defaults: defaults).customCommands, [command])
        XCTAssertEqual(viewModel.customCommands, [command])
    }

    func testUpdatingCustomCommandPreservesIDAndPersistsFields() {
        let customCommandStore = CustomCommandStore(defaults: defaults)
        customCommandStore.save(
            CustomCommand(
                id: "docs",
                title: "Open Docs",
                kind: .open,
                payload: "https://example.com"
            )
        )
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            customCommandStore: customCommandStore
        )

        let didUpdate = viewModel.updateCustomCommand(
            id: "docs",
            title: "Open Product Docs",
            kind: .shellScript,
            payload: "open /tmp/project",
            aliases: ["project", "docs"],
            usesCurrentApplication: true,
            isEnabled: false
        )

        let command = CustomCommandStore(defaults: defaults).customCommands.first
        XCTAssertTrue(didUpdate)
        XCTAssertEqual(command?.id, "docs")
        XCTAssertEqual(command?.title, "Open Product Docs")
        XCTAssertEqual(command?.kind, .shellScript)
        XCTAssertEqual(command?.payload, "open /tmp/project")
        XCTAssertEqual(command?.aliases, ["project", "docs"])
        XCTAssertEqual(command?.appScope, "com.example.app")
        XCTAssertEqual(command?.isEnabled, false)
        XCTAssertEqual(viewModel.customCommands.first, command)
    }

    func testSavingCustomCommandForCurrentApplicationScopesToCurrentApp() {
        let customCommandStore = CustomCommandStore(defaults: defaults)
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            customCommandStore: customCommandStore
        )

        viewModel.saveCustomCommand(
            title: "Open Project",
            kind: .open,
            payload: "/tmp/project",
            aliases: ["project"],
            usesCurrentApplication: true,
            isEnabled: true
        )

        let command = CustomCommandStore(defaults: defaults).customCommands.first
        XCTAssertEqual(command?.title, "Open Project")
        XCTAssertEqual(command?.appScope, "com.example.app")
    }

    func testSavingCustomCommandForCurrentApplicationDoesNotCreateGlobalCommandWithoutCurrentApp() {
        let customCommandStore = CustomCommandStore(defaults: defaults)
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: { nil },
            customCommandStore: customCommandStore
        )

        let didSave = viewModel.saveCustomCommand(
            title: "Open Project",
            kind: .open,
            payload: "/tmp/project",
            aliases: [],
            usesCurrentApplication: true,
            isEnabled: true
        )

        XCTAssertFalse(didSave)
        XCTAssertTrue(CustomCommandStore(defaults: defaults).customCommands.isEmpty)
    }

    func testRemovingCustomCommandPersists() {
        let customCommandStore = CustomCommandStore(defaults: defaults)
        customCommandStore.save(CustomCommand(id: "docs", title: "Open Docs", kind: .open, payload: "https://example.com"))
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            },
            customCommandStore: customCommandStore
        )

        viewModel.removeCustomCommand(id: "docs")

        XCTAssertTrue(CustomCommandStore(defaults: defaults).customCommands.isEmpty)
        XCTAssertTrue(viewModel.customCommands.isEmpty)
    }

    func testRemovingBlacklistRulePersists() {
        let store = RulesStore(defaults: defaults)
        let rule = MenuBlacklistRule(
            id: "help",
            appScope: "com.example.app",
            targetPath: ["Help"],
            mode: .excludeSelf
        )
        store.setMenuBlacklistRules([rule])
        let viewModel = SettingsViewModel(
            store: store,
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            }
        )

        viewModel.removeBlacklistRule(id: "help")

        XCTAssertTrue(RulesStore(defaults: defaults).menuBlacklistRules.isEmpty)
        XCTAssertTrue(viewModel.menuBlacklistRules.isEmpty)
    }

    func testSettingsViewAcceptsInjectedViewModel() {
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            }
        )

        _ = SettingsView(viewModel: viewModel)
    }

    @MainActor
    func testSettingsWindowIsRetainedAfterClose() throws {
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: {
                CurrentApplicationContext(name: "Example", bundleID: "com.example.app")
            }
        )

        SettingsWindowController.shared.showWindow(viewModel: viewModel)

        let window = try XCTUnwrap(NSApp.windows.first { $0.title == "MacCue" })
        XCTAssertFalse(window.isReleasedWhenClosed)
    }

    func testFirstLaunchOnboardingStoreTracksAccessibilityPrompt() {
        let store = FirstLaunchOnboardingStore(defaults: defaults)

        XCTAssertTrue(store.shouldShowAccessibilityOnboarding)

        store.markAccessibilityOnboardingShown()

        XCTAssertFalse(store.shouldShowAccessibilityOnboarding)
    }
}

final class SettingsViewModelUpdateTests: XCTestCase {
    private final class FakeUpdateController: UpdateControlling {
        var canCheckForUpdates = true
        var automaticallyChecksForUpdates = false
        var checkCount = 0

        func checkForUpdates() {
            checkCount += 1
        }
    }

    func testExposesAndControlsUpdater() {
        let suiteName = "MacCueTests.Updates.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let updater = FakeUpdateController()
        let viewModel = SettingsViewModel(
            store: RulesStore(defaults: defaults),
            currentApplicationProvider: { nil },
            accessibilityPermissionProvider: { true },
            historyStore: CommandHistoryStore(userDefaults: defaults),
            customCommandStore: CustomCommandStore(defaults: defaults),
            paletteSettingsStore: PaletteSettingsStore(defaults: defaults),
            updateController: updater
        )

        XCTAssertTrue(viewModel.canCheckForUpdates)
        XCTAssertFalse(viewModel.automaticallyChecksForUpdates)

        viewModel.setAutomaticallyChecksForUpdates(true)
        viewModel.checkForUpdates()

        XCTAssertTrue(updater.automaticallyChecksForUpdates)
        XCTAssertTrue(viewModel.automaticallyChecksForUpdates)
        XCTAssertEqual(updater.checkCount, 1)
    }

    func testWithoutUpdaterControlsAreUnavailable() {
        let viewModel = SettingsViewModel(currentApplicationProvider: { nil }, accessibilityPermissionProvider: { true })

        XCTAssertFalse(viewModel.canCheckForUpdates)
        viewModel.checkForUpdates() // no-op, must not crash
    }
}

final class PaletteWindowControllerStreamingTests: XCTestCase {
    func testIgnoresStreamedCommandsWhenPaletteIsNotVisible() {
        let controller = PaletteWindowController(onExecute: { _ in })

        let applied = controller.updateCommands([], forTargetIdentifier: "com.example:1", generation: 1)

        XCTAssertFalse(applied)
        XCTAssertFalse(controller.isVisible)
    }
}
