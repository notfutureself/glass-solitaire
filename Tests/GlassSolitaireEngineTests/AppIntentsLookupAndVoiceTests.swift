import Foundation
import Testing
@testable import GlassSolitaireEngine

@Suite struct AppIntentsLookupAndVoiceTests {
    @Test func lookupFindsGamesByEnglishAndPortugueseNames() {
        #expect(SolitaireGameLookup.bestID(matching: "Klondike") == "klondike")
        #expect(SolitaireGameLookup.bestID(matching: "Russian Solitaire") == "russian-solitaire")
        #expect(SolitaireGameLookup.bestID(matching: "Paciência Russa") == "russian-solitaire")
        #expect(SolitaireGameLookup.bestID(matching: "FreeCell") == "freecell")
        #expect(SolitaireGameLookup.bestID(matching: "Célula Livre") == "freecell")
        #expect(SolitaireGameLookup.bestID(matching: "Spider") == "spider-4")
        #expect(SolitaireGameLookup.bestID(matching: "Aranha") == "spider-4")
    }

    @Test func lookupIgnoresAccentsAndLeadingVerbs() {
        #expect(SolitaireGameLookup.bestID(matching: "paciencia russa") == "russian-solitaire")
        #expect(SolitaireGameLookup.bestID(matching: "celula livre") == "freecell")
        #expect(SolitaireGameLookup.bestID(matching: "jogar paciência russa") == "russian-solitaire")
        #expect(SolitaireGameLookup.bestID(matching: "play russian solitaire") == "russian-solitaire")
        #expect(SolitaireGameLookup.bestID(matching: "play Klondike in Glass Solitaire") == "klondike")
    }

    @Test func wizardPhraseIsVoicePlayNotACatalogGame() {
        // "Paciência de bruxo" is the name of playing by voice, not one of the 220 games.
        #expect(SolitaireGameLookup.rankedIDs(matching: "paciência de bruxo").isEmpty)
        #expect(SolitaireGameLookup.rankedIDs(matching: "paciencia de bruxo").isEmpty)
        #expect(SolitaireGameLookup.rankedIDs(matching: "wizard").isEmpty)
        #expect(GameCatalog.allMetadata.count == 220)
    }

    @Test func everyGameIsSearchableByItsEnglishAndPortugueseTitle() {
        for meta in GameCatalog.allMetadata {
            let names = SolitaireGameLookup.searchableNames(for: meta.id)
            #expect(names.contains(meta.name), "missing English name for \(meta.id)")
            let pt = StringCatalog.text("game.\(meta.id).name", .ptBR)
            #expect(!pt.isEmpty)
            #expect(SolitaireGameLookup.rankedIDs(matching: pt).contains(meta.id), "pt-BR title did not find \(meta.id)")
            #expect(SolitaireGameLookup.rankedIDs(matching: meta.name).contains(meta.id), "English title did not find \(meta.id)")
        }
    }

    private func action(_ command: String, game id: String) -> MoveAction? {
        guard let game = GameCatalog.make(id: id, dealNumber: 1) else { return nil }
        if case .move(let move) = VoiceMoveResolver.resolve(command, in: game) { return move.action }
        return nil
    }

    @Test func voiceMovesResolveEnglishAndPortugueseKlondikeCommands() {
        #expect(action("move the ace of hearts to the foundation", game: "klondike") == .transfer(from: 9, to: 4, count: 1))
        #expect(action("mover o ás de copas para a fundação", game: "klondike") == .transfer(from: 9, to: 4, count: 1))
        #expect(action("7 of clubs onto 8 of hearts", game: "klondike") == .transfer(from: 1, to: 7, count: 1))
        #expect(action("sete de paus sobre o oito de copas", game: "klondike") == .transfer(from: 1, to: 7, count: 1))
        #expect(action("7♣ sobre 8♥", game: "klondike") == .transfer(from: 1, to: 7, count: 1))
        #expect(action("draw", game: "klondike") == .stockDeal)
        #expect(action("comprar do monte", game: "klondike") == .stockDeal)
    }

    @Test func voiceMovesResolveFreeCellAndPyramid() {
        #expect(action("10 of clubs to free cell 1", game: "freecell") == .transfer(from: 10, to: 2, count: 1))
        #expect(action("dez de paus para a célula livre 1", game: "freecell") == .transfer(from: 10, to: 2, count: 1))
        #expect(action("pair queen of clubs with ace of hearts", game: "pyramid") == .pairRemove(first: 24, second: 27))
        #expect(action("formar par de dama de paus com ás de copas", game: "pyramid") == .pairRemove(first: 24, second: 27))
    }

    @Test func voiceMovesReportAmbiguityHintsAndIllegalRequests() throws {
        let freecell = try #require(GameCatalog.make(id: "freecell", dealNumber: 1))
        if case .ambiguous(let moves) = VoiceMoveResolver.resolve("ace of diamonds to a free cell", in: freecell) {
            #expect(moves.count == 4)
        } else {
            Issue.record("expected ambiguity for an unspecified free cell")
        }
        let klondike = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        #expect(VoiceMoveResolver.resolve("hint", in: klondike) == .showHint)
        #expect(VoiceMoveResolver.resolve("dica", in: klondike) == .showHint)
        if case .move = VoiceMoveResolver.resolve("play the hint", in: klondike) {} else {
            Issue.record("play the hint should choose a legal move")
        }
        #expect(VoiceMoveResolver.resolve("king of hearts", in: klondike) == .faceDown(VoiceCardDescriptor(rank: .king, suit: .hearts)))
        #expect(VoiceMoveResolver.resolve("banana", in: klondike) == .notUnderstood)
        // The Queen of Spades is face down on Klondike deal 1, so the resolver says so.
        #expect(VoiceMoveResolver.resolve("queen of spades onto queen of spades", in: klondike) == .faceDown(VoiceCardDescriptor(rank: .queen, suit: .spades)))
        #expect(VoiceMoveResolver.resolve("jack of spades onto jack of spades", in: klondike) == .noLegalMove)
        #expect(VoiceMoveResolver.resolve("nonsense words here", in: klondike) == .notUnderstood)
    }

    @Test func resolvedMovesAreAlwaysLegal() throws {
        for id in ["klondike", "freecell", "spider-1", "pyramid", "golf", "russian-solitaire"] {
            let game = try #require(GameCatalog.make(id: id, dealNumber: 1))
            let legal = Set(game.proposedMoves().map(\.action))
            for move in game.proposedMoves() {
                let phrase = MovePhrases.describe(move, state: game.state, language: .ptBR)
                if case .move(let resolved) = VoiceMoveResolver.resolve(phrase, in: game) {
                    #expect(legal.contains(resolved.action))
                }
            }
        }
    }
}
