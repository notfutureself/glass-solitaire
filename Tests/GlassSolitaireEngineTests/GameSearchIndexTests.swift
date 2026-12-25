import Foundation
import Testing
@testable import GlassSolitaireEngine

private func catalogEntries(_ language: CatalogLanguage) -> [GameSearchEntry] {
    GameCatalog.allMetadata.map { GameSearchEntry.catalog($0, language: language) }
}

@Suite struct GameSearchIndexTests {
    /// The pre-normalized index returns exactly the reference engine's hits, tiers included,
    /// for every prefix of every name, alias and category, plus partial words and typo queries.
    @Test(arguments: [CatalogLanguage.en, .ptBR])
    func indexMatchesReferenceEngine(language: CatalogLanguage) {
        let entries = catalogEntries(language)
        let index = GameSearchIndex(entries: entries, locale: language.locale)
        var queries: Set<String> = [
            "k", "kl", "cell", "paciencia", "klondyke", "zzqx", "a", "x", "paciencia do", "paciencia du",
            "klondike 3", "alternacia", "freecel", "bakers", "teto", "ventilador teto", "3", "rei", "!!", "  ",
        ]
        for entry in entries {
            for name in [entry.displayName] + entry.alternateNames + entry.categoryNames {
                let folded = GameSearchEngine.normalize(name, locale: language.locale)
                for length in 1...max(1, folded.count) {
                    queries.insert(String(folded.prefix(length)))
                }
                for word in folded.split(separator: " ") where word.count > 2 {
                    queries.insert(String(word.dropFirst()))
                    queries.insert(String(word.dropLast()))
                }
            }
        }
        var differences: [String] = []
        for query in queries {
            let reference = GameSearchEngine.referenceSearch(query, in: entries, locale: language.locale)
            let fast = index.search(query)
            if reference != fast { differences.append(query) }
            let viaAPI = GameSearchEngine.search(query, in: entries, locale: language.locale)
            if reference != viaAPI { differences.append("api:\(query)") }
        }
        #expect(queries.count > 3000)
        #expect(differences.isEmpty, "\(language): \(differences.count) differences, e.g. \(differences.prefix(5))")
    }

    @Test(arguments: [
        ("aranha", "spider-4"),
        ("Aranha", "spider-1"),
        ("paciencia aranha", "spider-2"),
        ("paciencia", "klondike"),
        ("paciência clássica", "klondike"),
        ("40 ladroes", "forty-thieves"),
        ("napoleao em santa helena", "forty-thieves"),
        ("celula livre", "freecell"),
        ("Célula Livre", "freecell"),
        ("piramide", "pyramid"),
        ("tumba de tutancamon", "pyramid"),
        ("tres picos", "tripeaks"),
    ])
    func portugueseAliasesFindTheirGame(query: String, gameID: String) {
        for ui in CatalogLanguage.allCases {
            let hits = GameSearchIndex.catalog(language: ui).rankedIDs(query)
            #expect(hits.contains(gameID), "\(query) did not find \(gameID) in \(ui)")
        }
    }

    @Test(arguments: [
        ("patience", "klondike"),
        ("classic solitaire", "klondike"),
        ("40 thieves", "forty-thieves"),
        ("napoleon at st helena", "forty-thieves"),
        ("Napoleon at St. Helena", "forty-thieves"),
        ("free cell", "freecell"),
        ("three peaks", "tripeaks"),
        ("tut's tomb", "pyramid"),
        ("8 off", "eight-off"),
        ("idiot's delight", "aces-up"),
        ("broken intervals", "calculation"),
        ("idle year", "accordion"),
        ("gaps", "montana"),
    ])
    func englishAliasesFindTheirGame(query: String, gameID: String) {
        for ui in CatalogLanguage.allCases {
            let hits = GameSearchIndex.catalog(language: ui).rankedIDs(query)
            #expect(hits.contains(gameID), "\(query) did not find \(gameID) in \(ui)")
        }
    }

    @Test func spiderFamilyAliasesIncludeEverySuitCount() {
        let hits = GameSearchIndex.catalog(language: .ptBR).rankedIDs("aranha")
        for id in ["spider-1", "spider-2", "spider-4"] {
            #expect(hits.contains(id))
        }
    }

    @Test func demonStaysItsOwnGame() {
        // The catalog has a separate "Demon" game, so "demon" must lead to it, not to Canfield.
        #expect(GameSearchIndex.catalog(language: .en).rankedIDs("demon").first == "demon")
    }

    @Test func aliasesAreRealCatalogGames() {
        let ids = Set(GameCatalog.allMetadata.map(\.id))
        for id in GameSearchAliases.byGameID.keys {
            #expect(ids.contains(id), "alias list names unknown game \(id)")
        }
    }

    @Test func displayedNameMatchesStillOutrankAliases() {
        // "Paciência" is an alias of Klondike, but games whose own title starts with it stay ahead.
        let hits = GameSearchEngine.search("paciencia", in: catalogEntries(.ptBR), locale: CatalogLanguage.ptBR.locale)
        if let aliasHit = hits.first(where: { $0.id == "klondike" }) {
            let better = hits.prefix { $0.id != "klondike" }
            #expect(better.allSatisfy { $0.tier <= aliasHit.tier })
        }
    }

    @Test func queriesAreFast() {
        for language in CatalogLanguage.allCases {
            let index = GameSearchIndex.catalog(language: language)
            let queries = ["k", "a", "cell", "paciencia", "aranha", "klondyke", "zzqx", "40 ladroes"]
            for query in queries { _ = index.search(query) }
            var best = Double.infinity
            let rounds = 20
            for _ in 0..<rounds {
                let start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
                for query in queries { _ = index.search(query) }
                let elapsed = Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start) / 1e6 / Double(queries.count)
                best = min(best, elapsed)
            }
            // Release builds measure 0.03 to 0.1 ms; Debug builds are much slower, so the bound is loose.
            #expect(best < 25, "\(language): \(best) ms per query")
        }
    }
}
