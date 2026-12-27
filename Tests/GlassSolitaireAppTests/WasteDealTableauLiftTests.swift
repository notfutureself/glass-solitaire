import Foundation
import Testing
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

@Suite struct WasteDealTableauLiftTests {
    @Test @MainActor func stockDealDoesNotLiftTableauColumnUnderWaste() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("waste-lift-probe-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        model.cancelSolverSearch()
        model.reduceMotionOverride = false
        model.installGame(try #require(GameCatalog.make(id: "klondike", dealNumber: 1)))
        let area = CGSize(width: 1200, height: 820)
        model.updateTableArea(area)
        model.clearFlight()

        let waste = try #require(model.game.layout.waste.first)
        let talon = try #require(model.game.layout.talon.first)
        let tableau = Set(model.game.layout.tableau)
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 1
        _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)

        var lifted: [String] = []
        var missingPile: [String] = []
        var flightFrames = 0
        for deal in 1...8 {
            if model.game.state.piles[talon].cards.isEmpty { break }
            model.dealStock()
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline {
                try await Task.sleep(for: .milliseconds(8))
                t += 1.0 / 60.0
                let scene = TableCanvas.buildMetalScene(model: model, area: area)
                let out = engine.step(scene: scene, at: t)
                let dealt = Set(model.stockDealIDs.map { Int32($0) })
                let flying = out.contains { dealt.contains($0.cardID) && ($0.flags & CardInstance.flagMoving) != 0 }
                if flying { flightFrames += 1 }
                for id in dealt where scene.cardPiles[id] == nil {
                    missingPile.append("deal \(deal) dealt \(id) missing pile")
                }
                for card in out where card.cardID != CardInstance.noCardID {
                    guard let pile = scene.cardPiles[card.cardID], tableau.contains(pile) else { continue }
                    if (card.flags & CardInstance.flagDrawWithMoving) != 0 {
                        lifted.append("deal \(deal) tableau card \(card.cardID) pile \(pile) lifted")
                    }
                }
                if flying == false && model.stockDealIDs.isEmpty && deal > 0 && Date() > deadline.addingTimeInterval(-2.6) {
                    break
                }
                if model.stockDealIDs.isEmpty && flightFrames > 0 && deal > 0 {
                    // keep sampling a little after the deal ends
                }
                if model.stockDeal.isEmpty && model.stockDealIDs.isEmpty && flying == false {
                    break
                }
            }
        }
        print("WASTE_LIFT flightFrames=\(flightFrames) lifted=\(lifted.count) missingPile=\(missingPile.count)")
        for line in lifted.prefix(12) { print("LIFTED", line) }
        for line in missingPile.prefix(6) { print("MISSING", line) }
        #expect(flightFrames > 0)
        #expect(lifted.isEmpty, "tableau cards lifted during stock deal: \(lifted.prefix(8))")
        #expect(missingPile.isEmpty, "dealt cards missing pile: \(missingPile.prefix(4))")
        _ = waste
    }
}
