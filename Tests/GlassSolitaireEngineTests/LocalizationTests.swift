import Foundation
import Testing
@testable import GlassSolitaireEngine

@Test func theVisibleNameIsGlassSolitaireInBothLanguages() {
    #expect(StringCatalog.table(.en)["app.title"] == "Glass Solitaire")
    #expect(StringCatalog.table(.ptBR)["app.title"] == "Glass Solitaire")
    #expect(StringCatalog.table(.en)["about.menu"] == "About Glass Solitaire")
    #expect(StringCatalog.table(.ptBR)["about.menu"] == "Sobre o Glass Solitaire")
    #expect(StringCatalog.table(.en)["solver.asHint"] == "Use Solver as Hint")
    #expect(StringCatalog.table(.ptBR)["solver.asHint"] == "Usar o solucionador como dica")
    #expect(StringCatalog.table(.en)["solver.mine"] == "Keep Mining")
    #expect(StringCatalog.table(.ptBR)["solver.mine"] == "Deixar minerando")
    #expect(StringCatalog.table(.en)["about.cards"]?.contains("Byron Knoll") == true)
    #expect(StringCatalog.table(.en)["about.sounds"]?.contains("Kenney") == true)
    #expect(StringCatalog.table(.ptBR)["about.sounds"]?.contains("Kenney") == true)
    #expect(StringCatalog.table(.en)["about.ai"]?.contains("Gael (Grok Bot)") == true)
    #expect(StringCatalog.table(.ptBR)["about.ai"]?.contains("Gael (Grok Bot)") == true)
    #expect(StringCatalog.table(.en)["about.ai"] == "This native app was built with Gael (Grok Bot). A person reviewed the work before each change was published. The code can still contain mistakes.")
    #expect(StringCatalog.table(.ptBR)["about.ai"] == "Este aplicativo nativo foi construído com Gael (Grok Bot). Uma pessoa revisou o trabalho antes de cada mudança ser publicada. O código ainda pode conter erros.")
    #expect(GameStore.folderName == "Glass Solitaire")
}

