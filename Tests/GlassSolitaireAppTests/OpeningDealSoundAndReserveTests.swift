
import Testing
import Foundation
import AppKit
import CoreGraphics
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

/// Opening-deal sound for every game, and reserve stacks that fly in with the opening deal.
@Suite(.serialized) @MainActor struct OpeningDealSoundAndReserveTests {
    private func makeModel(sound: Bool = false) -> (AppModel, URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("deal160-\(UUID().uuidString)")
        let model = AppModel(storeDirectory: directory)
        if sound { model.allowSoundPlaybackForTesting() }
        model.updateTableArea(CGSize(width: 1200, height: 800))
        return (model, directory)
    }

    @Test func everyGamePlaysItsDealSoundOnOpeningDealAndWhenReturnedTo() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let (model, directory) = makeModel(sound: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let area = CGSize(width: 1200, height: 800)
        let ids = GameCatalog.allMetadata.map(\.id)
        #expect(ids.count == 220)
        var checked = 0
        for id in ids {
            // Open the game fresh (from a different game, so selecting it always deals).
            let other = ids.first { $0 != id && $0 != model.game.metadata.id }!
            model.selectGame(other)
            #expect(model.game.metadata.id == other)
            model.selectGame(id)
            #expect(model.game.metadata.id == id)
            // A game visited earlier in this loop comes back from its saved deal, laid out
            // and silent (v2.1.1); Restart Deal opens it fresh with the deal sound.
            if !model.dealAnimationEnabled { model.restartDeal() }
            #expect(model.dealAnimationEnabled)
            let scene = TableCanvas.buildMetalScene(model: model, area: area)
            #expect(!scene.dealPlan.isEmpty, "\(id) has no opening deal plan")
            #expect(model.lastStartedSoundClip?.event == "deal01", "\(id) opening deal is silent")
            let audio = try #require(model.lastDealAudioDuration, "\(id) opening deal has no deal audio")
            #expect(audio > 0.05, "\(id) deal audio too short")

            // Switch away and come back with "Voltar": the saved game appears already laid
            // out (v2.1.1), so no deal animation replays and no deal sound plays.
            let away = ids.first { $0 != id && $0 != other }!
            model.selectGame(away)
            #expect(model.canReturnToPreviousGame)
            model.clearLastStartedSoundClipForTesting()
            model.returnToPreviousGame()
            #expect(model.game.metadata.id == id)
            #expect(!model.dealAnimationEnabled, "\(id) replays the deal animation when returned to")
            #expect(model.lastStartedSoundClip?.event != "deal01", "\(id) plays the deal sound when returned to")
            checked += 1
        }
        #expect(checked == 220)
        #expect(ids.contains("carpet"))
    }

    @Test func carpetNewAndRestartedDealsPlayTheDealSound() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let (model, directory) = makeModel(sound: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        model.selectGame("carpet")
        model.newDeal()
        #expect(model.lastStartedSoundClip?.event == "deal01")
        model.restartDeal()
        #expect(model.lastStartedSoundClip?.event == "deal01")
    }

    @Test func stackedReservesFlyInWithTheOpeningDealWithoutPrematureDepthOrBadge() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let (model, directory) = makeModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        let area = CGSize(width: 1200, height: 800)
        var reserveGames: [String] = []
        for meta in GameCatalog.allMetadata {
            if model.game.metadata.id == meta.id { model.selectGame("klondike") }
            model.selectGame(meta.id)
            guard model.game.metadata.id == meta.id else { continue }
            let scene = TableCanvas.buildMetalScene(model: model, area: area)
            let reserves = Set(model.game.layout.reserves)
            let stacked = reserves.filter { model.game.state.piles[$0].cards.count > 1 }
            let drawn = Dictionary(grouping: model.layout(in: area).cards, by: \.pile).mapValues(\.count)
            let singleRect = stacked.filter { (drawn[$0] ?? 0) <= 1 }
            guard !singleRect.isEmpty else {
                #expect(scene.dealStackedPiles.isEmpty, "\(meta.id) unexpectedly tracks stacked reserves")
                continue
            }
            reserveGames.append(meta.id)
            for pile in singleRect {
                let ids = try #require(scene.dealStackedPiles[pile], "\(meta.id) reserve \(pile) not stacked in scene")
                #expect(ids.count == model.game.state.piles[pile].cards.count)
                for id in ids {
                    #expect(scene.dealPlan[id] != nil, "\(meta.id) reserve card \(id) missing from the deal plan")
                    #expect(scene.cards.contains { $0.cardID == id }, "\(meta.id) reserve card \(id) missing from the scene")
                }
            }
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { continue }

            // Replay the deal through the motion engine from another game's table.
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(false)
            var t: CFTimeInterval = 1
            model.selectGame("klondike")
            _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
            model.returnToPreviousGame()
            #expect(model.game.metadata.id == meta.id)
            // Returning shows the saved game laid out (v2.1.1); Restart Deal plays the opening deal.
            model.restartDeal()
            #expect(model.dealAnimationEnabled)
            let dealScene = TableCanvas.buildMetalScene(model: model, area: area)
            var sawEmptyStart = true
            var grew = false
            for _ in 0..<600 {
                t += 1.0 / 120.0
                let out = engine.step(scene: dealScene, at: t)
                for pile in singleRect {
                    let landed = (dealScene.dealStackedPiles[pile] ?? []).filter { _ in true }.count
                    _ = landed
                    let edges = out.filter { ($0.flags & CardInstance.flagStackEdge) != 0 && Int($0.stackIndex) == pile }.count
                    let badge = engine.activePileBadges(for: dealScene).first { $0.pileIndex == pile }
                    if sawEmptyStart {
                        // First frame: nothing has landed in the reserve yet.
                        #expect(edges == 0, "\(meta.id) shows reserve stack depth before any card lands")
                        #expect(badge == nil, "\(meta.id) shows reserve count badge before any card lands")
                    }
                    if edges > 0 { grew = true }
                }
                sawEmptyStart = false
            }
            for pile in singleRect {
                let finalEdges = engine.step(scene: dealScene, at: t + 1).filter { ($0.flags & CardInstance.flagStackEdge) != 0 && Int($0.stackIndex) == pile }.count
                #expect(finalEdges == PileStackVolume.layerCount(for: model.game.state.piles[pile].cards.count), "\(meta.id) reserve depth wrong after the deal")
                let badge = engine.activePileBadges(for: dealScene).first { $0.pileIndex == pile }
                #expect(badge?.text == "\(model.game.state.piles[pile].cards.count)", "\(meta.id) reserve badge wrong after the deal")
            }
            #expect(grew, "\(meta.id) reserve never gained depth")
        }
        #expect(reserveGames.contains("storehouse"))
        #expect(reserveGames.contains("canfield"))
        #expect(reserveGames.count >= 15, "reserve games found: \(reserveGames)")
    }
}
