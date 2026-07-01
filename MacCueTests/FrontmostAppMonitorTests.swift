import XCTest
@testable import MacCue

final class FrontmostAppMonitorTests: XCTestCase {
    func testTreatsOwnBundleIdentifierAsNotExternal() {
        let resolver = FrontmostAppResolver(ownBundleIdentifier: "com.maccue.app")

        XCTAssertFalse(resolver.isExternal(bundleIdentifier: "com.maccue.app"))
    }

    func testTreatsOtherBundleIdentifierAsExternal() {
        let resolver = FrontmostAppResolver(ownBundleIdentifier: "com.maccue.app")

        XCTAssertTrue(resolver.isExternal(bundleIdentifier: "company.thebrowser.dia"))
    }

    func testUsesCachedApplicationWhenFrontmostApplicationIsSelf() {
        let resolver = FrontmostAppResolver(ownBundleIdentifier: "com.maccue.app")

        XCTAssertTrue(resolver.shouldUseCachedExternalApplication(frontmostBundleIdentifier: "com.maccue.app"))
    }

    func testDoesNotUseCachedApplicationWhenFrontmostApplicationIsExternal() {
        let resolver = FrontmostAppResolver(ownBundleIdentifier: "com.maccue.app")

        XCTAssertFalse(resolver.shouldUseCachedExternalApplication(frontmostBundleIdentifier: "company.thebrowser.dia"))
    }
}
