import Foundation
import Testing
@testable import GlassSolitaireEngine

private func multilingualEntries(_ language: CatalogLanguage) -> [GameSearchEntry] {
    GameCatalog.allMetadata.map { GameSearchEntry.catalog($0, language: language) }
}

private func multilingualRanked(_ query: String, ui language: CatalogLanguage) -> [String] {
    GameSearchEngine.rankedIDs(query, in: multilingualEntries(language), locale: language.locale)
}

@Suite struct MultilingualGameSearchTests {
    @Test func englishNamesFindGamesWhileTheInterfaceIsPortuguese() {
        #expect(multilingualRanked("Forty Thieves", ui: .ptBR).first == "forty-thieves")
        #expect(multilingualRanked("Eight Off", ui: .ptBR).first == "eight-off")
        #expect(multilingualRanked("Aces Up", ui: .ptBR).first == "aces-up")
        #expect(multilingualRanked("La Belle Lucie", ui: .ptBR).first == "la-belle-lucie")
        #expect(multilingualRanked("Rank and File", ui: .ptBR).first == "rank-and-file")
    }

    @Test func portugueseNamesFindGamesWhileTheInterfaceIsEnglish() {
        #expect(multilingualRanked("Quarenta Ladrões", ui: .en).first == "forty-thieves")
        #expect(multilingualRanked("quarenta ladroes", ui: .en).first == "forty-thieves")
        #expect(multilingualRanked("Oito Fora", ui: .en).first == "eight-off")
        #expect(multilingualRanked("Ases Solitários", ui: .en).first == "aces-up")
        #expect(multilingualRanked("numerica", ui: .en).contains("numerica"))
        #expect(multilingualRanked("Numérica", ui: .ptBR).first == "numerica")
        // "Super Jardim das Flores" contains the same words and ties in the alternate-name tier,
        // where catalog order decides, so only require that Flower Garden is found.
        #expect(multilingualRanked("Jardim das Flores", ui: .en).contains("flower-garden"))
    }

    @Test func everyGameIsFoundByItsNameInEverySupportedLanguageFromEveryInterfaceLanguage() {
        #expect(CatalogLanguage.allCases.count >= 2)
        for ui in CatalogLanguage.allCases {
            for meta in GameCatalog.allMetadata {
                let entry = GameSearchEntry.catalog(meta, language: ui)
                let searchable = [entry.displayName] + entry.alternateNames
                for named in CatalogLanguage.allCases {
                    let name = StringCatalog.text("game.\(meta.id).name", named)
                    #expect(searchable.contains(name), "\(meta.id): \(named) name missing from search entry in \(ui)")
                    let hits = multilingualRanked(name, ui: ui)
                    #expect(hits.contains(meta.id), "\(meta.id) not found by \(named) name \"\(name)\" in \(ui) UI")
                    let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
                        .uppercased()
                    #expect(multilingualRanked(folded, ui: ui).contains(meta.id),
                            "\(meta.id) not found by folded \(named) name \"\(folded)\" in \(ui) UI")
                }
                #expect(multilingualRanked(meta.name, ui: ui).contains(meta.id),
                        "\(meta.id) not found by English catalog name in \(ui) UI")
            }
        }
    }

    @Test func categoriesAreSearchableInEverySupportedLanguage() {
        for ui in CatalogLanguage.allCases {
            for meta in GameCatalog.allMetadata {
                let entry = GameSearchEntry.catalog(meta, language: ui)
                for language in CatalogLanguage.allCases {
                    let category = StringCatalog.text(StringCatalog.categoryKey(for: meta.category), language)
                    #expect(entry.categoryNames.contains(category), "\(meta.id): category \(category) missing in \(ui)")
                }
            }
        }
    }
}
