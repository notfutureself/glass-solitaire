import Foundation
import NaturalLanguage

/// One catalog game as the sidebar search sees it.
public struct GameSearchEntry: Sendable, Equatable, Hashable {
    public var id: String
    /// The name shown in the current interface language.
    public var displayName: String
    /// Other names for the same game: the English canonical name, the name in every supported language, the identifier.
    public var alternateNames: [String]
    /// Category titles in the current language and in every other supported language.
    public var categoryNames: [String]

    public init(id: String, displayName: String, alternateNames: [String], categoryNames: [String]) {
        self.id = id
        self.displayName = displayName
        self.alternateNames = alternateNames
        self.categoryNames = categoryNames
    }

    /// Builds the entry for a catalog game. Names and categories come from the string catalog in
    /// every supported language (`CatalogLanguage.allCases`), so all of them are always searchable
    /// whichever one the interface shows, and a language added later is picked up automatically.
    public static func catalog(_ meta: GameMetadata, language: CatalogLanguage) -> GameSearchEntry {
        let nameKey = "game.\(meta.id).name"
        let categoryKey = StringCatalog.categoryKey(for: meta.category)
        let display = StringCatalog.text(nameKey, language)
        var alternates: [String] = []
        // The base English catalog name first, then the name in each supported language, then the identifier.
        let nameCandidates = [meta.name] + CatalogLanguage.allCases.map { StringCatalog.text(nameKey, $0) }
            + [meta.id.replacingOccurrences(of: "-", with: " ")]
        for candidate in nameCandidates where candidate != display && !alternates.contains(candidate) {
            alternates.append(candidate)
        }
        // Popular aliases ("Aranha" for Spider, "Patience" for Klondike), in English and pt-BR.
        for alias in GameSearchAliases.aliases(for: meta.id) where alias != display && !alternates.contains(alias) {
            alternates.append(alias)
        }
        var categories: [String] = []
        let categoryCandidates = [StringCatalog.text(categoryKey, language), meta.category]
            + CatalogLanguage.allCases.map { StringCatalog.text(categoryKey, $0) }
        for candidate in categoryCandidates where !categories.contains(candidate) {
            categories.append(candidate)
        }
        return GameSearchEntry(id: meta.id, displayName: display, alternateNames: alternates, categoryNames: categories)
    }
}

/// Why a game matched, best first. Game titles always outrank alternate names, which outrank categories.
public enum GameSearchTier: Int, Comparable, Sendable {
    case exactName = 0
    case namePrefix
    case nameWordPrefix
    case nameSubstring
    case alternateName
    case category
    case nameTypo

    public static func < (lhs: GameSearchTier, rhs: GameSearchTier) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct GameSearchHit: Sendable, Equatable {
    public var id: String
    public var tier: GameSearchTier
}

/// Sidebar game search built only on Foundation and NaturalLanguage.
///
/// Text is folded with folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive]),
/// so "alterna" finds "Alternância" and "ladroes" finds "Ladrões". Words come from
/// NLTokenizer(unit: .word). Rules text is never searched, so prose such as
/// "alternando cores" cannot pull unrelated games above the game whose name was typed.
public enum GameSearchEngine {
    /// Matches for query, best first. Ties keep the catalog order of entries.
    /// An empty or blank query returns every entry in its original order.
    /// Reference implementation kept for parity tests: normalizes and tokenizes every field of
    /// every entry on each call. `search` returns the same hits through the pre-normalized index.
    static func referenceSearch(_ query: String, in entries: [GameSearchEntry], locale: Locale = Locale(identifier: "pt_BR")) -> [GameSearchHit] {
        let foldedQuery = normalize(query, locale: locale)
        let queryTokens = tokens(foldedQuery)
        guard !foldedQuery.isEmpty, !queryTokens.isEmpty else {
            return entries.map { GameSearchHit(id: $0.id, tier: .exactName) }
        }
        let compactQuery = foldedQuery.filter { !$0.isWhitespace }

        var scored: [(index: Int, hit: GameSearchHit)] = []
        for (index, entry) in entries.enumerated() {
            if let tier = tier(for: entry, query: foldedQuery, compactQuery: compactQuery, queryTokens: queryTokens, locale: locale) {
                scored.append((index, GameSearchHit(id: entry.id, tier: tier)))
            }
        }
        scored.sort {
            if $0.hit.tier != $1.hit.tier { return $0.hit.tier < $1.hit.tier }
            // Same tier: keep the catalog order, so the family's main game (Klondike, Spider, Yukon)
            // stays ahead of its variants.
            return $0.index < $1.index
        }
        return scored.map(\.hit)
    }

    /// Matches for query, best first, through a pre-normalized index of `entries` (cached).
    /// An empty or blank query returns every entry in its original order.
    public static func search(_ query: String, in entries: [GameSearchEntry], locale: Locale = Locale(identifier: "pt_BR")) -> [GameSearchHit] {
        GameSearchIndex.cached(for: entries, locale: locale).search(query)
    }

    /// Ranked identifiers, best first.
    public static func rankedIDs(_ query: String, in entries: [GameSearchEntry], locale: Locale = Locale(identifier: "pt_BR")) -> [String] {
        search(query, in: entries, locale: locale).map(\.id)
    }

    // MARK: - Scoring

