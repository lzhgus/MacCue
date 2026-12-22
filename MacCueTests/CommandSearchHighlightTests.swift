import XCTest
@testable import MacCue

final class CommandSearchHighlightTests: XCTestCase {
    func testContiguousMatchHighlightsSubstringIgnoringCase() {
        let result = search("export", titles: ["Quick Export…"]).first

        XCTAssertEqual(result?.matchSource, .title)
        XCTAssertEqual(highlighted(result), ["Export"])
    }

    func testMatchAcrossSpacesHighlightsEachWordSeparately() {
        let result = search("savea", titles: ["Save As…"]).first

        XCTAssertEqual(highlighted(result), ["Save", "A"])
    }

    func testFuzzySubsequenceHighlightsMatchedCharacters() {
        let result = search("opn", titles: ["Open"]).first

        XCTAssertEqual(highlighted(result), ["Op", "n"])
    }

    func testDiacriticInsensitiveHighlightMapsToOriginalCharacters() {
        let result = search("resume", titles: ["Résumé Builder"]).first

        XCTAssertEqual(highlighted(result), ["Résumé"])
    }

    func testTransliteratedQueryHighlightsChineseCharacters() {
        let result = search("wenjian", titles: ["打开文件"]).first

        XCTAssertEqual(result?.matchSource, .transliteration)
        XCTAssertEqual(highlighted(result), ["文件"])
    }

    func testDirectChineseQueryHighlightsChineseCharacters() {
        let result = search("文件", titles: ["打开文件"]).first

        XCTAssertEqual(result?.matchSource, .title)
        XCTAssertEqual(highlighted(result), ["文件"])
    }

    func testAliasMatchReportsAliasWithoutTitleHighlight() {
        let command = makeCommand(id: "pretty", title: "Reformat Document", aliases: ["prettier"])

        let result = CommandSearch().search("prettier", in: [command]).first

        XCTAssertEqual(result?.matchSource, .alias)
        XCTAssertEqual(result?.matchedAlias, "prettier")
        XCTAssertEqual(result?.titleHighlightRanges, [])
    }

    func testMenuPathMatchIsReported() {
        let command = makeCommand(id: "copy", title: "Copy", menuPath: ["Edit", "Copy"], subtitle: "Edit")
        let other = makeCommand(id: "find", title: "Find Next", menuPath: ["Edit", "Find", "Find Next"])

        let result = CommandSearch().search("edit find", in: [command, other]).first

        XCTAssertEqual(result?.command.id, "find")
        XCTAssertEqual(result?.matchSource, .menuPath)
    }

    func testShortcutMatchIsReported() {
        let command = makeCommand(id: "save", title: "Save", shortcut: "⌘S")

        let result = CommandSearch().search("⌘S", in: [command]).first

        XCTAssertEqual(result?.matchSource, .shortcut)
    }

    func testEmptyQueryResultsAreDiscovery() {
        let command = makeCommand(id: "save", title: "Save", shortcut: "⌘S")

        XCTAssertEqual(CommandSearch().search("", in: [command]).first?.matchSource, .discovery)
    }

    func testNonEmptyQueryResultsAreCappedAtFiftyByDefault() {
        let commands = (0..<80).map { makeCommand(id: "c\($0)", title: "Command \($0)") }

        XCTAssertEqual(CommandSearch().search("command", in: commands).count, 50)
        XCTAssertEqual(CommandSearch().search("command", in: commands, limit: 5).count, 5)
    }

    func testSubmenuRanksBelowLeafWithSameMatch() {
        let leaf = makeCommand(id: "leaf", title: "Recent Items")
        let submenu = Command(
            id: "submenu",
            source: .menu,
            appScope: nil,
            title: "Recent Items",
            subtitle: "File",
            menuPath: ["File", "Recent Items"],
            shortcut: nil,
            aliases: [],
            searchTokens: [],
            isEnabled: true,
            isChecked: false,
            rankSignals: .init(),
            action: .submenu(path: ["File", "Recent Items"])
        )

        let results = CommandSearch().search("recent items", in: [submenu, leaf])

        XCTAssertEqual(results.map(\.command.id), ["leaf", "submenu"])
    }

    func testLegacyResultInitializerDefaultsMetadata() {
        let command = makeCommand(id: "a", title: "A")
        let result = CommandSearchResult(command: command, score: 1)

        XCTAssertEqual(result.matchSource, .title)
        XCTAssertEqual(result.titleHighlightRanges, [])
        XCTAssertNil(result.matchedAlias)
    }

    func testNormalizationSkipsTransliterationForASCII() {
        XCTAssertNil(CommandSearch.transliterated("Copy URL"))
        XCTAssertEqual(CommandSearch.normalizedVariants("Copy URL"), ["copyurl"])
        XCTAssertEqual(CommandSearch.compact("a-b c_1"), "abc1")
    }

    func testNormalizationTransliteratesNonASCII() {
        XCTAssertEqual(CommandSearch.normalizedVariants("文件"), ["文件", "wenjian"])
    }

    private func search(_ query: String, titles: [String]) -> [CommandSearchResult] {
        CommandSearch().search(query, in: titles.enumerated().map { makeCommand(id: "\($0.offset)", title: $0.element) })
    }

    private func highlighted(_ result: CommandSearchResult?) -> [String] {
        guard let result else {
            return []
        }

        return result.titleHighlightRanges.map { String(result.command.title[$0]) }
    }

    private func makeCommand(
        id: String,
        title: String,
        menuPath: [String] = [],
        subtitle: String? = nil,
        shortcut: String? = nil,
        aliases: [String] = []
    ) -> Command {
        Command(
            id: id,
            source: .menu,
            appScope: "com.example.app",
            title: title,
            subtitle: subtitle,
            menuPath: menuPath,
            shortcut: shortcut,
            aliases: aliases,
            searchTokens: menuPath,
            isEnabled: true,
            isChecked: false,
            rankSignals: .init(),
            action: .menu(path: menuPath + [title])
        )
    }
}
