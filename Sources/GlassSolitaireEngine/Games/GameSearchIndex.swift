import Foundation
import NaturalLanguage

/// Which part of a catalog entry a pre-normalized field came from.
enum GameSearchFieldKind: UInt8, Sendable {
    case displayName = 0
    case alternateName = 1
    case category = 2
}

/// One searchable text, normalized and tokenized once when the index is built.
struct IndexedSearchField: Sendable {
    /// `GameSearchEngine.normalize(...)` as UTF-8 bytes.
    var text: [UInt8]
    /// `text` without spaces.
    var compact: [UInt8]
    /// Words from `NLTokenizer(unit: .word)`, each as UTF-8 bytes, with their Character counts.
    var tokens: [[UInt8]]
    var tokenLengths: [Int]
    var kind: GameSearchFieldKind
}

/// One catalog game inside a `GameSearchIndex`.
struct IndexedSearchGame: Sendable {
    var id: String
    /// Position of the entry in the list the index was built from; ties keep this order.
    var catalogIndex: Int
    /// Display name first, then alternate names (including aliases), then category names.
    var fields: [IndexedSearchField]
}

/// Immutable, pre-normalized search index over a list of `GameSearchEntry`.
///
/// Building it normalizes and tokenizes every field once. A query then normalizes and tokenizes
/// only the query string and scans the stored UTF-8 bytes linearly, applying exactly the ranking
/// tiers of `GameSearchEngine.referenceSearch`: exact name > name prefix > word prefix > substring
/// > alternate name/alias > category > typo. All words of a multi-word query must match within the
/// same field.
public struct GameSearchIndex: Sendable {
    let localeIdentifier: String
    var games: [IndexedSearchGame]

    init(entries: [GameSearchEntry], locale: Locale) {
        localeIdentifier = locale.identifier
        games = entries.enumerated().map { index, entry in
            var fields = [Self.makeField(entry.displayName, locale: locale, kind: .displayName)]
            fields += entry.alternateNames.map { Self.makeField($0, locale: locale, kind: .alternateName) }
            fields += entry.categoryNames.map { Self.makeField($0, locale: locale, kind: .category) }
            return IndexedSearchGame(id: entry.id, catalogIndex: index, fields: fields)
        }
    }

    /// Index of every catalog game as seen in `language`, built once per language.
    public static func catalog(language: CatalogLanguage) -> GameSearchIndex {
        CatalogIndexCache.shared.index(for: language)
    }

    /// Cached index for an arbitrary entry list (used by `GameSearchEngine.search`).
    static func cached(for entries: [GameSearchEntry], locale: Locale) -> GameSearchIndex {
        EntryIndexCache.shared.index(for: entries, locale: locale)
    }

    private static func makeField(_ raw: String, locale: Locale, kind: GameSearchFieldKind) -> IndexedSearchField {
        let normalized = GameSearchEngine.normalize(raw, locale: locale)
        let words = GameSearchEngine.tokens(normalized)
        let bytes = Array(normalized.utf8)
        return IndexedSearchField(
            text: bytes,
            compact: bytes.filter { $0 != 0x20 },
            tokens: words.map { Array($0.utf8) },
            tokenLengths: words.map(\.count),
            kind: kind
        )
    }

    // MARK: - Query

    /// Matches for `query`, best first, with the same rules as `GameSearchEngine.referenceSearch`.
    public func search(_ query: String) -> [GameSearchHit] {
        search(query, locale: Locale(identifier: localeIdentifier))
    }

    func search(_ query: String, locale: Locale) -> [GameSearchHit] {
        let folded = GameSearchEngine.normalize(query, locale: locale)
        let queryWords = GameSearchEngine.tokens(folded)
        guard !folded.isEmpty, !queryWords.isEmpty else {
            return games.map { GameSearchHit(id: $0.id, tier: .exactName) }
        }
        let foldedBytes = Array(folded.utf8)
        let q = Query(
            text: foldedBytes,
            compact: foldedBytes.filter { $0 != 0x20 },
            tokens: queryWords.map { Array($0.utf8) },
            tokenLengths: queryWords.map(\.count)
        )

        var scratch = EditScratch()
        var scored: [(tier: GameSearchTier, index: Int, id: String)] = []
        for game in games {
            if let tier = tier(for: game, query: q, scratch: &scratch) {
                scored.append((tier, game.catalogIndex, game.id))
            }
        }
        scored.sort {
            if $0.tier != $1.tier { return $0.tier < $1.tier }
            return $0.index < $1.index
        }
        return scored.map { GameSearchHit(id: $0.id, tier: $0.tier) }
    }

