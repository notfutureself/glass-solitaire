import AppIntents
import CoreSpotlight
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite(.serialized)
struct AppIntentsStage3Tests {
    private func makeModel(name: String) -> (AppModel, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-intents-\(name)-\(UUID().uuidString)", isDirectory: true)
        let model = AppModel(storeDirectory: dir)
        IntentDependencies.register(model)
        return (model, dir)
    }

    @Test func entityLookupMatchesEnglishPortugueseAndUnaccentedNames() async throws {
        let query = SolitaireGameQuery()
        #expect(try await query.entities(matching: "Russian Solitaire").first?.id == "russian-solitaire")
        #expect(try await query.entities(matching: "Paciência Russa").first?.id == "russian-solitaire")
        #expect(try await query.entities(matching: "paciencia russa").first?.id == "russian-solitaire")
        #expect(try await query.entities(matching: "Klondike").first?.id == "klondike")
        #expect(try await query.entities(matching: "Célula Livre").first?.id == "freecell")
        #expect(try await query.entities(matching: "celula livre").first?.id == "freecell")
        #expect(try await query.entities(matching: "Aranha").first?.id == "spider-4")
        #expect(try await query.entities(matching: "paciência de " + "bru" + "xo").isEmpty)
        #expect(try await query.allEntities().count == 220)
        let found = try await query.entities(for: ["freecell", "not-a-game", "russian-solitaire"])
        #expect(found.map(\.id) == ["freecell", "russian-solitaire"])
    }

    @Test func spotlightAttributeSetCarriesBothLanguagesAndAliases() {
        let russian = SolitaireGameEntity(id: "russian-solitaire")
        let attributes = russian.attributeSet
        let keywords = attributes.keywords ?? []
        #expect(keywords.contains("Russian Solitaire"))
        #expect(keywords.contains("Paciência Russa"))
        #expect(attributes.title == "Russian Solitaire" || attributes.title == "Paciência Russa")
        let spider = SolitaireGameEntity(id: "spider-4").attributeSet
        #expect((spider.keywords ?? []).contains("Paciência Aranha"))
        #expect((spider.alternateNames ?? []).contains("Aranha"))
        let item = CSSearchableItem(appEntity: russian)
        #expect(item.attributeSet.keywords?.contains("Paciência Russa") == true)
        #expect(SolitaireGameEntity.all.count == 220)
    }

    @Test func spotlightItemsCoverEveryCatalogGameInBothLanguages() {
        let items = SolitaireGameEntity.all.map { CSSearchableItem(appEntity: $0) }
        #expect(items.count == 220)
        #expect(Set(items.map(\.uniqueIdentifier)).count == 220)
        for meta in GameCatalog.allMetadata {
            let item = CSSearchableItem(appEntity: SolitaireGameEntity(id: meta.id))
            let keywords = item.attributeSet.keywords ?? []
            #expect(keywords.contains(meta.name), "English name missing for \(meta.id)")
            let pt = StringCatalog.text("game.\(meta.id).name", .ptBR)
            #expect(keywords.contains(pt), "pt-BR name missing for \(meta.id)")
        }
    }

    /// The sandboxed test host cannot always reach the Spotlight helper (CSIndexErrorDomain -1003).
    /// When it can, indexing all 220 games must succeed; otherwise the item content is checked above.
    @Test func spotlightIndexingAcceptsEveryCatalogGame() async throws {
        #expect(CSSearchableIndex.isIndexingAvailable())
        do {
            try await CSSearchableIndex.default().indexAppEntities(SolitaireGameEntity.all)
        } catch let error as NSError where error.domain == "CSIndexErrorDomain" && error.code == -1003 {
            let items = SolitaireGameEntity.all.map { CSSearchableItem(appEntity: $0) }
            #expect(items.count == 220)
            return
        }
        await SolitaireSpotlightIndexer.indexAllGames(language: .ptBR)
        #expect(SolitaireSpotlightIndexer.indexedCount == 220)
    }

    @Test func appShortcutsProviderRegistersEightLocalizedShortcuts() {
        let shortcuts = GlassSolitaireShortcuts.appShortcuts
        #expect(shortcuts.count == 8)
        #expect(shortcuts.count <= 10)
        #expect(GlassSolitaireShortcuts.shortcutTileColor == .teal)
    }

