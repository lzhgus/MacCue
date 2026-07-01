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

final class MenuCache {
    private struct Entry {
        let items: [ScannedMenuItem]
        let storedAt: Date
    }

    private let timeToLive: TimeInterval
    private var entries: [MenuCacheKey: Entry] = [:]

    init(timeToLive: TimeInterval = 30) {
        self.timeToLive = timeToLive
    }

    func items(for key: MenuCacheKey, now: Date = Date()) -> [ScannedMenuItem]? {
        guard let entry = entries[key] else {
            return nil
        }

        guard now.timeIntervalSince(entry.storedAt) <= timeToLive else {
            entries[key] = nil
            return nil
        }

        return entry.items
    }

    func store(_ items: [ScannedMenuItem], for key: MenuCacheKey, now: Date = Date()) {
        entries[key] = Entry(items: items, storedAt: now)
    }

    func invalidate(_ key: MenuCacheKey) {
        entries[key] = nil
    }

    func removeAll() {
        entries.removeAll()
    }
}