    /// Ranked identifiers, best first.
    public func rankedIDs(_ query: String) -> [String] {
        search(query).map(\.id)
    }

    private struct Query {
        var text: [UInt8]
        var compact: [UInt8]
        var tokens: [[UInt8]]
        var tokenLengths: [Int]
    }

    private struct EditScratch {
        var previous: [Int] = []
        var current: [Int] = []
    }

    private func tier(for game: IndexedSearchGame, query q: Query, scratch: inout EditScratch) -> GameSearchTier? {
        let name = game.fields[0]
        if name.text == q.text || name.compact == q.compact { return .exactName }
        if hasPrefix(name.text, q.text) || hasPrefix(name.compact, q.compact) { return .namePrefix }
        if allTokensMatch(q.tokens, in: name.tokens, substring: false, prefixOnly: true) { return .nameWordPrefix }
        if contains(name.text, q.text) || contains(name.compact, q.compact)
            || allTokensMatch(q.tokens, in: name.tokens, substring: true, prefixOnly: false) {
            return .nameSubstring
        }

        for field in game.fields where field.kind == .alternateName {
            let tokens = field.tokens
            if contains(field.text, q.text) || contains(field.compact, q.compact)
                || allTokensMatch(q.tokens, in: tokens, substring: false, prefixOnly: true)
                || allTokensMatch(q.tokens, in: tokens, substring: true, prefixOnly: false) {
                return .alternateName
            }
        }

        for field in game.fields where field.kind == .category {
            let tokens = field.tokens
            if contains(field.text, q.text) || contains(field.compact, q.compact)
                || allTokensMatch(q.tokens, in: tokens, substring: false, prefixOnly: true) {
                return .category
            }
        }

        // Gentle typo tolerance on the displayed name and each alternate name, one field at a time.
        var matched = false
        for field in game.fields where field.kind != .category {
            if typoMatches(q, field, scratch: &scratch) {
                matched = true
                break
            }
        }
        return matched ? .nameTypo : nil
    }

    /// Every query token matches some word of the field (by prefix, or by substring when `substring`).
    private func allTokensMatch(_ queryTokens: [[UInt8]], in words: [[UInt8]], substring: Bool, prefixOnly: Bool) -> Bool {
        guard !queryTokens.isEmpty, !words.isEmpty else { return false }
        for token in queryTokens {
            var found = false
            for word in words {
                if substring ? contains(word, token) : hasPrefix(word, token) {
                    found = true
                    break
                }
            }
            if !found { return false }
        }
        return true
    }

    /// True when every query token is within the allowed edit distance of some word in this one field.
    private func typoMatches(_ q: Query, _ field: IndexedSearchField, scratch: inout EditScratch) -> Bool {
        let words = field.tokens
        let lengths = field.tokenLengths
        guard !words.isEmpty else { return false }
        for tokenIndex in q.tokens.indices {
            let token = q.tokens[tokenIndex]
            let tokenLength = q.tokenLengths[tokenIndex]
            let allowed = tokenLength >= 7 ? 2 : (tokenLength >= 4 ? 1 : 0)
            var found = false
            for wordIndex in words.indices {
                let word = words[wordIndex]
                if hasPrefix(word, token) { found = true; break }
                guard allowed > 0 else { continue }
                if editDistance(token, word, limit: allowed, scratch: &scratch) <= allowed { found = true; break }
                if lengths[wordIndex] > tokenLength {
                    let leading = prefixCharacters(word, count: tokenLength)
                    if editDistance(token, leading, limit: allowed, scratch: &scratch) <= allowed { found = true; break }
                }
            }
            if !found { return false }
        }
        return true
    }

    // MARK: - Byte helpers

    private func hasPrefix(_ a: [UInt8], _ p: [UInt8]) -> Bool {
        guard a.count >= p.count else { return false }
        for i in p.indices where a[i] != p[i] { return false }
        return true
    }