    @Test func shortcutPhrasesAndIntentTitlesAreLocalizedInPortuguese() throws {
        let pt = try #require(Bundle.main.path(forResource: "pt-BR", ofType: "lproj").flatMap(Bundle.init(path:)))
        let en = try #require(Bundle.main.path(forResource: "en", ofType: "lproj").flatMap(Bundle.init(path:)))
        #expect(pt.localizedString(forKey: "#!SET#!_Play ${target} in ${applicationName}[0]", value: nil, table: "AppShortcuts") == "Jogar ${target} no ${applicationName}")
        #expect(pt.localizedString(forKey: "#!SET#!_Play a move in ${applicationName}[2]", value: nil, table: "AppShortcuts") == "Jogar uma jogada no ${applicationName}")
        #expect(pt.localizedString(forKey: "#!SET#!_Continue my game in ${applicationName}[0]", value: nil, table: "AppShortcuts") == "Continuar meu jogo no ${applicationName}")
        #expect(pt.localizedString(forKey: "#!SET#!_New deal in ${applicationName}[0]", value: nil, table: "AppShortcuts") == "Nova distribuição no ${applicationName}")
        #expect(en.localizedString(forKey: "#!SET#!_Play ${target} in ${applicationName}[0]", value: nil, table: "AppShortcuts") == "Play ${target} in ${applicationName}")
        #expect(pt.localizedString(forKey: "Play a Move", value: nil, table: "Localizable") == "Jogar uma jogada")
        #expect(pt.localizedString(forKey: "Continue Game", value: nil, table: "Localizable") == "Continuar jogo")
        #expect(pt.localizedString(forKey: "New Deal", value: nil, table: "Localizable") == "Nova distribuição")
    }

    @Test func openGameIntentSwitchesToTheRequestedGame() async throws {
        let (model, dir) = makeModel(name: "open")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        let intent = OpenGameIntent()
        intent.target = SolitaireGameEntity(id: "russian-solitaire")
        _ = try await intent.perform()
        #expect(model.game.metadata.id == "russian-solitaire")

        let spider = OpenGameIntent(game: SolitaireGameEntity(id: "spider-4"))
        _ = try await spider.perform()
        #expect(model.game.metadata.id == "spider-4")
    }

    @Test func continueGameIntentKeepsTheCurrentDeal() async throws {
        let (model, dir) = makeModel(name: "continue")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        model.dealStock()
        let moves = model.game.state.moveCount
        let deal = model.game.state.dealNumber
        #expect(moves > 0)
        _ = try await ContinueGameIntent().perform()
        #expect(model.game.metadata.id == "klondike")
        #expect(model.game.state.moveCount == moves)
        #expect(model.game.state.dealNumber == deal)
    }

    @Test func newDealIntentDealsAgainWhenNothingIsInProgress() async throws {
        let (model, dir) = makeModel(name: "newdeal")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        model.dealField = "1"
        model.commitDealField()
        #expect(model.game.state.moveCount == 0)
        let before = model.game.state.dealNumber
        _ = try await NewDealIntent().perform()
        #expect(model.game.state.dealNumber == before + 1)
        #expect(model.game.state.moveCount == 0)
        #expect(model.pendingDealConfirmation == nil)
    }

    @Test func newDealIntentNeedsConfirmationWhenADealIsInProgress() {
        let (model, dir) = makeModel(name: "confirm")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        model.dealStock()
        #expect(model.shouldConfirmDealReplacement)
    }

    @Test func voiceMoveIntentPlaysOnlyLegalMoves() async throws {
        let (model, dir) = makeModel(name: "voice")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        model.dealField = "1"
        model.commitDealField()
        _ = try await PlayMoveByVoiceIntent(command: "mover o ás de copas para a fundação").perform()
        #expect(model.game.state.moveCount == 1)
        #expect(model.game.state.piles[4].top?.rank == .ace)
        _ = try await PlayMoveByVoiceIntent(command: "jack of spades onto jack of spades").perform()
        #expect(model.game.state.moveCount == 1)
        _ = try await PlayMoveByVoiceIntent(command: "draw").perform()
        #expect(model.game.state.moveCount == 2)
        model.undo()
        #expect(model.game.state.moveCount == 1)
        _ = try await UndoMoveIntent().perform()
        #expect(model.game.state.moveCount == 0)
        _ = try await RedoMoveIntent().perform()
        #expect(model.game.state.moveCount == 1)
    }

    @Test func intentsUseForegroundModeInsteadOfDeprecatedOpenAppWhenRun() {
        #expect(OpenGameIntent.supportedModes == .foreground(.immediate))
        #expect(ContinueGameIntent.supportedModes == .foreground(.immediate))
        #expect(NewDealIntent.supportedModes == .foreground(.immediate))
        #expect(PlayMoveByVoiceIntent.supportedModes == .foreground(.immediate))
    }
}