@Test func englishAndPortugueseHaveTheSameKeysAndNoEmptyStrings() {
    let english = StringCatalog.table(.en)
    let portuguese = StringCatalog.table(.ptBR)
    #expect(Set(english.keys) == Set(portuguese.keys))
    #expect(!english.isEmpty)
    let interfaceKeys = InterfaceCopy.lines.map(\.key)
    #expect(Set(interfaceKeys).count == interfaceKeys.count)
    for key in english.keys {
        let en = english[key] ?? ""
        let pt = portuguese[key] ?? ""
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!pt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}

@Test func everyGameCategoryAndDifficultyIsTranslated() {
    var categories: Set<String> = []
    for meta in GameCatalog.allMetadata {
        let name = "game.\(meta.id).name"
        let rules = "game.\(meta.id).rules"
        #expect(StringCatalog.table(.en)[name] == meta.name)
        #expect(StringCatalog.table(.en)[rules] == meta.rulesSummary)
        #expect(!(StringCatalog.table(.ptBR)[name] ?? "").isEmpty)
        #expect(!(StringCatalog.table(.ptBR)[rules] ?? "").isEmpty)
        let category = StringCatalog.categoryKey(for: meta.category)
        #expect(StringCatalog.table(.en)[category] == meta.category)
        #expect(!(StringCatalog.table(.ptBR)[category] ?? "").isEmpty)
        categories.insert(meta.category)
    }
    #expect(categories.count >= 8)
    #expect(StringCatalog.table(.ptBR)["game.klondike.name"] == "Paciência Klondike")
    #expect(StringCatalog.table(.ptBR)["category.klondike"] == "estilo Klondike")
    #expect(StringCatalog.table(.ptBR)["difficulty.veryHard"] == "Muito difícil")
    for difficulty in Difficulty.allCases {
        #expect(StringCatalog.table(.en)[difficulty.localizationKey] == difficulty.label)
        #expect(!(StringCatalog.table(.ptBR)[difficulty.localizationKey] ?? "").isEmpty)
    }
}

@Test func cardNamesSuitsAndHintsFollowTheLanguage() throws {
    let ace = Card(id: 1, suit: .spades, rank: .ace, faceUp: true)
    #expect(ace.named(.en) == "Ace of Spades")
    #expect(ace.named(.ptBR) == "Ás de Espadas")
    #expect(PileTitle.localized("Column 3", language: .ptBR) == "Coluna 3")
    #expect(PileTitle.localized("Foundation Hearts", language: .ptBR) == "Fundação de Copas")
    #expect(PileTitle.localized("Free Cell 2", language: .en) == "Free Cell 2")

    let game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
    let move = game.hint() ?? Move(action: .stockDeal, label: "Deal from the stock")
    let english = MovePhrases.describe(move, state: game.state, language: .en)
    let portuguese = MovePhrases.describe(move, state: game.state, language: .ptBR)
    #expect(!english.isEmpty)
    #expect(!portuguese.isEmpty)
    #expect(english != portuguese)
    #expect(!portuguese.contains("Move "))
}

@Test func systemLanguagePicksEnglishOrBrazilianPortugueseOnly() {
    #expect(AppLanguage.system.resolved(preferredLanguages: ["pt-BR"]) == .ptBR)
    #expect(AppLanguage.system.resolved(preferredLanguages: ["pt-PT", "en-US"]) == .ptBR)
    #expect(AppLanguage.system.resolved(preferredLanguages: ["en-GB"]) == .en)
    #expect(AppLanguage.system.resolved(preferredLanguages: ["fr-FR", "pt-BR"]) == .ptBR)
    #expect(AppLanguage.system.resolved(preferredLanguages: ["de-DE"]) == .en)
    #expect(AppLanguage.en.resolved(preferredLanguages: ["pt-BR"]) == .en)
    #expect(AppLanguage.ptBR.resolved(preferredLanguages: ["en"]) == .ptBR)
    #expect(CatalogLanguage.allCases.count == 2)
}

@Test func profileStoresLanguageAndStillReadsOlderFiles() throws {
    let older = #"{"stats":{},"favorites":["golf"],"dealNumbers":{"golf":4}}"#
    let profile = try JSONDecoder().decode(PlayerProfile.self, from: Data(older.utf8))
    #expect(profile.language == .system)
    #expect(profile.isFavorite("golf"))
    #expect(profile.dealNumber(for: "golf") == 4)

    var chosen = profile
    chosen.language = .ptBR
    let data = try JSONEncoder().encode(chosen)
    let again = try JSONDecoder().decode(PlayerProfile.self, from: data)
    #expect(again == chosen)
    #expect(String(decoding: data, as: UTF8.self).contains("pt-BR"))

    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-native-lang-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = GameStore(directory: directory)
    let written = try store.saveProfile(chosen)
    let loaded = try store.loadProfile()
    #expect(loaded == written)
    #expect(loaded.language == chosen.language)
    #expect(loaded.hasSameContent(as: chosen))
}

@Test func multiCardHintsNameTheFirstCardOfTheGroup() throws {
    // Yukon-style column: the 6 of clubs sits under the 9 of hearts, and two cards move onto the 7 of diamonds.
    let source = Pile(id: 0, kind: .tableau, cards: [
        Card(id: 1, suit: .spades, rank: .king, faceUp: true),
        Card(id: 2, suit: .clubs, rank: .six, faceUp: true),
        Card(id: 3, suit: .hearts, rank: .nine, faceUp: true)
    ], label: "Column 1")
    let target = Pile(id: 1, kind: .tableau, cards: [
        Card(id: 4, suit: .diamonds, rank: .seven, faceUp: true)
    ], label: "Column 2")
    let empty = Pile(id: 2, kind: .tableau, cards: [], label: "Column 3")
    let state = GameState(piles: [source, target, empty])
    let onto = Move(action: .transfer(from: 0, to: 1, count: 2), label: "Move 2 cards")
    #expect(MovePhrases.describe(onto, state: state, language: .en) == "Move 6 of Clubs (2 cards) onto 7 of Diamonds")
    #expect(MovePhrases.describe(onto, state: state, language: .ptBR) == "Mover 6 de Paus (2 cartas) sobre 7 de Ouros")
    let toEmpty = Move(action: .transfer(from: 0, to: 2, count: 2), label: "Move 2 cards")
    #expect(MovePhrases.describe(toEmpty, state: state, language: .en) == "Move 6 of Clubs (2 cards) to Column 3")
    #expect(MovePhrases.describe(toEmpty, state: state, language: .ptBR) == "Mover 6 de Paus (2 cartas) para Coluna 3")
}

@Test func bundleLocalizationPicksTheAppsLanguage() {
    #expect(CatalogLanguage.forBundle(["pt-BR"], fallback: ["en-US"]) == .ptBR)
    #expect(CatalogLanguage.forBundle(["pt-BR", "en"], fallback: ["en-US"]) == .ptBR)
    #expect(CatalogLanguage.forBundle(["en"], fallback: ["pt-BR"]) == .en)
    #expect(CatalogLanguage.forBundle(["en-US"], fallback: ["pt-BR"]) == .en)
    #expect(CatalogLanguage.forBundle([], fallback: ["pt-BR", "en"]) == .ptBR)
    #expect(CatalogLanguage.forBundle([], fallback: ["fr-FR"]) == .en)
    #expect(CatalogLanguage.forBundle([], fallback: []) == .en)
}
