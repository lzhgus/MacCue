import Foundation

/// Thread-safe memo of JSON values decoded from `UserDefaults`.
///
/// A cached value is reused only while the stored bytes are unchanged, so another
/// store instance writing the same key can never serve stale data. The hot path
/// (hundreds of lookups while indexing a menu) costs one defaults read and a byte
/// compare instead of a full `JSONDecoder` pass.
final class DecodedDefaultsCache {
    private struct Entry {
        let data: Data
        let value: Any
    }

    private let lock = NSLock()
    private var entries: [String: Entry] = [:]
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    func value<T: Decodable>(_ type: T.Type, forKey key: String, in defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else {
            lock.withLock { entries[key] = nil }
            return nil
        }

        if let cached = lock.withLock({ entries[key] }), cached.data == data, let value = cached.value as? T {
            return value
        }

        guard let value = try? decoder.decode(type, from: data) else {
            return nil
        }

        lock.withLock { entries[key] = Entry(data: data, value: value) }
        return value
    }

    func set<T: Encodable>(_ value: T, forKey key: String, in defaults: UserDefaults) {
        guard let data = try? encoder.encode(value) else {
            return
        }

        lock.withLock {
            defaults.set(data, forKey: key)
            entries[key] = Entry(data: data, value: value)
        }
    }

    func remove(forKey key: String, in defaults: UserDefaults) {
        lock.withLock {
            defaults.removeObject(forKey: key)
            entries[key] = nil
        }
    }
}
