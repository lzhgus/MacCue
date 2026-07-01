import Foundation

struct CommandSearchResult: Equatable {
    let command: Command
    let score: Int
}

struct CommandSearchIndex {
    fileprivate let entries: [IndexedCommand]
}

private struct IndexedCommand {
    let command: Command
    let aliasVariants: Set<String>
    let candidateVariants: Set<String>
    let rankBoost: Int
    let discoveryScore: Int
}

struct CommandSearch {
    private static let discoveryResultLimit = 20

    func search(_ query: String, in commands: [Command]) -> [CommandSearchResult] {
        search(query, in: makeIndex(for: commands))
    }

    func search(_ query: String, in index: CommandSearchIndex) -> [CommandSearchResult] {
        let normalizedQuery = Self.compact(Self.normalize(query))
        guard !normalizedQuery.isEmpty else {
            return Array(index.entries
                .compactMap { entry in
                    guard entry.command.isEnabled else { return nil }

                    let score = entry.discoveryScore
                    guard score > 0 else { return nil }

                    return CommandSearchResult(command: entry.command, score: score)
                }
                .sorted(by: sortResults)
                .prefix(Self.discoveryResultLimit)
            )
        }

        let results: [CommandSearchResult] = index.entries.compactMap { entry in
            guard entry.command.isEnabled else { return nil }
            guard let matchScore = bestMatchScore(for: normalizedQuery, entry: entry) else { return nil }
            return CommandSearchResult(command: entry.command, score: matchScore + entry.rankBoost)
        }

        let filteredResults: [CommandSearchResult]
        if results.contains(where: { $0.score >= 680 }) {
            filteredResults = results.filter { $0.score >= 680 }
        } else {
            filteredResults = results
        }

        return filteredResults.sorted(by: sortResults)
    }

    func makeIndex(for commands: [Command]) -> CommandSearchIndex {
        CommandSearchIndex(entries: commands.map { command in
            IndexedCommand(
                command: command,
                aliasVariants: variants(for: command.aliases),
                candidateVariants: variants(for: candidates(for: command)),
                rankBoost: rankBoost(for: command),
                discoveryScore: discoveryScore(for: command)
            )
        })
    }

    private func bestMatchScore(for query: String, entry: IndexedCommand) -> Int? {
        var best: Int?

        for variant in entry.aliasVariants {
            if variant == query {
                best = max(best ?? 0, 1_000)
            } else if variant.hasPrefix(query) {
                best = max(best ?? 0, 850)
            } else if variant.contains(query) {
                best = max(best ?? 0, 760)
            } else if Self.isStrongSubsequence(query, of: variant) {
                best = max(best ?? 0, 420)
            }
        }

        for variant in entry.candidateVariants {
            if variant == query {
                best = max(best ?? 0, 900)
            } else if variant.hasPrefix(query) {
                best = max(best ?? 0, 780)
            } else if variant.contains(query) {
                best = max(best ?? 0, 680)
            } else if Self.isStrongSubsequence(query, of: variant) {
                best = max(best ?? 0, 320)
            }
        }

        return best
    }

    private func variants(for values: [String]) -> Set<String> {
        values.reduce(into: Set<String>()) { result, value in
            result.formUnion(Self.normalizedVariants(value))
        }
    }

    private func candidates(for command: Command) -> [String] {
        [
            command.title,
            command.subtitle,
            command.shortcut,
            command.menuPath.joined(separator: " "),
            (command.menuPath + [command.title]).joined(separator: " "),
        ]
        .compactMap { $0 }
        + command.searchTokens
    }

    private func rankBoost(for command: Command) -> Int {
        var boost = 0
        if command.rankSignals.isFavorite {
            boost += 120
        }
        boost += min(command.rankSignals.usageCount * 8, 80)
        if command.rankSignals.lastUsedAt != nil {
            boost += 25
        }
        return boost
    }

    private func discoveryScore(for command: Command) -> Int {
        var score = rankBoost(for: command)
        if command.source == .custom {
            score += 100
        }
        if let shortcut = command.shortcut, !shortcut.isEmpty {
            score += 80
        }
        return score
    }

    private func sortResults(_ lhs: CommandSearchResult, _ rhs: CommandSearchResult) -> Bool {
        if lhs.score != rhs.score {
            return lhs.score > rhs.score
        }
        return lhs.command.title.localizedCaseInsensitiveCompare(rhs.command.title) == .orderedAscending
    }

    static func normalizedVariants(_ value: String) -> Set<String> {
        var variants: Set<String> = [compact(normalize(value))]
        if let latin = value.applyingTransform(.toLatin, reverse: false) {
            variants.insert(compact(normalize(latin)))
        }
        return variants
    }

    static func normalize(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
    }

    static func compact(_ value: String) -> String {
        value.unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init)
            .joined()
    }

    static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        subsequenceMatchWidth(needle, of: haystack) != nil
    }

    static func isStrongSubsequence(_ needle: String, of haystack: String) -> Bool {
        guard let width = subsequenceMatchWidth(needle, of: haystack) else {
            return false
        }

        let maxWidth = max(needle.count + 4, Int(Double(needle.count) * 2.5))
        return width <= maxWidth
    }

    private static func subsequenceMatchWidth(_ needle: String, of haystack: String) -> Int? {
        guard !needle.isEmpty else { return 0 }

        var needleIndex = needle.startIndex
        var firstMatchOffset: Int?
        var lastMatchOffset: Int?

        for (offset, character) in haystack.enumerated() {
            if character == needle[needleIndex] {
                if firstMatchOffset == nil {
                    firstMatchOffset = offset
                }
                lastMatchOffset = offset
                needleIndex = needle.index(after: needleIndex)
                if needleIndex == needle.endIndex {
                    guard let firstMatchOffset, let lastMatchOffset else {
                        return nil
                    }

                    return lastMatchOffset - firstMatchOffset + 1
                }
            }
        }
        return nil
    }
}
