import XCTest
@testable import MacCue

final class CommandIndexTests: XCTestCase {
    func testIndexesOnlyLeafMenuItems() {
        let menuItems = [
            scannedItem(
                title: "File",
                path: ["File"],
                children: [
                    scannedItem(title: "Open", path: ["File", "Open"]),
                    scannedItem(
                        title: "Open Recent",
                        path: ["File", "Open Recent"],
                        children: [
                            scannedItem(title: "Project", path: ["File", "Open Recent", "Project"])
                        ]
                    ),
                ]
            )
        ]

        let commands = CommandIndex().commands(from: menuItems, appScope: "com.example.app")

        XCTAssertEqual(commands.map(\.menuPath), [
            ["File", "Open"],
            ["File", "Open Recent", "Project"],
        ])
    }

    func testAppliesMenuBlacklistRulesToIndexedCommands() {
        let menuItems = [
            scannedItem(
                title: "Help",
                path: ["Help"],
                children: [
                    scannedItem(title: "Search", path: ["Help", "Search"])
                ]
            )
        ]
        let blacklistRule = MenuBlacklistRule(
            appScope: "com.example.app",
            targetPath: ["Help"],
            mode: .excludeSelfAndChildren
        )

        let commands = CommandIndex().commands(
            from: menuItems,
            appScope: "com.example.app",
            menuBlacklistRules: [blacklistRule]
        )

        XCTAssertTrue(commands.isEmpty)
    }

    func testIgnoresSystemAppleMenuItems() {
        let menuItems = [
            scannedItem(
                title: "Apple",
                path: ["Apple"],
                children: [
                    scannedItem(title: "About This Mac", path: ["Apple", "About This Mac"]),
                    scannedItem(
                        title: "Recent Items",
                        path: ["Apple", "Recent Items"],
                        children: [
                            scannedItem(title: "Project.doc", path: ["Apple", "Recent Items", "Project.doc"])
                        ]
                    ),
                ]
            ),
            scannedItem(
                title: "Codex",
                path: ["Codex"],
                children: [
                    scannedItem(title: "About Codex", path: ["Codex", "About Codex"])
                ]
            ),
        ]

        let commands = CommandIndex().commands(from: menuItems, appScope: "com.openai.codex")

        XCTAssertEqual(commands.map(\.menuPath), [
            ["Codex", "About Codex"],
        ])
    }

    func testIndexesGlobalAndMatchingScopedCustomCommands() {
        let globalCommand = CustomCommand(
            id: "global",
            title: "Open Docs",
            kind: .open,
            payload: "https://example.com"
        )
        let scopedCommand = CustomCommand(
            id: "scoped",
            title: "Open Project",
            kind: .open,
            payload: "/tmp/project",
            appScope: "com.example.app"
        )
        let otherAppCommand = CustomCommand(
            id: "other",
            title: "Other App",
            kind: .open,
            payload: "/tmp/other",
            appScope: "com.other.app"
        )
        let disabledCommand = CustomCommand(
            id: "disabled",
            title: "Disabled",
            kind: .open,
            payload: "/tmp/disabled",
            isEnabled: false
        )

        let commands = CommandIndex().commands(
            from: [],
            customCommands: [globalCommand, scopedCommand, otherAppCommand, disabledCommand],
            appScope: "com.example.app"
        )

        XCTAssertEqual(commands.map(\.id), ["custom:global", "custom:scoped"])
    }

    func testAppliesRankSignalsToMenuCommands() {
        let signals = CommandRankSignals(
            isFavorite: true,
            usageCount: 3,
            lastUsedAt: Date(timeIntervalSince1970: 100)
        )
        let menuItems = [
            scannedItem(
                title: "Edit",
                path: ["Edit"],
                children: [
                    scannedItem(title: "Copy", path: ["Edit", "Copy"])
                ]
            )
        ]

        let commands = CommandIndex().commands(
            from: menuItems,
            appScope: "com.example.app",
            rankSignalsForCommandID: { commandID in
                commandID == "menu:com.example.app:Edit/Copy" ? signals : CommandRankSignals()
            }
        )

        XCTAssertEqual(commands.first?.rankSignals, signals)
    }

    func testAppliesAliasRulesToMenuCommands() {
        let menuItems = [
            scannedItem(
                title: "File",
                path: ["File"],
                children: [
                    scannedItem(title: "Open", path: ["File", "Open"])
                ]
            )
        ]
        let aliasRule = MenuCommandAliasRule(
            appScope: "com.example.app",
            targetPath: ["File", "Open"],
            aliases: ["project", "openfile"]
        )

        let commands = CommandIndex().commands(
            from: menuItems,
            appScope: "com.example.app",
            menuCommandAliasRules: [aliasRule]
        )

        XCTAssertEqual(commands.first?.aliases, ["project", "openfile"])
    }

    func testAppliesRankSignalsToCustomCommands() {
        let signals = CommandRankSignals(isFavorite: true, usageCount: 5, lastUsedAt: nil)
        let customCommand = CustomCommand(
            id: "global",
            title: "Open Docs",
            kind: .open,
            payload: "https://example.com"
        )

        let commands = CommandIndex().commands(
            from: [],
            customCommands: [customCommand],
            appScope: "com.example.app",
            rankSignalsForCommandID: { commandID in
                commandID == "custom:global" ? signals : CommandRankSignals()
            }
        )

        XCTAssertEqual(commands.first?.rankSignals, signals)
    }

    private func scannedItem(
        title: String,
        path: [String],
        children: [ScannedMenuItem] = []
    ) -> ScannedMenuItem {
        ScannedMenuItem(
            id: path.joined(separator: "/"),
            title: title,
            menuPath: path,
            shortcut: nil,
            isEnabled: true,
            isChecked: false,
            children: children,
            element: nil
        )
    }
}
