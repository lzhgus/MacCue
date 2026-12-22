import Foundation

struct CommandHistoryEntry: Identifiable, Equatable {
    let commandID: String
    let usageCount: Int
    let lastUsedAt: Date?
    let isFavorite: Bool

    var id: String { commandID }
}

final class CommandHistoryStore {
    private struct Record: Codable {
        var usageCount: Int
        var lastUsedAt: Date?
        var isFavorite: Bool
    }

    private let userDefaults: UserDefaults
    private let storageKey: String
    private let cache = DecodedDefaultsCache()

    init(userDefaults: UserDefaults = .standard, storageKey: String = "MacCue.commandHistory") {
        self.userDefaults = userDefaults
        self.storageKey = storageKey
    }

    func rankSignals(for commandID: String) -> CommandRankSignals {
        guard let record = records()[commandID] else {
            return CommandRankSignals()
        }

        return CommandRankSignals(
            isFavorite: record.isFavorite,
            usageCount: record.usageCount,
            lastUsedAt: record.lastUsedAt
        )
    }

    func entries() -> [CommandHistoryEntry] {
        records()
            .map { commandID, record in
                CommandHistoryEntry(
                    commandID: commandID,
                    usageCount: record.usageCount,
                    lastUsedAt: record.lastUsedAt,
                    isFavorite: record.isFavorite
                )
            }
            .sorted { lhs, rhs in
                switch (lhs.lastUsedAt, rhs.lastUsedAt) {
                case let (lhsDate?, rhsDate?) where lhsDate != rhsDate:
                    return lhsDate > rhsDate
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    if lhs.usageCount != rhs.usageCount {
                        return lhs.usageCount > rhs.usageCount
                    }

                    return lhs.commandID.localizedCaseInsensitiveCompare(rhs.commandID) == .orderedAscending
                }
            }
    }

    func recordUsage(for commandID: String, at date: Date = Date()) {
        var allRecords = records()
        var record = allRecords[commandID] ?? Record(usageCount: 0, lastUsedAt: nil, isFavorite: false)
        record.usageCount += 1
        record.lastUsedAt = date
        allRecords[commandID] = record
        save(allRecords)
    }

    func setFavorite(_ isFavorite: Bool, for commandID: String) {
        var allRecords = records()
        var record = allRecords[commandID] ?? Record(usageCount: 0, lastUsedAt: nil, isFavorite: false)
        record.isFavorite = isFavorite
        allRecords[commandID] = record
        save(allRecords)
    }

    func clear() {
        cache.remove(forKey: storageKey, in: userDefaults)
    }

    private func records() -> [String: Record] {
        cache.value([String: Record].self, forKey: storageKey, in: userDefaults) ?? [:]
    }

    private func save(_ records: [String: Record]) {
        cache.set(records, forKey: storageKey, in: userDefaults)
    }
}
