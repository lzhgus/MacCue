import XCTest
@testable import MacCue

final class MenuCommandPerformerTests: XCTestCase {
    func testPreparesTargetApplicationBeforeExecutingMatchingMenuItem() {
        let performer = MenuCommandPerformer()
        let menuItem = makeMenuItem(path: ["Edit", "Copy URL as Markdown"])
        var events: [String] = []

        let didPerform = performer.perform(
            path: ["Edit", "Copy URL as Markdown"],
            in: [menuItem],
            prepareTargetApplication: {
                events.append("prepare")
            },
            scheduleExecution: { execute in
                events.append("schedule")
                execute()
            },
            execute: { item in
                events.append("execute:\(item.menuPath.joined(separator: "/"))")
                return true
            }
        )

        XCTAssertTrue(didPerform)
        XCTAssertEqual(events, ["prepare", "schedule", "execute:Edit/Copy URL as Markdown"])
    }

    func testSchedulesExecutionAfterPreparingTargetApplication() {
        let performer = MenuCommandPerformer()
        let menuItem = makeMenuItem(path: ["Edit", "Copy URL as Markdown"])
        var scheduledExecution: (() -> Void)?
        var events: [String] = []

        let didPerform = performer.perform(
            path: ["Edit", "Copy URL as Markdown"],
            in: [menuItem],
            prepareTargetApplication: {
                events.append("prepare")
            },
            scheduleExecution: { execute in
                events.append("schedule")
                scheduledExecution = execute
            },
            execute: { item in
                events.append("execute:\(item.menuPath.joined(separator: "/"))")
                return true
            }
        )

        XCTAssertTrue(didPerform)
        XCTAssertEqual(events, ["prepare", "schedule"])

        scheduledExecution?()

        XCTAssertEqual(events, ["prepare", "schedule", "execute:Edit/Copy URL as Markdown"])
    }

    func testDoesNotPrepareTargetApplicationWhenMenuItemIsMissing() {
        let performer = MenuCommandPerformer()
        var didPrepare = false

        let didPerform = performer.perform(
            path: ["Edit", "Copy URL as Markdown"],
            in: [makeMenuItem(path: ["Edit", "Copy"])],
            prepareTargetApplication: {
                didPrepare = true
            },
            scheduleExecution: { execute in
                execute()
            },
            execute: { _ in true }
        )

        XCTAssertFalse(didPerform)
        XCTAssertFalse(didPrepare)
    }

    // MARK: - Fallback chain

    func testDefaultExecutionDelayIsZero() {
        XCTAssertEqual(MenuCommandPerformer().executionDelay, 0)
        XCTAssertEqual(MenuCommandPerformer(executionDelay: 0.2).executionDelay, 0.2)
    }

    func testDirectPressSucceedsWithoutFallbacks() {
        let outcome = runChain(
            item: makeMenuItem(path: ["File", "Save"], shortcut: "⌘S"),
            pressResults: [true],
            reResolved: nil,
            syntheticResult: true
        )

        XCTAssertEqual(outcome.outcome, .pressed)
        XCTAssertEqual(outcome.events, ["press:cached"])
    }

    func testReResolvesStaleElementAndRetriesPress() {
        let outcome = runChain(
            item: makeMenuItem(path: ["File", "Save"], shortcut: "⌘S"),
            pressResults: [false, true],
            reResolved: makeMenuItem(path: ["File", "Save"], shortcut: "⌘S", id: "fresh"),
            syntheticResult: true
        )

        XCTAssertEqual(outcome.outcome, .pressedAfterReResolve)
        XCTAssertEqual(outcome.events, ["press:cached", "resolve:File/Save", "press:fresh"])
    }

    func testFallsBackToSyntheticShortcutWhenPressesFail() {
        let outcome = runChain(
            item: makeMenuItem(path: ["File", "Save"], shortcut: "⌘S"),
            pressResults: [false, false],
            reResolved: makeMenuItem(path: ["File", "Save"], shortcut: "⌘S", id: "fresh"),
            syntheticResult: true
        )

        XCTAssertEqual(outcome.outcome, .syntheticShortcut)
        XCTAssertEqual(outcome.events, ["press:cached", "resolve:File/Save", "press:fresh", "synthetic:⌘S"])
    }

