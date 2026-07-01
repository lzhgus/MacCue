import XCTest
@testable import MacCue

final class MenuBlacklistRuleTests: XCTestCase {
    func testExcludeSelfHidesOnlyExactTargetPath() {
        let rule = MenuBlacklistRule(
            appScope: "com.example.app",
            targetPath: ["Help"],
            mode: .excludeSelf
        )

        XCTAssertTrue(rule.hides(menuPath: ["Help"], appScope: "com.example.app"))
        XCTAssertFalse(rule.hides(menuPath: ["Help", "Search"], appScope: "com.example.app"))
        XCTAssertFalse(rule.hides(menuPath: ["Help"], appScope: "com.other.app"))
    }

    func testExcludeChildrenHidesDescendantsOnly() {
        let rule = MenuBlacklistRule(
            appScope: nil,
            targetPath: ["Window"],
            mode: .excludeChildren
        )

        XCTAssertFalse(rule.hides(menuPath: ["Window"], appScope: "com.example.app"))
        XCTAssertTrue(rule.hides(menuPath: ["Window", "Minimize"], appScope: "com.example.app"))
    }

    func testExcludeSelfAndChildrenHidesExactTargetAndDescendants() {
        let rule = MenuBlacklistRule(
            appScope: nil,
            targetPath: ["Services"],
            mode: .excludeSelfAndChildren
        )

        XCTAssertTrue(rule.hides(menuPath: ["Services"], appScope: "com.example.app"))
        XCTAssertTrue(rule.hides(menuPath: ["Services", "Open in Terminal"], appScope: "com.example.app"))
        XCTAssertFalse(rule.hides(menuPath: ["File", "Services"], appScope: "com.example.app"))
    }
}
