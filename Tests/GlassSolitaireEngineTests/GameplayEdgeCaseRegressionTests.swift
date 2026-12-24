import Foundation
import Testing
import GlassSolitaireEngine

@Suite("Core Gameplay Edge Cases Regression")
struct GameplayEdgeCaseRegressionTests {
    @Test("Spider 10-card stock deal distributes 1 face-up card to each of the 10 tableau columns")
    func spiderTenCardStockDeal() throws {
        var game = try #require(GameCatalog.make(id: "spider-1", dealNumber: 1))
        let stockIndex = try #require(game.state.piles.firstIndex { $0.kind == .talon })
        let tableauIndices = game.state.piles.indices.filter { game.state.piles[$0].kind == .tableau }
        #expect(tableauIndices.count == 10)

        let stockBefore = game.state.piles[stockIndex].cards.count
        let tableauCountsBefore = tableauIndices.map { game.state.piles[$0].cards.count }

        let dealMove = try #require(game.legalMoves().first { $0.action == .stockDeal })
        let dealt = game.apply(dealMove)
        #expect(dealt)

        #expect(game.state.piles[stockIndex].cards.count == stockBefore - 10)
        for (i, tIdx) in tableauIndices.enumerated() {
            #expect(game.state.piles[tIdx].cards.count == tableauCountsBefore[i] + 1)
            #expect(game.state.piles[tIdx].cards.last?.faceUp == true)
        }
    }

    @Test("Klondike draw-1 and draw-3 deal 1 and 3 cards from stock to waste respectively")
    func klondikeDrawOneVsDrawThree() throws {
        var k1 = try #require(GameCatalog.make(id: "klondike", dealNumber: 7))
        var k3 = try #require(GameCatalog.make(id: "klondike-draw3", dealNumber: 7))

        let w1Idx = try #require(k1.state.piles.firstIndex { $0.kind == .waste })
        let w3Idx = try #require(k3.state.piles.firstIndex { $0.kind == .waste })
        let w1Before = k1.state.piles[w1Idx].cards.count
        let w3Before = k3.state.piles[w3Idx].cards.count

        let d1 = try #require(k1.legalMoves().first { $0.action == .stockDeal })
        let d3 = try #require(k3.legalMoves().first { $0.action == .stockDeal })

        let ok1 = k1.apply(d1)
        let ok3 = k3.apply(d3)
        #expect(ok1)
        #expect(ok3)
        #expect(k1.state.piles[w1Idx].cards.count - w1Before == 1)
        #expect(k3.state.piles[w3Idx].cards.count - w3Before == 3)
    }

    @Test("FreeCell, Yukon, Golf, Pyramid, TriPeaks, Aces Up, and Accordion enforce core rules without crashing")
    func coreSpecialtyAndFamilyRules() throws {
        let ids = ["freecell", "yukon", "golf", "pyramid", "tripeaks", "aces-up", "accordion"]
        for id in ids {
            var game = try #require(GameCatalog.make(id: id, dealNumber: 100), "Missing game \(id)")
            #expect(!game.state.won)
            var steps = 0
            while steps < 5, let move = HintEngine.best(game.legalMoves()) ?? game.legalMoves().first {
                let ok = game.apply(move)
                #expect(ok)
                steps += 1
            }
            for _ in 0..<steps {
                let undone = game.undo()
                #expect(undone)
            }
            #expect(game.state.moveCount == 0)
        }
    }

    @Test("AutoComplete does not falsely win a fresh Klondike deal and only emits legal moves")
    func autoCompleteSafety() throws {
        var game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        var replay = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        #expect(!game.state.won)
        let autoMoves = game.autoComplete()
        #expect(autoMoves.count < 52)
        #expect(!game.state.won)
        for move in autoMoves {
            #expect(replay.legalMoves().contains(move), "AutoComplete emitted illegal move: \(move)")
            let applied = replay.apply(move); #expect(applied)
        }
    }

    @Test("Fresh FreeCell deal has legal moves and is not won")
    func noMovesDetection() throws {
        let game = try #require(GameCatalog.make(id: "freecell", dealNumber: 1))
        #expect(!game.legalMoves().isEmpty)
        #expect(!game.state.won)
    }
}
