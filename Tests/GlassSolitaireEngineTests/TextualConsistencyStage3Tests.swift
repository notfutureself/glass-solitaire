import Foundation
import Testing
@testable import GlassSolitaireEngine

@Test func everyPileLabelInTheCatalogIsLocalizedInPortuguese() {
    var checked = 0
    for meta in GameCatalog.allMetadata {
        guard let game = GameCatalog.make(id: meta.id, dealNumber: 1) else {
            Issue.record("missing game \(meta.id)")
            continue
        }
        for pile in game.state.piles {
            let raw = pile.label
            guard !raw.isEmpty else { continue }
            checked += 1
            let pt = PileTitle.localized(raw, language: .ptBR)
            let en = PileTitle.localized(raw, language: .en)
            #expect(en == raw, "\(meta.id): English pile name changed: \(raw) -> \(en)")
            #expect(MoveHistory.pileName(pile, language: .ptBR) == pt, "\(meta.id): history and hints disagree on \(raw)")
            let englishOnly = ["Pile ", "Place ", "Cell ", "Card ", "Row ", "Reserve ", "Clock ", "Column ", "Free Cell ", "Foundation", "Redeal", "Aces", "Kings", "Sultan", "Stock", "Waste", "Discard"]
            if englishOnly.contains(where: { raw == $0 || raw.hasPrefix($0) }) {
                #expect(pt != raw, "\(meta.id): pt-BR pile name stayed in English: \(raw)")
            }
        }
    }
    #expect(checked > 200)
    #expect(PileTitle.localized("Pile 1", language: .ptBR) == "Pilha 1")
    #expect(PileTitle.localized("Kings", language: .ptBR) == "Reis")
    #expect(PileTitle.localized("Sultan", language: .ptBR) == "Sultão")
    #expect(PileTitle.localized("Clock 3", language: .ptBR) == "Relógio 3")
    #expect(PileTitle.localized("Reserve 2", language: .ptBR) == "Reserva 2")
}

@Test func portugueseRulesUseRedistributionForRedealsAndAgreeInNumber() {
    var redealMentions = 0
    for meta in GameCatalog.allMetadata {
        let pt = StringCatalog.text("game.\(meta.id).rules", .ptBR)
        let en = StringCatalog.text("game.\(meta.id).rules", .en)
        #expect(!pt.isEmpty && pt != "game.\(meta.id).rules", "missing pt-BR rules for \(meta.id)")
        #expect(!pt.localizedCaseInsensitiveContains("nova distribuição"), "\(meta.id): redeal still called nova distribuição: \(pt)")
        #expect(!pt.localizedCaseInsensitiveContains("novas distribuições"), "\(meta.id): redeal still called novas distribuições: \(pt)")
        #expect(pt.range(of: #"cartas virada[^s]"#, options: .regularExpression) == nil, "\(meta.id): plural cards with singular virada: \(pt)")
        #expect(!pt.contains("e um com uma só carta"), "\(meta.id): gender agreement: \(pt)")
        #expect(!pt.localizedCaseInsensitiveContains("tableau"), "\(meta.id): English tableau in pt-BR rules")
        if en.localizedCaseInsensitiveContains("redeal") {
            redealMentions += 1
        }
    }
    #expect(redealMentions > 20)
    #expect(StringCatalog.text("stats.played", .ptBR) == "Partidas")
    #expect(StringCatalog.text("stats.played", .en) == "Played")
    #expect(StringCatalog.text("toolbar.newDeal", .ptBR) == "Nova distribuição")
}

@Test func approvedBrandPresetAndCollectionNamesStayExact() {
    for language in CatalogLanguage.allCases {
        #expect(StringCatalog.text("app.title", language) == "Glass Solitaire")
        #expect(StringCatalog.text("felt.itanhaem", language) == "Itanhaém")
        #expect(StringCatalog.text("settings.friscoGlow.goldenGate", language) == "Golden Gate")
        #expect(StringCatalog.text("settings.friscoGlow.theBay", language) == "The Bay")
        #expect(StringCatalog.text("settings.friscoGlow.fogCity", language) == "Fog City")
    }
    #expect(StringCatalog.text("settings.friscoGlow.custom", .en) == "Custom")
    #expect(StringCatalog.text("settings.friscoGlow.custom", .ptBR) == "Personalizada")
    #expect(StringCatalog.text("settings.friscoClassic", .en).hasPrefix("Frisco"))
    #expect(StringCatalog.text("settings.friscoClassic", .ptBR).hasPrefix("Frisco"))
}

@Test func interfaceAndHelpKeysExistInBothLanguagesWithMatchingPlaceholders() {
    let en = StringCatalog.table(.en)
    let pt = StringCatalog.table(.ptBR)
    #expect(Set(en.keys) == Set(pt.keys))
    let placeholder = try! NSRegularExpression(pattern: #"%(?:\d+\$)?[@dDuUxXfFs]"#)
    func marks(_ text: String) -> [String] {
        let ns = text as NSString
        return placeholder.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }.sorted()
    }
    for (key, english) in en {
        let portuguese = pt[key] ?? ""
        #expect(!english.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "empty en \(key)")
        #expect(!portuguese.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "empty pt \(key)")
        #expect(portuguese != key, "raw key leaked: \(key)")
        #expect(marks(english) == marks(portuguese), "placeholder mismatch \(key)")
    }
}
