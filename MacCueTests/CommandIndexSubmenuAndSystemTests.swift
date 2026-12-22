import XCTest
@testable import MacCue

final class CommandIndexSubmenuAndSystemTests: XCTestCase {
    func testSubmenusAreExcludedByDefault() {
        let commands = CommandIndex().commands(from: menuTree(), appScope: "com.example.app")

        XCTAssertFalse(commands.contains { $0.isSubmenu })
    }

    func testIncludesSubmenusInMenuOrderWhenRequested() {
        let commands = CommandIndex().commands(from: menuTree(), appScope: "com.example.app", includeSubmenus: true)

        XCTAssertEqual(commands.map(\.title), ["Save", "Open Recent", "Alpha.txt"])
        let submenu = commands[1]
        XCTAssertEqual(submenu.action, .submenu(path: ["File", "Open Recent"]))
        XCTAssertEqual(submenu.id, "submenu:com.example.app:File/Open Recent")
        XCTAssertNil(submenu.shortcut)
    }

    func testBlacklistedSubmenuIsHidden() {
        let rule = MenuBlacklistRule(appScope: "com.example.app", targetPath: ["File", "Open Recent"], mode: .excludeSelfAndChildren)

        let commands = CommandIndex().commands(
            from: menuTree(),
            appScope: "com.example.app",
            menuBlacklistRules: [rule],
            includeSubmenus: true
        )

        XCTAssertEqual(commands.map(\.title), ["Save"])
    }

    func testBuiltInSystemCommandsAreOptIn() {
        let index = CommandIndex()

        let off = index.commands(from: [], appScope: nil)
        let on = index.commands(from: [], appScope: nil, includeBuiltInSystemCommands: true)

        XCTAssertTrue(off.isEmpty)
        XCTAssertFalse(on.isEmpty)
        XCTAssertTrue(on.allSatisfy { $0.source == .system })
    }

    func testBuiltInSystemCommandsCoverRequiredActionsAndSettingsPanes() {
        let titles = Set(BuiltInSystemCommandProvider().commands().map(\.title))

        for title in [
            "Toggle Dark Mode", "Toggle Hidden Files in Finder", "Empty Trash", "Sleep Display",
            "Clear Clipboard", "Lock Screen", "Open Accessibility Settings", "Open Privacy & Security Settings",
            "Open Appearance Settings", "Open Keyboard Settings", "Open Displays Settings",
            "Open Sound Settings", "Open Network Settings", "Open Login Items Settings",
        ] {
            XCTAssertTrue(titles.contains(title), "Missing built-in command \(title)")
        }
    }

    func testSettingsDeepLinksUseSystemPreferencesURLScheme() {
        let deepLinks = BuiltInSystemCommandProvider().commands().compactMap { command -> CustomCommand? in
            guard case .custom(let custom) = command.action, custom.kind == .open else {
                return nil
            }
            return custom
        }

        XCTAssertEqual(deepLinks.count, 8)
        XCTAssertTrue(deepLinks.allSatisfy { $0.payload.hasPrefix("x-apple.systempreferences:") })
    }

    func testOnlyDestructiveBuiltInRequiresConfirmation() {
        XCTAssertEqual(BuiltInSystemCommandProvider.confirmationRequiredCommandIDs, ["system:empty-trash"])
        let ids = Set(BuiltInSystemCommandProvider().commands().map(\.id))
        XCTAssertTrue(BuiltInSystemCommandProvider.confirmationRequiredCommandIDs.isSubset(of: ids))
    }

    func testBuiltInCommandsUseRankSignals() {
        let commands = BuiltInSystemCommandProvider().commands { id in
            CommandRankSignals(isFavorite: id == "system:lock-screen")
        }

        XCTAssertEqual(commands.filter(\.rankSignals.isFavorite).map(\.id), ["system:lock-screen"])
    }

    private func menuTree() -> [ScannedMenuItem] {
        let alpha = item(["File", "Open Recent", "Alpha.txt"])
        let recentMenu = item(["File", "Open Recent"], title: "", children: [alpha])
        let recent = item(["File", "Open Recent"], children: [recentMenu])
        let fileMenu = item(["File"], title: "", children: [item(["File", "Save"], shortcut: "⌘S"), recent])
        return [item(["File"], children: [fileMenu])]
    }

    private func item(
        _ path: [String],
        title: String? = nil,
        shortcut: String? = nil,
        children: [ScannedMenuItem] = []
    ) -> ScannedMenuItem {
        ScannedMenuItem(
            id: path.joined(separator: "/"),
            title: title ?? path.last ?? "",
            menuPath: path,
            shortcut: shortcut,
            isEnabled: true,
            isChecked: false,
            children: children,
            element: nil
        )
    }
}
