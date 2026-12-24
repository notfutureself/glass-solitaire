import Foundation
import Testing
@testable import GlassSolitaireEngine

@Suite("Full 220-Game Catalog Regression")
struct CatalogRegressionTests {
    @Test("Catalog has exactly 220 games (173 tableau variants + 47 specialty games) with unique IDs")
    func catalogCountAndUniqueIDs() {
        let all = GameCatalog.allMetadata
        #expect(all.count == 220)
        #expect(TableauVariant.allCases.count == 173)
        #expect(all.count - TableauVariant.allCases.count == 47)
        let ids = Set(all.map(\.id))
        #expect(ids.count == 220)
    }

    @Test("Every one of the 220 games deals cleanly, has valid metadata/translations, unique cards, hints, and undo/redo")
    func everyGameDealsHintsAndUndoesCleanly() throws {
        for meta in GameCatalog.allMetadata {
            var game = try #require(GameCatalog.make(id: meta.id, dealNumber: 42), "Failed to construct \(meta.id)")
            #expect(game.metadata.id == meta.id)
            #expect(!meta.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!meta.rulesSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            // Localized pt-BR name & rules must exist and be non-empty for every single game
            let pt = try #require(GameTranslations.games[meta.id], "Missing pt-BR translation for \(meta.id)")
            #expect(!pt.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty pt-BR name for \(meta.id)")
            #expect(!pt.rules.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty pt-BR rules for \(meta.id)")

            // Card count & uniqueness invariant
            let allCards = game.state.piles.flatMap(\.cards)
            #expect(allCards.count > 0, "\(meta.id) dealt 0 cards")
            #expect(allCards.count % 52 == 0 || allCards.count == 32 || allCards.count == 36 || allCards.count == 40 || allCards.count == 48 || allCards.count == 78 || allCards.count == 104 || allCards.count == 156 || allCards.count == 208,
                    "Unexpected card count \(allCards.count) in \(meta.id)")
            let cardIDs = Set(allCards.map(\.id))
            #expect(cardIDs.count == allCards.count, "Duplicate card IDs in \(meta.id)")

            // Deterministic deal invariant: same seed produces identical initial piles
            let game2 = try #require(GameCatalog.make(id: meta.id, dealNumber: 42))
            #expect(game.state.piles == game2.state.piles, "Non-deterministic deal in \(meta.id)")

            // Legal moves & hints must not crash
            let moves = game.legalMoves()
            _ = HintEngine.best(moves)

            // If a legal move exists, apply -> verify change -> undo -> verify exact restore -> redo
            if let firstMove = moves.first {
                let before = game.state.piles
                let applied = game.apply(firstMove)
                #expect(applied, "Legal move failed to apply in \(meta.id)")
                let after = game.state.piles
                let undone = game.undo()
                #expect(undone, "Undo failed in \(meta.id)")
                #expect(game.state.piles == before, "Undo did not restore exact state in \(meta.id)")
                let redone = game.redo()
                #expect(redone, "Redo failed in \(meta.id)")
                #expect(game.state.piles == after, "Redo did not restore exact post-move state in \(meta.id)")
            }
        }
    }
}
