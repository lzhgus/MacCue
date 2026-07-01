import XCTest
@testable import MacCue

final class CommandSearchTests: XCTestCase {
    func testAliasMatchOutranksFuzzyTitleMatch() {
        let commands = [
            makeCommand(id: "format", title: "Format Document", aliases: ["pretty"]),
            makeCommand(id: "preferences", title: "Preferences"),
        ]

        let results = CommandSearch().search("pretty", in: commands)

        XCTAssertEqual(results.map(\.command.id), ["format"])
        XCTAssertGreaterThan(results[0].score, 900)
    }

    func testSearchIsDiacriticInsensitive() {
        let commands = [
            makeCommand(id: "resume", title: "Export Résumé"),
        ]

        let results = CommandSearch().search("resume", in: commands)

        XCTAssertEqual(results.first?.command.id, "resume")
    }

    func testSearchMatchesRomanizedNonLatinTitles() {
        let commands = [
            makeCommand(id: "file", title: "文件", menuPath: ["文件"]),
        ]

        let results = CommandSearch().search("wenjian", in: commands)

        XCTAssertEqual(results.first?.command.id, "file")
    }

    func testPreparedIndexReturnsSameResultsAcrossQueries() {
        let commands = [
            makeCommand(id: "chat", title: "Chat…", menuPath: ["File"], shortcut: "⌘E"),
            makeCommand(id: "markdown", title: "Copy URL as Markdown", menuPath: ["Edit"], shortcut: "⌘⇧⌥C"),
            makeCommand(id: "file", title: "文件", menuPath: ["文件"]),
        ]
        let search = CommandSearch()
        let index = search.makeIndex(for: commands)

        XCTAssertEqual(search.search("chat", in: index).map(\.command.id), search.search("chat", in: commands).map(\.command.id))
        XCTAssertEqual(
            search.search("markdown", in: index).map(\.command.id),
            search.search("markdown", in: commands).map(\.command.id)
        )
        XCTAssertEqual(search.search("wenjian", in: index).map(\.command.id), search.search("wenjian", in: commands).map(\.command.id))
    }

    func testSearchMatchesParentMenuPath() {
        let commands = [
            makeCommand(id: "pdf", title: "PDF…", menuPath: ["File", "Export"]),
        ]

        let results = CommandSearch().search("file export", in: commands)

        XCTAssertEqual(results.first?.command.id, "pdf")
    }

    func testFavoriteAndUsageBoostRanking() {
        let oldCommand = makeCommand(
            id: "plain",
            title: "Open Preview",
            rankSignals: .init(isFavorite: false, usageCount: 0, lastUsedAt: nil)
        )
        let usedCommand = makeCommand(
            id: "used",
            title: "Open Preview",
            rankSignals: .init(isFavorite: true, usageCount: 8, lastUsedAt: Date(timeIntervalSince1970: 1_700_000_000))
        )

        let results = CommandSearch().search("open preview", in: [oldCommand, usedCommand])

        XCTAssertEqual(results.first?.command.id, "used")
    }

    func testEmptyQueryReturnsDiscoverableCommands() {
        let plainCommand = makeCommand(id: "plain", title: "Copy")
        let shortcutCommand = makeCommand(id: "shortcut", title: "Paste", shortcut: "⌘V")
        let favoriteCommand = makeCommand(
            id: "favorite",
            title: "Open Settings",
            rankSignals: .init(isFavorite: true)
        )
        let recentCommand = makeCommand(
            id: "recent",
            title: "Paste",
            rankSignals: .init(lastUsedAt: Date(timeIntervalSince1970: 1_700_000_000))
        )
        let customCommand = makeCustomCommand(id: "custom", title: "Open Project")

        let results = CommandSearch().search(
            "",
            in: [plainCommand, shortcutCommand, favoriteCommand, recentCommand, customCommand]
        )

        XCTAssertEqual(results.map(\.command.id), ["favorite", "custom", "shortcut", "recent"])
    }

    func testEmptyQueryLimitsDiscoveryResults() {
        let commands = (0..<25).map { index in
            makeCommand(id: "command-\(index)", title: "Command \(index)", shortcut: "⌘\(index)")
        }

        let results = CommandSearch().search("", in: commands)

        XCTAssertEqual(results.count, 20)
    }

    func testShortQueryDoesNotMatchWeakSubsequenceInLongTitle() {
        let copyCommand = makeCommand(id: "copy", title: "Copy")
        let unrelatedCommand = makeCommand(
            id: "bookmark",
            title: "Cocoa Programming Yearbook Reference"
        )

        let results = CommandSearch().search("copy", in: [copyCommand, unrelatedCommand])

        XCTAssertEqual(results.map(\.command.id), ["copy"])
    }

    func testStrongMatchesHideWeakFuzzyMatches() {
        let copyCommand = makeCommand(id: "copy", title: "Copy")
        let bookmarkCommand = makeCommand(
            id: "bookmark",
            title: "leetcode python solution"
        )

        let results = CommandSearch().search("copy", in: [copyCommand, bookmarkCommand])

        XCTAssertEqual(results.map(\.command.id), ["copy"])
    }

    func testTightFuzzyMatchWorksWhenNoStrongMatchExists() {
        let openCommand = makeCommand(id: "open", title: "Open")

        let results = CommandSearch().search("opn", in: [openCommand])

        XCTAssertEqual(results.map(\.command.id), ["open"])
    }

    private func makeCommand(
        id: String,
        title: String,
        menuPath: [String] = [],
        shortcut: String? = nil,
        aliases: [String] = [],
        rankSignals: CommandRankSignals = .init()
    ) -> Command {
        Command(
            id: id,
            source: .menu,
            appScope: "com.example.app",
            title: title,
            subtitle: nil,
            menuPath: menuPath,
            shortcut: shortcut,
            aliases: aliases,
            searchTokens: [],
            isEnabled: true,
            isChecked: false,
            rankSignals: rankSignals,
            action: .menu(path: menuPath + [title])
        )
    }

    private func makeCustomCommand(id: String, title: String) -> Command {
        let customCommand = CustomCommand(
            id: id,
            title: title,
            kind: .open,
            payload: "/Applications"
        )

        return Command(
            id: id,
            source: .custom,
            appScope: "com.example.app",
            title: title,
            subtitle: nil,
            menuPath: [],
            shortcut: nil,
            aliases: [],
            searchTokens: [],
            isEnabled: true,
            isChecked: false,
            rankSignals: .init(),
            action: .custom(customCommand)
        )
    }
}