    private struct Field {
        var text: String
        var compact: String
        var tokens: [String]
    }

    private static func field(_ raw: String, locale: Locale) -> Field {
        let text = normalize(raw, locale: locale)
        return Field(text: text, compact: text.filter { !$0.isWhitespace }, tokens: tokens(text))
    }

    private static func tier(
        for entry: GameSearchEntry,
        query: String,
        compactQuery: String,
        queryTokens: [String],
        locale: Locale
    ) -> GameSearchTier? {
        let name = field(entry.displayName, locale: locale)
        if name.text == query || name.compact == compactQuery { return .exactName }
        if name.text.hasPrefix(query) || name.compact.hasPrefix(compactQuery) { return .namePrefix }
        if allTokensMatch(queryTokens, in: name.tokens, by: { token, word in word.hasPrefix(token) }) {
            return .nameWordPrefix
        }
        if name.text.contains(query) || name.compact.contains(compactQuery)
            || allTokensMatch(queryTokens, in: name.tokens, by: { token, word in word.contains(token) }) {
            return .nameSubstring
        }

        // Alternate names and the identifier, in any supported language.
        for alternate in entry.alternateNames {
            let other = field(alternate, locale: locale)
            if other.text.contains(query) || other.compact.contains(compactQuery)
                || allTokensMatch(queryTokens, in: other.tokens, by: { token, word in word.hasPrefix(token) })
                || allTokensMatch(queryTokens, in: other.tokens, by: { token, word in word.contains(token) }) {
                return .alternateName
            }
        }

        for category in entry.categoryNames {
            let group = field(category, locale: locale)
            if group.text.contains(query) || group.compact.contains(compactQuery)
                || allTokensMatch(queryTokens, in: group.tokens, by: { token, word in word.hasPrefix(token) }) {
                return .category
            }
        }

        // Gentle typo tolerance on the displayed name and the alternate names.
        let nameFields = [name] + entry.alternateNames.map { field($0, locale: locale) }
        var bestDistance: Int?
        for candidate in nameFields {
            if let distance = typoDistance(queryTokens, candidate.tokens), bestDistance == nil || distance < bestDistance! {
                bestDistance = distance
            }
        }
        if bestDistance != nil { return .nameTypo }
        return nil
    }

    private static func allTokensMatch(_ queryTokens: [String], in words: [String], by predicate: (String, String) -> Bool) -> Bool {
        guard !queryTokens.isEmpty, !words.isEmpty else { return false }
        return queryTokens.allSatisfy { token in words.contains { predicate(token, $0) } }
    }

    /// Sum of per-token edit distances when every query token is within the allowed distance of some word.
    private static func typoDistance(_ queryTokens: [String], _ words: [String]) -> Int? {
        guard !words.isEmpty else { return nil }
        var total = 0
        for token in queryTokens {
            let allowed = allowedTypos(for: token)
            var best: Int?
            for word in words {
                if word.hasPrefix(token) { best = 0; break }
                guard allowed > 0 else { continue }
                // Compare against the whole word and against its leading part of the token's length,
                // so a mistyped prefix of a longer name still counts.
                var candidates = [word]
                if word.count > token.count { candidates.append(String(word.prefix(token.count))) }
                for candidate in candidates {
                    let distance = editDistance(token, candidate, limit: allowed)
                    if distance <= allowed, best == nil || distance < best! { best = distance }
                }
            }
            guard let best else { return nil }
            total += best
        }
        return total
    }

    private static func allowedTypos(for token: String) -> Int {
        if token.count >= 7 { return 2 }
        if token.count >= 4 { return 1 }
        return 0
    }

    /// Levenshtein distance, stopping early once it must exceed limit.
    static func editDistance(_ a: String, _ b: String, limit: Int) -> Int {
        let lhs = Array(a), rhs = Array(b)
        if abs(lhs.count - rhs.count) > limit { return limit + 1 }
        if lhs.isEmpty { return rhs.count }
        if rhs.isEmpty { return lhs.count }
        var previous = Array(0...rhs.count)
        var current = [Int](repeating: 0, count: rhs.count + 1)
        for i in 1...lhs.count {
            current[0] = i
            var rowMinimum = current[0]
            for j in 1...rhs.count {
                let cost = lhs[i - 1] == rhs[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                rowMinimum = min(rowMinimum, current[j])
            }
            if rowMinimum > limit { return limit + 1 }
            swap(&previous, &current)
        }
        return previous[rhs.count]
    }

    // MARK: - Text

    /// Case-, diacritic- and width-insensitive text with apostrophes dropped and other punctuation
    /// turned into spaces, whitespace collapsed.
    static func normalize(_ raw: String, locale: Locale) -> String {
        let folded = raw.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: locale)
        var scalars = String.UnicodeScalarView()
        for scalar in folded.unicodeScalars {
            if scalar == "'" || scalar == "\u{2019}" || scalar == "\u{02BC}" { continue }
            if CharacterSet.punctuationCharacters.contains(scalar) || CharacterSet.symbols.contains(scalar) {
                scalars.append(" ")
            } else {
                scalars.append(scalar)
            }
        }
        return String(scalars).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Words of an already normalized string, via NaturalLanguage.
    static func tokens(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).map { String(text[$0]) }
    }
}
