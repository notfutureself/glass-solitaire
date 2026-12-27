import Testing
import Foundation
import AppKit
import CoreGraphics
import simd
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

/// The waste count badge counts only waste cards that have landed: during the opening deal of
/// Draw 3 games (three cards dealt onto the waste last) and during later stock draws.
@Suite(.serialized) @MainActor struct Draw3WasteCounterTests {
    private let area = CGSize(width: 1200, height: 800)

    private func makeModel() -> (AppModel, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("waste3-\(UUID().uuidString)")
        let model = AppModel(storeDirectory: directory)
        model.updateTableArea(area)
        return (model, directory)
    }

    private func wasteCount(_ model: AppModel) -> Int {
        guard let waste = model.game.layout.waste.first else { return 0 }
        return model.game.state.piles[waste].cards.count
    }

    /// The waste badge as drawn, or 0 when no badge is shown.
    private func shownWaste(_ engine: CardMotionEngine, _ scene: MetalTableScene) -> Int {
        guard scene.wastePileIndex >= 0,
              let badge = engine.activePileBadges(for: scene).first(where: { $0.style == .pileBadge && $0.pileIndex == scene.wastePileIndex }) else { return 0 }
        return Int(badge.text) ?? -1
    }

    private func runs(_ values: [Int]) -> [Int] {
        var out: [Int] = []
        for v in values where out.last != v { out.append(v) }
        return out
    }

    /// Selects `id` as a fresh deal after another game, so the opening deal animates.
    private func startOpeningDeal(_ model: AppModel, _ engine: CardMotionEngine, _ id: String, time: inout CFTimeInterval) -> MetalTableScene {
        let other = id == "klondike" ? "spider-1" : "klondike"
        model.selectGame(other)
        _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: time)
        model.selectGame(id)
        return TableCanvas.buildMetalScene(model: model, area: area)
    }

    @Test func drawThreeOpeningDealShowsTheWasteCountOnlyAsItsCardsLand() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        for id in ["klondike-draw3", "canfield"] {
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(false)
            var t: CFTimeInterval = 1
            let scene = startOpeningDeal(model, engine, id, time: &t)
            #expect(model.game.metadata.id == id)
            #expect(wasteCount(model) == 3, "\(id) opening waste")
            #expect(scene.wastePileIndex >= 0, "\(id) has no waste pile in the scene")
            var shown: [Int] = []
            for _ in 0..<1200 {
                t += 1.0 / 120.0
                _ = engine.step(scene: scene, at: t)
                shown.append(shownWaste(engine, scene))
            }
            #expect(shown.first == 0, "\(id) shows \(String(describing: shown.first)) on the waste at the start of the deal")
            #expect(shown.last == 3, "\(id) ends at \(String(describing: shown.last)) instead of 3")
            // Hidden until two cards are there, like every waste badge, then one card at a time.
            #expect(runs(shown) == [0, 2, 3], "\(id) waste badge sequence \(runs(shown))")
        }
    }

    @Test func drawOneOpeningDealNeverShowsAWasteBadge() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 1
        let scene = startOpeningDeal(model, engine, "klondike", time: &t)
        #expect(wasteCount(model) == 1)
        for _ in 0..<1200 {
            t += 1.0 / 120.0
            _ = engine.step(scene: scene, at: t)
            #expect(shownWaste(engine, scene) == 0)
        }
    }

    @Test func openingTheAppOnASavedDrawThreeGameShowsTheFinalWasteCount() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        model.selectGame("klondike-draw3")
        #expect(wasteCount(model) == 3)
        // A fresh engine is the table as it appears when the app opens on the saved game.
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        let scene = TableCanvas.buildMetalScene(model: model, area: area)
        var t: CFTimeInterval = 1
        for _ in 0..<120 {
            t += 1.0 / 120.0
            _ = engine.step(scene: scene, at: t)
            #expect(shownWaste(engine, scene) == 3)
        }
    }

    /// Later stock draws: the badge keeps the previous waste count while the drawn cards are
    /// still on the stock or flying, and only reaches the new count once they have landed.
    @Test func laterDrawThreeStockDrawsKeepThePreviousWasteCountUntilTheCardsLand() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 1
        let opening = startOpeningDeal(model, engine, "klondike-draw3", time: &t)
        for _ in 0..<1200 {
            t += 1.0 / 120.0
            _ = engine.step(scene: opening, at: t)
        }
        let before = wasteCount(model)
        #expect(shownWaste(engine, opening) == before)

        #expect(model.canDealStock)
        model.dealStock()
        let drawn = model.stockDealIDs
        #expect(drawn.count == 3)
        let expected = wasteCount(model)
        #expect(expected == before + 3)
        let landedLayout = model.layout(in: area)
        var destinations: [Int32: SIMD2<Float>] = [:]
        for id in drawn {
            if let frame = landedLayout.cards.first(where: { $0.cardID == id }) {
                destinations[Int32(id)] = SIMD2(Float(frame.rect.midX), Float(frame.rect.midY))
            }
        }
        var checkedWhileFlying = 0
        var shown: [Int] = []
        let start = Date()
        while Date().timeIntervalSince(start) < 3.0 {
            try await Task.sleep(for: .milliseconds(6))
            t += 1.0 / 60.0
            let scene = TableCanvas.buildMetalScene(model: model, area: area)
            let cards = engine.step(scene: scene, at: t)
            let value = shownWaste(engine, scene)
            shown.append(value)
            if !model.stockDealIDs.isEmpty {
                // Drawn cards still away from their waste slot (on the stock or in flight).
                let flying = drawn.filter { id in
                    guard let card = cards.first(where: { $0.cardID == Int32(id) }),
                          let destination = destinations[Int32(id)] else { return true }
                    return simd_distance(card.center, destination) > 2
                }
                if !flying.isEmpty {
                    checkedWhileFlying += 1
                    #expect(value <= expected - flying.count, "waste badge \(value) counts \(flying.count) drawn cards that have not landed")
                }
            }
            if model.stockDealIDs.isEmpty, Date().timeIntervalSince(start) > 1.5 { break }
        }
        #expect(checkedWhileFlying > 0, "no frame caught the drawn cards before landing")
        #expect(shown.last == expected, "waste ends at \(String(describing: shown.last)) instead of \(expected)")
        for (a, b) in zip(shown, shown.dropFirst()) {
            #expect(b >= a, "waste count went down from \(a) to \(b)")
        }
    }
}
