import Foundation

enum CommandMatchSource: Equatable {
    case discovery
    case title
    case subtitle
    case menuPath
    case alias
    case shortcut
    case transliteration
}

struct CommandSearchResult: Equatable {
    let command: Command
    let score: Int
    let matchSource: CommandMatchSource
    /// Ranges in `command.title` to highlight; empty when the query did not hit the title.
    let titleHighlightRanges: [Range<String.Index>]
    let matchedAlias: String?

    init(
        command: Command,
        score: Int,
        matchSource: CommandMatchSource = .title,
        titleHighlightRanges: [Range<String.Index>] = [],
        matchedAlias: String? = nil
    ) {
        self.command = command
        self.score = score
        self.matchSource = matchSource
        self.titleHighlightRanges = titleHighlightRanges
        self.matchedAlias = matchedAlias
    }
}

struct CommandSearchIndex {
    fileprivate let entries: [IndexedCommand]
}

private struct SearchVariant {
    let text: String
    let source: CommandMatchSource
    let alias: String?
}

private struct IndexedCommand {
    let command: Command
    let aliasVariants: [SearchVariant]
    let candidateVariants: [SearchVariant]
    let rankBoost: Int
    let discoveryScore: Int
}

struct CommandSearch {
    static let defaultResultLimit = 50
    private static let discoveryResultLimit = 20
    private static let strongMatchThreshold = 680
    /// Drill-in menus rank below executable leaves with the same match quality.
    private static let submenuPenalty = 60

    func search(_ query: String, in commands: [Command], limit: Int = defaultResultLimit) -> [CommandSearchResult] {
        search(query, in: makeIndex(for: commands), limit: limit)
    }

    func search(_ query: String, in index: CommandSearchIndex, limit: Int = defaultResultLimit) -> [CommandSearchResult] {
        let normalizedQuery = Self.compact(Self.normalize(query))
        guard !normalizedQuery.isEmpty else {
            return Array(index.entries
                .compactMap { entry in
                    guard entry.command.isEnabled else { return nil }

                    let score = entry.discoveryScore
                    guard score > 0 else { return nil }

                    return CommandSearchResult(command: entry.command, score: score, matchSource: .discovery)
                }
                .sorted(by: sortResults)
                .prefix(Self.discoveryResultLimit)
            )
        }

        let matches: [(entry: IndexedCommand, score: Int, variant: SearchVariant)] = index.entries.compactMap { entry in
            guard entry.command.isEnabled else { return nil }
            guard let match = bestMatch(for: normalizedQuery, entry: entry) else { return nil }
            return (entry, match.score + entry.rankBoost, match.variant)
        }

        let hasStrongMatch = matches.contains { $0.score >= Self.strongMatchThreshold }
        return matches
            .filter { !hasStrongMatch || $0.score >= Self.strongMatchThreshold }
            .sorted { Self.ranksBefore(($0.score, $0.entry.command.title), ($1.score, $1.entry.command.title)) }
            .prefix(max(limit, 0))
            .map { match in
                // Highlights are computed only for the rows that will be displayed.
                CommandSearchResult(
                    command: match.entry.command,
                    score: match.score,
                    matchSource: match.variant.source,
                    titleHighlightRanges: Self.highlightRanges(of: normalizedQuery, in: match.entry.command.title),
                    matchedAlias: match.variant.alias
                )
            }
    }

    func makeIndex(for commands: [Command]) -> CommandSearchIndex {
        let signposter = PerformanceSignposts.signposter
        let state = signposter.beginInterval("SearchIndexBuild", id: signposter.makeSignpostID())
        defer { signposter.endInterval("SearchIndexBuild", state) }

        return CommandSearchIndex(entries: commands.map { command in
            IndexedCommand(
                command: command,
                aliasVariants: variants(for: command.aliases.map { ($0, .alias, $0) }),
                candidateVariants: variants(for: candidates(for: command)),
                rankBoost: rankBoost(for: command),
                discoveryScore: discoveryScore(for: command)
            )
        })
    }

    private func bestMatch(for query: String, entry: IndexedCommand) -> (score: Int, variant: SearchVariant)? {
        var best: (score: Int, variant: SearchVariant)?

        func consider(_ variants: [SearchVariant], exact: Int, prefix: Int, contains: Int, fuzzy: Int) {
            for variant in variants {
                let score: Int
                if variant.text == query {
                    score = exact
                } else if variant.text.hasPrefix(query) {
                    score = prefix
                } else if variant.text.contains(query) {
                    score = contains
                } else if Self.isStrongSubsequence(query, of: variant.text) {
                    score = fuzzy
                } else {
                    continue
                }

                // Strictly greater keeps the earliest (highest-priority) source on ties.
                if score > (best?.score ?? 0) {
                    best = (score, variant)
                }
            }
        }

        consider(entry.aliasVariants, exact: 1_000, prefix: 850, contains: 760, fuzzy: 420)
        consider(entry.candidateVariants, exact: 900, prefix: 780, contains: 680, fuzzy: 320)
        return best
    }

    /// Normalized variants tagged with where they came from, deduplicated keeping the first tag.
    private func variants(for values: [(String, CommandMatchSource, String?)]) -> [SearchVariant] {
        var seen = Set<String>()
        var result: [SearchVariant] = []

        for (value, source, alias) in values {
            let direct = Self.compact(Self.normalize(value))
            if seen.insert(direct).inserted {
                result.append(SearchVariant(text: direct, source: source, alias: alias))
            }

            if let latin = Self.transliterated(value) {
                let latinVariant = Self.compact(Self.normalize(latin))
                if seen.insert(latinVariant).inserted {
                    let latinSource: CommandMatchSource = source == .alias ? .alias : .transliteration
                    result.append(SearchVariant(text: latinVariant, source: latinSource, alias: alias))
                }
            }
        }

        return result
    }

