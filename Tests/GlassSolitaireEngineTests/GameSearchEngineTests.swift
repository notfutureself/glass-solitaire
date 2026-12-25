import Foundation
import Testing
@testable import GlassSolitaireEngine

private func entries(_ language: CatalogLanguage) -> [GameSearchEntry] {
    GameCatalog.allMetadata.map { GameSearchEntry.catalog($0, language: language) }
}

private func ranked(_ query: String, _ language: CatalogLanguage = .ptBR) -> [String] {
    GameSearchEngine.rankedIDs(query, in: entries(language), locale: language.locale)
}

private func name(_ id: String, _ language: CatalogLanguage = .ptBR) -> String {
    StringCatalog.text("game.\(id).name", language)
}

@Suite struct GameSearchEngineTests {
    @Test func alternaWithoutAccentPutsAlternanciaFirst() {
        #expect(name("alternation") == "Alternância")
        let results = ranked("alterna")
        #expect(results.first == "alternation", "got \(results.prefix(6).map { name($0) })")
        // The old blob search returned these because their rules say "alternando cores".
        for unrelated in ["klondike", "freecell", "yukon"] {
            #expect(!results.contains(unrelated), "\(unrelated) should not match alterna")
        }
    }

    @Test func alternanciaWithAccentStillFindsIt() {
        #expect(ranked("alternân").first == "alternation")
        #expect(ranked("Alternância").first == "alternation")
        #expect(ranked("alternancia").first == "alternation")
        #expect(ranked("ALTERNANCIA").first == "alternation")
    }

    @Test(arguments: [
        ("paciencia", "paciência"),
        ("duzia", "dúzia"),
        ("ladroes", "ladrões"),
        ("piramide", "pirâmide"),
        ("acordeao", "acordeão"),
        ("escorpiao", "escorpião"),
    ])
    func diacriticsAreIgnored(query: String, expectedFragment: String) {
        let results = ranked(query)
        #expect(!results.isEmpty, "\(query) found nothing")
        let folded = expectedFragment.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
        let top = name(results[0]).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
        #expect(top.contains(folded), "\(query) -> \(name(results[0]))")
    }

    @Test func fortyThievesByNameWithoutAccents() {
        #expect(ranked("quarenta ladroes").first == "forty-thieves")
        #expect(ranked("ladroes").contains("forty-thieves"))
    }

    @Test func multiWordQueries() {
        let klondike3 = ranked("klondike 3")
        #expect(klondike3.first == "klondike-draw3", "got \(klondike3.prefix(5).map { name($0) })")
        let fan = ranked("ventilador teto")
        #expect(fan.first == "ceiling-fan", "got \(fan.prefix(5).map { name($0) })")
        #expect(ranked("teto").first == "ceiling-fan")
        #expect(ranked("ventilador de teto").first == "ceiling-fan")
    }

    @Test func crossLanguageLookup() {
        // English names while the interface is pt-BR.
        #expect(ranked("bakers", .ptBR).contains("bakers-dozen"))
        #expect(ranked("baker's", .ptBR).contains("bakers-dozen"))
        #expect(name(ranked("spider", .ptBR)[0]).localizedCaseInsensitiveContains("spider"))
        #expect(ranked("ceiling fan", .ptBR).first == "ceiling-fan")
        #expect(ranked("alternation", .ptBR).first == "alternation")
        // Portuguese names while the interface is English.
        #expect(ranked("alternancia", .en).first == "alternation")
        #expect(ranked("alterna", .en).first == "alternation")
        #expect(ranked("duzia", .en).contains("bakers-dozen"))
        #expect(ranked("ventilador", .en).first == "ceiling-fan")
    }

    @Test func typoTolerance() {
        let a = ranked("alternacia")
        #expect(a.first == "alternation", "got \(a.prefix(5).map { name($0) })")
        let k = ranked("klondke")
        #expect(!k.isEmpty)
        #expect(name(k[0]).lowercased().contains("klondike"), "got \(k.prefix(5).map { name($0) })")
        #expect(k.contains("klondike"))
        #expect(ranked("freecel").contains("freecell"))
    }

    @Test func emptyQueryKeepsCatalogOrder() {
        let all = GameCatalog.allMetadata.map(\.id)
        #expect(ranked("") == all)
        #expect(ranked("   ") == all)
        #expect(ranked("", .en) == all)
    }

    @Test func rulesProseNeverOutranksNames() {
        // Every result for a name query must match by name, alternate name or category, never by rules.
        for query in ["alterna", "rei", "cores", "monte"] {
            for hit in GameSearchEngine.search(query, in: entries(.ptBR)) {
                #expect(hit.tier <= .nameTypo)
            }
        }
        // "cores" only appears in rules prose, so it should not list games.
        #expect(!ranked("alternando").contains("klondike"))
    }

    @Test func normalizationAndTokens() {
        let locale = Locale(identifier: "pt_BR")
        #expect(GameSearchEngine.normalize("  Alternância (Comprar 3) ", locale: locale) == "alternancia comprar 3")
        #expect(GameSearchEngine.normalize("Baker's Dozen", locale: locale) == "bakers dozen")
        #expect(GameSearchEngine.tokens("klondike paciencia comprar 3") == ["klondike", "paciencia", "comprar", "3"])
        #expect(GameSearchEngine.editDistance("klondke", "klondike", limit: 2) == 1)
        #expect(GameSearchEngine.editDistance("alternacia", "alternancia", limit: 2) == 1)
    }
}
