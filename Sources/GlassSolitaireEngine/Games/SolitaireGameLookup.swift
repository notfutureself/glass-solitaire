import Foundation

/// Finds catalog games by a spoken or typed name, in English or Brazilian Portuguese.
///
/// App Intents entity queries and Spotlight both use this, so "Paciência Russa",
/// "russian solitaire", "aranha" and "celula livre" resolve the same way the sidebar search does.
public enum SolitaireGameLookup {
    /// Words people put before a game name when they ask to play it.
    static let leadingVerbs: Set<String> = [
        "play", "open", "start", "launch", "load",
        "jogar", "jogue", "joga", "abrir", "abra", "abre", "comecar", "comece", "iniciar", "inicie",
    ]

    static func entries(language: CatalogLanguage) -> [GameSearchEntry] {
        GameCatalog.allMetadata.map { GameSearchEntry.catalog($0, language: language) }
    }

    /// Removes a leading "play" / "jogar" and similar words, keeping the name itself.
    public static func cleanedQuery(_ query: String) -> String {
        let locale = Locale(identifier: "pt_BR")
        var words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        while let first = words.first {
            let normalized = GameSearchEngine.normalize(first, locale: locale)
            if leadingVerbs.contains(normalized) {
                words.removeFirst()
                continue
            }
            break
        }
        // Drop a trailing "in Glass Solitaire" / "no Glass Solitaire".
        let joined = words.joined(separator: " ")
        let normalizedJoined = GameSearchEngine.normalize(joined, locale: locale)
        for suffix in ["in glass solitaire", "no glass solitaire", "em glass solitaire"] where normalizedJoined.hasSuffix(suffix) {
            let kept = normalizedJoined.dropLast(suffix.count).trimmingCharacters(in: .whitespaces)
            return kept
        }
        return joined
    }

    /// Game identifiers matching `query`, best first. Empty when nothing matches.
    public static func rankedIDs(matching query: String, language: CatalogLanguage = .ptBR) -> [String] {
        let cleaned = cleanedQuery(query)
        guard !GameSearchEngine.normalize(cleaned, locale: Locale(identifier: "pt_BR")).isEmpty else { return [] }
        // Search once per interface language and merge, so an exact English title ("Klondike")
        // is not outranked by a pt-BR title that merely starts with the word ("Klondike Cassino").
        var ranked = GameSearchEngine.rankedIDs(cleaned, in: entries(language: language))
        for other in CatalogLanguage.allCases where other != language {
            for id in GameSearchEngine.rankedIDs(cleaned, in: entries(language: other)) where !ranked.contains(id) {
                ranked.append(id)
            }
        }
        ranked = promoteExactNames(ranked, query: cleaned)
        // A bare family word such as "spider" should reach the classic Spider games before
        // variants whose title merely contains the word (Russian Spider, Spiderette).
        let normalized = GameSearchEngine.normalize(cleaned, locale: Locale(identifier: "pt_BR"))
        if let preferred = familyPreference[normalized] {
            ranked.removeAll { preferred.contains($0) }
            ranked.insert(contentsOf: preferred, at: 0)
        }
        return ranked
    }

    /// The single best game for `query`, or nil when nothing matches.
    public static func bestID(matching query: String, language: CatalogLanguage = .ptBR) -> String? {
        rankedIDs(matching: query, language: language).first
    }

    static let familyPreference: [String: [String]] = [
        "spider": ["spider-4", "spider-2", "spider-1"],
        "paciencia spider": ["spider-4", "spider-2", "spider-1"],
        "spider solitaire": ["spider-4", "spider-2", "spider-1"],
        "paciencia aranha": ["spider-4", "spider-2", "spider-1"],
        "aranha": ["spider-4", "spider-2", "spider-1"],
    ]

    /// Moves games whose English or pt-BR title, or alias, equals the query to the front.
    static func promoteExactNames(_ ranked: [String], query: String) -> [String] {
        let locale = Locale(identifier: "pt_BR")
        let normalized = GameSearchEngine.normalize(query, locale: locale)
        let exact = ranked.filter { id in
            searchableNames(for: id).contains { GameSearchEngine.normalize($0, locale: locale) == normalized }
        }
        guard !exact.isEmpty else { return ranked }
        return exact + ranked.filter { !exact.contains($0) }
    }

    /// Every name Spotlight should match for a game: English title, pt-BR title, identifier and aliases.
    public static func searchableNames(for id: String) -> [String] {
        guard let meta = GameCatalog.metadata(id: id) else { return [] }
        let entry = GameSearchEntry.catalog(meta, language: .en)
        var names = [entry.displayName]
        for name in entry.alternateNames where !names.contains(name) {
            names.append(name)
        }
        return names
    }
}
