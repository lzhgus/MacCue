import AppKit
import Foundation

struct MenuCacheKey: Hashable {
    let bundleIdentifier: String?
    let processIdentifier: Int

    init(bundleIdentifier: String?, processIdentifier: Int) {
        self.bundleIdentifier = bundleIdentifier
        self.processIdentifier = processIdentifier
    }

    init(application: NSRunningApplication) {
        self.init(
            bundleIdentifier: application.bundleIdentifier,
            processIdentifier: Int(application.processIdentifier)
        )
    }
}

enum MenuCacheLookupResult {
    /// Younger than the soft TTL: use as-is.
    case fresh([ScannedMenuItem])
    /// Past the soft TTL but within the max stale age: show now, revalidate in the background.
    case stale([ScannedMenuItem])
    case miss

    var items: [ScannedMenuItem]? {
        switch self {
        case .fresh(let items), .stale(let items):
            return items
        case .miss:
            return nil
        }
    }
}

/// Stale-while-revalidate menu cache with LRU eviction. Safe to use from any thread,
/// so background warm-up scans can write directly into it.
final class MenuCache {
    private struct Entry {
        let items: [ScannedMenuItem]
        let storedAt: Date
        var lastAccess: UInt64
    }

    private let timeToLive: TimeInterval
    private let maxStaleAge: TimeInterval
    private let capacity: Int
    private let lock = NSLock()
    private var entries: [MenuCacheKey: Entry] = [:]
    private var accessClock: UInt64 = 0

    init(timeToLive: TimeInterval = 30, maxStaleAge: TimeInterval = 300, capacity: Int = 16) {
        self.timeToLive = timeToLive
        self.maxStaleAge = max(maxStaleAge, timeToLive)
        self.capacity = max(capacity, 1)
    }

    func lookup(_ key: MenuCacheKey, now: Date = Date()) -> MenuCacheLookupResult {
        lock.withLock {
            guard var entry = entries[key] else {
                return .miss
            }

            let age = now.timeIntervalSince(entry.storedAt)
            guard age <= maxStaleAge else {
                entries[key] = nil
                return .miss
            }

            entry.lastAccess = nextAccessTick()
            entries[key] = entry
            return age <= timeToLive ? .fresh(entry.items) : .stale(entry.items)
        }
    }

    /// Fresh items only; kept for callers that do not handle stale data.
    func items(for key: MenuCacheKey, now: Date = Date()) -> [ScannedMenuItem]? {
        if case .fresh(let items) = lookup(key, now: now) {
            return items
        }

        return nil
    }

    func store(_ items: [ScannedMenuItem], for key: MenuCacheKey, now: Date = Date()) {
        lock.withLock {
            entries[key] = Entry(items: items, storedAt: now, lastAccess: nextAccessTick())

            // ponytail: O(n) eviction scan, fine for a 16-entry cache.
            while entries.count > capacity,
                  let oldest = entries.min(by: { $0.value.lastAccess < $1.value.lastAccess })?.key {
                entries[oldest] = nil
            }
        }
    }

    func invalidate(_ key: MenuCacheKey) {
        lock.withLock { entries[key] = nil }
    }

    func invalidate(processIdentifier: Int) {
        lock.withLock {
            entries = entries.filter { $0.key.processIdentifier != processIdentifier }
        }
    }

    func removeAll() {
        lock.withLock { entries.removeAll() }
    }

    var count: Int {
        lock.withLock { entries.count }
    }

    private func nextAccessTick() -> UInt64 {
        accessClock += 1
        return accessClock
    }
}