    private func candidates(for command: Command) -> [(String, CommandMatchSource, String?)] {
        var values: [(String, CommandMatchSource, String?)] = [(command.title, .title, nil)]
        if let subtitle = command.subtitle {
            values.append((subtitle, .subtitle, nil))
        }
        if let shortcut = command.shortcut {
            values.append((shortcut, .shortcut, nil))
        }
        values.append((command.menuPath.joined(separator: " "), .menuPath, nil))
        values.append(((command.menuPath + [command.title]).joined(separator: " "), .menuPath, nil))
        values += command.searchTokens.map { ($0, .menuPath, nil) }
        return values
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
        if command.isSubmenu {
            boost -= Self.submenuPenalty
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
        Self.ranksBefore((lhs.score, lhs.command.title), (rhs.score, rhs.command.title))
    }

    private static func ranksBefore(_ lhs: (score: Int, title: String), _ rhs: (score: Int, title: String)) -> Bool {
        if lhs.score != rhs.score {
            return lhs.score > rhs.score
        }
        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    // MARK: - Normalization

    static func normalizedVariants(_ value: String) -> Set<String> {
        var variants: Set<String> = [compact(normalize(value))]
        if let latin = transliterated(value) {
            variants.insert(compact(normalize(latin)))
        }
        return variants
    }

    /// Latin transliteration for non-ASCII text; `nil` for pure ASCII, which needs none.
    static func transliterated(_ value: String) -> String? {
        guard !isASCII(value) else {
            return nil
        }

        return value.applyingTransform(.toLatin, reverse: false)
    }

    static func normalize(_ value: String) -> String {
        if isASCII(value) {
            return value.lowercased()
        }

        return value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
    }

    static func compact(_ value: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in value.unicodeScalars where CharacterSet.alphanumerics.contains(scalar) {
            scalars.append(scalar)
        }
        return String(scalars)
    }

    private static func isASCII(_ value: String) -> Bool {
        value.utf8.allSatisfy { $0 < 0x80 }
    }

    // MARK: - Subsequence matching

    static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        subsequenceMatchWidth(needle, of: haystack) != nil
    }

    static func isStrongSubsequence(_ needle: String, of haystack: String) -> Bool {
        guard let width = subsequenceMatchWidth(needle, of: haystack) else {
            return false
        }

        return width <= maxStrongWidth(forNeedleLength: needle.count)
    }

    private static func maxStrongWidth(forNeedleLength length: Int) -> Int {
        max(length + 4, Int(Double(length) * 2.5))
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

    // MARK: - Highlighting

    /// Maps a match of the compacted query back to ranges of the original title. Tries a
    /// contiguous hit, then a tight fuzzy subsequence, first on the case/diacritic-folded
    /// title and then on a per-character transliteration (e.g. pinyin for Chinese titles).
    static func highlightRanges(of normalizedQuery: String, in title: String) -> [Range<String.Index>] {
        let query = Array(normalizedQuery.unicodeScalars)
        guard !query.isEmpty, !title.isEmpty else {
            return []
        }

        var projections = [projection(of: title, transliterate: false)]
        if !isASCII(title) {
            projections.append(projection(of: title, transliterate: true))
        }

        for projected in projections {
            if let offsets = contiguousMatch(query, in: projected.scalars)
                ?? tightSubsequenceMatch(query, in: projected.scalars) {
                return mergedRanges(offsets.map { projected.owners[$0] })
            }
        }

        return []
    }

    /// The normalized, compacted title as scalars, plus the original character range each came from.
    private static func projection(
        of title: String,
        transliterate: Bool
    ) -> (scalars: [Unicode.Scalar], owners: [Range<String.Index>]) {
        var scalars: [Unicode.Scalar] = []
        var owners: [Range<String.Index>] = []
        var index = title.startIndex

        while index < title.endIndex {
            let next = title.index(after: index)
            let character = String(title[index..<next])
            let source = transliterate ? (transliterated(character) ?? character) : character
            for scalar in compact(normalize(source)).unicodeScalars {
                scalars.append(scalar)
                owners.append(index..<next)
            }
            index = next
        }

        return (scalars, owners)
    }

    private static func contiguousMatch(_ query: [Unicode.Scalar], in text: [Unicode.Scalar]) -> [Int]? {
        guard query.count <= text.count else {
            return nil
        }

        for start in 0...(text.count - query.count) where text[start..<(start + query.count)].elementsEqual(query) {
            return Array(start..<(start + query.count))
        }

        return nil
    }

    /// The narrowest subsequence window, accepted only if as tight as `isStrongSubsequence` requires.
    private static func tightSubsequenceMatch(_ query: [Unicode.Scalar], in text: [Unicode.Scalar]) -> [Int]? {
        var best: [Int]?

        for start in text.indices where text[start] == query[0] {
            var offsets = [start]
            var position = start + 1
            for scalar in query.dropFirst() {
                guard let found = text[position...].firstIndex(of: scalar) else {
                    break
                }
                offsets.append(found)
                position = found + 1
            }

            guard offsets.count == query.count else {
                break // Later starts cannot complete the match either.
            }

            if let current = best, (current.last! - current[0]) <= (offsets.last! - offsets[0]) {
                continue
            }
            best = offsets
        }

        guard let best, best.last! - best[0] + 1 <= maxStrongWidth(forNeedleLength: query.count) else {
            return nil
        }

        return best
    }

    private static func mergedRanges(_ ranges: [Range<String.Index>]) -> [Range<String.Index>] {
        var merged: [Range<String.Index>] = []
        for range in ranges {
            if let last = merged.last, last.upperBound >= range.lowerBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        return merged
    }
}
