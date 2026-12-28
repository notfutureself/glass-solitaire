import Testing
import Foundation
import AppKit
import CoreGraphics
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

/// The stock count badge counts down card by card while the opening deal flies cards off the stock.
@Suite(.serialized) @MainActor struct StockDealCountdownTests {
    private let area = CGSize(width: 1200, height: 800)

    private func makeModel() -> (AppModel, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("stock165-\(UUID().uuidString)")
        let model = AppModel(storeDirectory: directory)
        model.updateTableArea(area)
        return (model, directory)
    }

    private func stockCount(_ model: AppModel) -> Int {
        guard let talon = model.game.layout.talon.first else { return 0 }
        return model.game.state.piles[talon].cards.count
    }

    private func shownStock(_ engine: CardMotionEngine, _ scene: MetalTableScene) -> Int {
        guard let badge = engine.activePileBadges(for: scene).first(where: { $0.pileIndex == scene.stockPileIndex }) else { return 0 }
        return Int(badge.text) ?? -1
    }

    /// Steps the opening deal at 120 Hz and records the stock badge after every frame.
    private func recordDeal(_ engine: CardMotionEngine, scene: MetalTableScene, time: inout CFTimeInterval) -> [Int] {
        var shown: [Int] = []
        for _ in 0..<900 {
            time += 1.0 / 120.0
            _ = engine.step(scene: scene, at: time)
            shown.append(shownStock(engine, scene))
        }
        return shown
    }

    private func checkCountdown(_ shown: [Int], final: Int, dealt: Int, label: String) {
        #expect(dealt > 0, "\(label) deals no cards")
        #expect(shown.first == final + dealt, "\(label) starts at \(String(describing: shown.first)) instead of \(final + dealt)")
        #expect(shown.last == final, "\(label) ends at \(String(describing: shown.last)) instead of \(final)")
        var drops = 0
        for (a, b) in zip(shown, shown.dropFirst()) {
            #expect(b <= a, "\(label) stock count went up from \(a) to \(b)")
            #expect(a - b <= 1, "\(label) stock count jumped from \(a) to \(b)")
            if b < a { drops += 1 }
        }
        #expect(drops == dealt, "\(label) counted down \(drops) times for \(dealt) dealt cards")
    }

    @Test func stockCountsDownCardByCardThroughTheOpeningDeal() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        // Klondike, Spider and Carpet keep cards in the stock; La Belle Lucie deals its whole stock.
        for id in ["klondike", "spider-1", "carpet", "la-belle-lucie"] {
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(false)
            var t: CFTimeInterval = 1
            let other = id == "klondike" ? "spider-1" : "klondike"
            model.selectGame(other)
            _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
            model.selectGame(id)
            #expect(model.game.metadata.id == id)
            // A game with a saved deal comes back already laid out (v2.1.1); Restart Deal
            // then plays the opening deal whose stock countdown this test follows.
            if !model.dealAnimationEnabled { model.restartDeal() }
            #expect(model.dealAnimationEnabled)
            let scene = TableCanvas.buildMetalScene(model: model, area: area)
            #expect(scene.stockPileIndex >= 0, "\(id) has no stock pile in the scene")
            let final = stockCount(model)
            if id == "la-belle-lucie" { #expect(final == 0) } else { #expect(final > 0) }
            let shown = recordDeal(engine, scene: scene, time: &t)
            checkCountdown(shown, final: final, dealt: scene.dealPlan.count, label: "\(id) selectGame")
        }
    }

    @Test func newDealRestartAndReturnAlsoCountTheStockDown() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 1
        model.selectGame("carpet")
        _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)

        model.newDeal()
        var scene = TableCanvas.buildMetalScene(model: model, area: area)
        checkCountdown(recordDeal(engine, scene: scene, time: &t), final: stockCount(model), dealt: scene.dealPlan.count, label: "carpet newDeal")

        model.restartDeal()
        scene = TableCanvas.buildMetalScene(model: model, area: area)
        checkCountdown(recordDeal(engine, scene: scene, time: &t), final: stockCount(model), dealt: scene.dealPlan.count, label: "carpet restartDeal")

        // Returning to a parked game shows it already laid out (v2.1.1), so the stock badge
        // shows the final count at once, without a countdown.
        model.selectGame("spider-1")
        _ = recordDeal(engine, scene: TableCanvas.buildMetalScene(model: model, area: area), time: &t)
        #expect(model.canReturnToPreviousGame)
        model.returnToPreviousGame()
        #expect(model.game.metadata.id == "carpet")
        #expect(!model.dealAnimationEnabled)
        scene = TableCanvas.buildMetalScene(model: model, area: area)
        let returned = recordDeal(engine, scene: scene, time: &t)
        #expect(returned.allSatisfy { $0 == stockCount(model) }, "carpet return counted the stock down: \(Set(returned))")
    }

    @Test func openingTheAppOnASavedGameShowsTheFinalStockCountWithoutCountdown() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        model.selectGame("klondike")
        // A fresh engine is the table as it appears when the app opens on the saved game.
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        let scene = TableCanvas.buildMetalScene(model: model, area: area)
        var t: CFTimeInterval = 1
        for _ in 0..<120 {
            t += 1.0 / 120.0
            _ = engine.step(scene: scene, at: t)
            #expect(shownStock(engine, scene) == stockCount(model))
        }
    }

    @Test func everyGameWithAVisibleStockCountsDownAndGamesWithoutOneShowNoStockBadge() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        var withStock = 0
        var emptied = 0
        for meta in GameCatalog.allMetadata {
            let id = meta.id
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(false)
            var t: CFTimeInterval = 1
            let other = id == "klondike" ? "spider-1" : "klondike"
            model.selectGame(other)
            _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
            model.selectGame(id)
            guard model.game.metadata.id == id else { continue }
            if !model.dealAnimationEnabled { model.restartDeal() }
            #expect(model.dealAnimationEnabled)
            let scene = TableCanvas.buildMetalScene(model: model, area: area)
            if !model.game.presentsStock {
                #expect(scene.stockPileIndex == -1, "\(id) shows no stock but tracks one")
                for _ in 0..<30 {
                    t += 1.0 / 120.0
                    _ = engine.step(scene: scene, at: t)
                    let badges = engine.activePileBadges(for: scene)
                    let talons = Set(model.game.state.piles.enumerated().filter { $0.element.kind == .talon }.map { $0.offset })
                    #expect(!badges.contains { talons.contains($0.pileIndex) }, "\(id) shows a stock badge during the deal")
                }
                continue
            }
            withStock += 1
            let final = stockCount(model)
            if final == 0 { emptied += 1 }
            let shown = recordDeal(engine, scene: scene, time: &t)
            checkCountdown(shown, final: final, dealt: scene.dealPlan.count, label: id)
        }
        #expect(withStock > 100, "games with a stock: \(withStock)")
        #expect(emptied >= 5, "games whose stock empties on the deal: \(emptied)")
    }
}
