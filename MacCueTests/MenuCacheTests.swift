import XCTest
@testable import MacCue

final class MenuCacheTests: XCTestCase {
    func testReturnsCachedItemsBeforeExpiration() {
        let cache = MenuCache(timeToLive: 10)
        let key = MenuCacheKey(bundleIdentifier: "com.example.App", processIdentifier: 42)
        let item = makeItem(id: "file")

        cache.store([item], for: key, now: Date(timeIntervalSince1970: 100))

        XCTAssertEqual(cache.items(for: key, now: Date(timeIntervalSince1970: 109))?.map(\.id), ["file"])
    }

    func testReturnsNilAfterExpiration() {
        let cache = MenuCache(timeToLive: 10)
        let key = MenuCacheKey(bundleIdentifier: "com.example.App", processIdentifier: 42)

        cache.store([makeItem(id: "file")], for: key, now: Date(timeIntervalSince1970: 100))

        XCTAssertNil(cache.items(for: key, now: Date(timeIntervalSince1970: 111)))
    }

    func testSeparatesItemsByApplicationIdentity() {
        let cache = MenuCache(timeToLive: 10)
        let firstKey = MenuCacheKey(bundleIdentifier: "com.example.App", processIdentifier: 42)
        let secondKey = MenuCacheKey(bundleIdentifier: "com.example.App", processIdentifier: 43)

        cache.store([makeItem(id: "first")], for: firstKey, now: Date(timeIntervalSince1970: 100))
        cache.store([makeItem(id: "second")], for: secondKey, now: Date(timeIntervalSince1970: 100))

        XCTAssertEqual(cache.items(for: firstKey, now: Date(timeIntervalSince1970: 100))?.map(\.id), ["first"])
        XCTAssertEqual(cache.items(for: secondKey, now: Date(timeIntervalSince1970: 100))?.map(\.id), ["second"])
    }

    func testInvalidatesSpecificApplication() {
        let cache = MenuCache(timeToLive: 10)
        let key = MenuCacheKey(bundleIdentifier: "com.example.App", processIdentifier: 42)

        cache.store([makeItem(id: "file")], for: key, now: Date(timeIntervalSince1970: 100))
        cache.invalidate(key)

        XCTAssertNil(cache.items(for: key, now: Date(timeIntervalSince1970: 100)))
    }

    private func makeItem(id: String) -> ScannedMenuItem {
        ScannedMenuItem(
            id: id,
            title: id,
            menuPath: ["File", id],
            shortcut: nil,
            isEnabled: true,
            isChecked: false,
            children: [],
            element: nil
        )
    }
}