    func testSkipsSyntheticShortcutWhenItemHasNone() {
        let outcome = runChain(
            item: makeMenuItem(path: ["File", "Export"], shortcut: nil),
            pressResults: [false],
            reResolved: nil,
            syntheticResult: true
        )

        XCTAssertEqual(outcome.outcome, .failed)
        XCTAssertEqual(outcome.events, ["press:cached", "resolve:File/Export"])
    }

    func testReportsFailureWhenEveryStepFails() {
        let outcome = runChain(
            item: makeMenuItem(path: ["File", "Save"], shortcut: "⌘S"),
            pressResults: [false],
            reResolved: nil,
            syntheticResult: false
        )

        XCTAssertEqual(outcome.outcome, .failed)
        XCTAssertEqual(outcome.outcome?.succeeded, false)
    }

    func testCompletionRunsOnlyAfterScheduledExecution() {
        var scheduled: (() -> Void)?
        var outcomes: [MenuCommandPerformer.Outcome] = []

        MenuCommandPerformer().perform(
            path: ["Edit", "Copy"],
            in: [makeMenuItem(path: ["Edit", "Copy"])],
            prepareTargetApplication: {},
            scheduleExecution: { scheduled = $0 },
            execute: { _ in true },
            completion: { outcomes.append($0) }
        )

        XCTAssertEqual(outcomes, [])
        scheduled?()
        XCTAssertEqual(outcomes, [.pressed])
    }

    func testCannotCompleteCountsAsDeliveredPress() {
        XCTAssertTrue(CommandExecutor.pressSucceeded(.success))
        XCTAssertTrue(CommandExecutor.pressSucceeded(.cannotComplete))
        XCTAssertFalse(CommandExecutor.pressSucceeded(.invalidUIElement))
        XCTAssertFalse(CommandExecutor.pressSucceeded(.actionUnsupported))
    }

    func testParsesSyntheticShortcutChords() {
        XCTAssertEqual(
            SyntheticShortcutSender.parse("⌘⇧S"),
            SyntheticShortcutSender.Chord(key: "S", flags: [.maskCommand, .maskShift])
        )
        XCTAssertEqual(
            SyntheticShortcutSender.parse("⌃⌥F12"),
            SyntheticShortcutSender.Chord(key: "F12", flags: [.maskControl, .maskAlternate])
        )
        XCTAssertNil(SyntheticShortcutSender.parse("⌘"))
    }

    private func runChain(
        item: ScannedMenuItem,
        pressResults: [Bool],
        reResolved: ScannedMenuItem?,
        syntheticResult: Bool
    ) -> (outcome: MenuCommandPerformer.Outcome?, events: [String]) {
        var events: [String] = []
        var remainingPresses = pressResults
        var outcome: MenuCommandPerformer.Outcome?

        let didSchedule = MenuCommandPerformer().perform(
            path: item.menuPath,
            in: [item],
            prepareTargetApplication: {},
            scheduleExecution: { $0() },
            execute: { pressed in
                events.append("press:\(pressed.id == "fresh" ? "fresh" : "cached")")
                return remainingPresses.isEmpty ? false : remainingPresses.removeFirst()
            },
            reResolve: { path in
                events.append("resolve:\(path.joined(separator: "/"))")
                return reResolved
            },
            syntheticShortcutFallback: { shortcut in
                events.append("synthetic:\(shortcut)")
                return syntheticResult
            },
            completion: { outcome = $0 }
        )

        XCTAssertTrue(didSchedule)
        return (outcome, events)
    }

    private func makeMenuItem(
        path: [String],
        children: [ScannedMenuItem] = [],
        shortcut: String? = nil,
        id: String? = nil
    ) -> ScannedMenuItem {
        ScannedMenuItem(
            id: id ?? path.joined(separator: "/"),
            title: path.last ?? "",
            menuPath: path,
            shortcut: shortcut,
            isEnabled: true,
            isChecked: false,
            children: children,
            element: nil
        )
    }
}
