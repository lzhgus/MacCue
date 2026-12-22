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

    func testLookupIsFreshWithinSoftTTLThenStaleThenMiss() {
        let cache = MenuCache(timeToLive: 30, maxStaleAge: 300)
        let key = MenuCacheKey(bundleIdentifier: "com.example.App", processIdentifier: 42)
        cache.store([makeItem(id: "file")], for: key, now: Date(timeIntervalSince1970: 0))

        XCTAssertEqual(lookupState(cache.lookup(key, now: Date(timeIntervalSince1970: 30))), "fresh:file")
        XCTAssertEqual(lookupState(cache.lookup(key, now: Date(timeIntervalSince1970: 31))), "stale:file")
        XCTAssertEqual(lookupState(cache.lookup(key, now: Date(timeIntervalSince1970: 300))), "stale:file")
        XCTAssertEqual(lookupState(cache.lookup(key, now: Date(timeIntervalSince1970: 301))), "miss")
        // Expired entries are dropped, not resurrected.
        XCTAssertEqual(lookupState(cache.lookup(key, now: Date(timeIntervalSince1970: 0))), "miss")
    }

    func testStaleItemsAreNotReturnedByLegacyFreshOnlyAccessor() {
        let cache = MenuCache(timeToLive: 10, maxStaleAge: 100)
        let key = MenuCacheKey(bundleIdentifier: "com.example.App", processIdentifier: 42)
        cache.store([makeItem(id: "file")], for: key, now: Date(timeIntervalSince1970: 0))

        XCTAssertNil(cache.items(for: key, now: Date(timeIntervalSince1970: 50)))
        XCTAssertEqual(lookupState(cache.lookup(key, now: Date(timeIntervalSince1970: 50))), "stale:file")
    }

    func testEvictsLeastRecentlyUsedEntryAtCapacity() {
        let cache = MenuCache(capacity: 2)
        let first = MenuCacheKey(bundleIdentifier: "a", processIdentifier: 1)
        let second = MenuCacheKey(bundleIdentifier: "b", processIdentifier: 2)
        let third = MenuCacheKey(bundleIdentifier: "c", processIdentifier: 3)
        let now = Date()

        cache.store([makeItem(id: "a")], for: first, now: now)
        cache.store([makeItem(id: "b")], for: second, now: now)
        _ = cache.lookup(first, now: now) // first is now more recent than second
        cache.store([makeItem(id: "c")], for: third, now: now)

        XCTAssertEqual(cache.count, 2)
        XCTAssertEqual(lookupState(cache.lookup(second, now: now)), "miss")
        XCTAssertEqual(lookupState(cache.lookup(first, now: now)), "fresh:a")
        XCTAssertEqual(lookupState(cache.lookup(third, now: now)), "fresh:c")
    }

    func testDefaultCapacityIsSixteenApplications() {
        let cache = MenuCache()
        for pid in 0..<20 {
            cache.store([makeItem(id: "\(pid)")], for: MenuCacheKey(bundleIdentifier: "app", processIdentifier: pid))
        }

        XCTAssertEqual(cache.count, 16)
    }

    func testInvalidatesAllEntriesForProcessIdentifier() {
        let cache = MenuCache()
        let now = Date()
        cache.store([makeItem(id: "x")], for: MenuCacheKey(bundleIdentifier: "com.example.App", processIdentifier: 42), now: now)
        cache.store([makeItem(id: "y")], for: MenuCacheKey(bundleIdentifier: nil, processIdentifier: 42), now: now)
        cache.store([makeItem(id: "z")], for: MenuCacheKey(bundleIdentifier: "com.example.Other", processIdentifier: 7), now: now)

        cache.invalidate(processIdentifier: 42)

        XCTAssertEqual(cache.count, 1)
        XCTAssertEqual(
            lookupState(cache.lookup(MenuCacheKey(bundleIdentifier: "com.example.Other", processIdentifier: 7), now: now)),
            "fresh:z"
        )
    }

    func testConcurrentStoresAndLookupsAreSafe() {
        let cache = MenuCache(capacity: 4)
        DispatchQueue.concurrentPerform(iterations: 500) { index in
            let key = MenuCacheKey(bundleIdentifier: "app", processIdentifier: index % 8)
            cache.store([makeItem(id: "\(index)")], for: key)
            _ = cache.lookup(key)
        }

        XCTAssertLessThanOrEqual(cache.count, 4)
    }

    private func lookupState(_ result: MenuCacheLookupResult) -> String {
        switch result {
        case .fresh(let items):
            return "fresh:" + items.map(\.id).joined(separator: ",")
        case .stale(let items):
            return "stale:" + items.map(\.id).joined(separator: ",")
        case .miss:
            return "miss"
        }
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