    private func contains(_ a: [UInt8], _ p: [UInt8]) -> Bool {
        if p.isEmpty { return true }
        guard a.count >= p.count else { return false }
        let first = p[0]
        let last = a.count - p.count
        var i = 0
        while i <= last {
            if a[i] == first {
                var k = 1
                while k < p.count && a[i + k] == p[k] { k += 1 }
                if k == p.count { return true }
            }
            i += 1
        }
        return false
    }

    /// The first `count` Characters of a UTF-8 word, matching `String.prefix(count)`.
    private func prefixCharacters(_ word: [UInt8], count: Int) -> [UInt8] {
        if word.allSatisfy({ $0 < 0x80 }) { return Array(word.prefix(count)) }
        let string = String(decoding: word, as: UTF8.self)
        return Array(String(string.prefix(count)).utf8)
    }

    /// Levenshtein distance over Characters (grapheme clusters), like `GameSearchEngine.editDistance`.
    private func editDistance(_ a: [UInt8], _ b: [UInt8], limit: Int, scratch: inout EditScratch) -> Int {
        if a.allSatisfy({ $0 < 0x80 }) && b.allSatisfy({ $0 < 0x80 }) {
            return Self.levenshtein(a, b, limit: limit, scratch: &scratch)
        }
        let lhs = String(decoding: a, as: UTF8.self).map { Array(String($0).utf8) }
        let rhs = String(decoding: b, as: UTF8.self).map { Array(String($0).utf8) }
        return Self.levenshtein(lhs, rhs, limit: limit, scratch: &scratch)
    }

    private static func levenshtein<T: Equatable>(_ lhs: [T], _ rhs: [T], limit: Int, scratch: inout EditScratch) -> Int {
        if abs(lhs.count - rhs.count) > limit { return limit + 1 }
        if lhs.isEmpty { return rhs.count }
        if rhs.isEmpty { return lhs.count }
        if scratch.previous.count < rhs.count + 1 {
            scratch.previous = [Int](repeating: 0, count: rhs.count + 1)
            scratch.current = [Int](repeating: 0, count: rhs.count + 1)
        }
        for j in 0...rhs.count { scratch.previous[j] = j }
        for i in 1...lhs.count {
            scratch.current[0] = i
            var rowMinimum = i
            for j in 1...rhs.count {
                let cost = lhs[i - 1] == rhs[j - 1] ? 0 : 1
                scratch.current[j] = min(scratch.previous[j] + 1, scratch.current[j - 1] + 1, scratch.previous[j - 1] + cost)
                rowMinimum = min(rowMinimum, scratch.current[j])
            }
            if rowMinimum > limit { return limit + 1 }
            swap(&scratch.previous, &scratch.current)
        }
        return scratch.previous[rhs.count]
    }
}

// MARK: - Caches

private final class CatalogIndexCache: @unchecked Sendable {
    static let shared = CatalogIndexCache()
    private let lock = NSLock()
    private var storage: [CatalogLanguage: GameSearchIndex] = [:]

    func index(for language: CatalogLanguage) -> GameSearchIndex {
        lock.lock()
        defer { lock.unlock() }
        if let cached = storage[language] { return cached }
        let entries = GameCatalog.allMetadata.map { GameSearchEntry.catalog($0, language: language) }
        let built = GameSearchIndex(entries: entries, locale: language.locale)
        storage[language] = built
        return built
    }
}

private final class EntryIndexCache: @unchecked Sendable {
    static let shared = EntryIndexCache()
    private let lock = NSLock()
    private var storage: [[GameSearchEntry]: GameSearchIndex] = [:]
    private var locales: [[GameSearchEntry]: String] = [:]

    func index(for entries: [GameSearchEntry], locale: Locale) -> GameSearchIndex {
        lock.lock()
        defer { lock.unlock() }
        if let cached = storage[entries], locales[entries] == locale.identifier { return cached }
        let built = GameSearchIndex(entries: entries, locale: locale)
        if storage.count >= 8 {
            storage.removeAll()
            locales.removeAll()
        }
        storage[entries] = built
        locales[entries] = locale.identifier
        return built
    }
}
