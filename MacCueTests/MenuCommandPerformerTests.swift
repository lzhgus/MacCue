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

    private func makeMenuItem(path: [String], children: [ScannedMenuItem] = []) -> ScannedMenuItem {
        ScannedMenuItem(
            id: path.joined(separator: "/"),
            title: path.last ?? "",
            menuPath: path,
            shortcut: nil,
            isEnabled: true,
            isChecked: false,
            children: children,
            element: nil
        )
    }
}
