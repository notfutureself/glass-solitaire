import simd
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
private func makeV211Model(_ directory: URL) -> AppModel {
    AppModel(storeDirectory: directory)
}

private func v211Directory() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-v211-\(UUID().uuidString)", isDirectory: true)
}

@MainActor
@Suite struct V211SavesAndWonDealsTests {
    @Test func switchingAwayAndBackThroughAnotherGameRestoresTheSavedDeal() throws {
        let directory = v211Directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeV211Model(directory)
        model.selectGame("klondike")
        model.dealStock()
        let piles = model.game.state.piles
        let deal = model.game.state.dealNumber
        let moves = model.game.state.moveCount
        #expect(moves > 0)
        model.elapsed = 33

        model.selectGame("freecell")
        model.dealStock()
        let freeCellPiles = model.game.state.piles
        model.elapsed = 12
        model.selectGame("spider-1")
        model.selectGame("klondike")
        #expect(model.game.metadata.id == "klondike")
        #expect(model.game.state.piles == piles)
        #expect(model.game.state.dealNumber == deal)
        #expect(model.game.state.moveCount == moves)
        #expect(model.elapsed == 33)
        #expect(model.canUndo)

        // Relaunch keeps the per-game saves too.
        model.persist()
        let relaunched = makeV211Model(directory)
        relaunched.selectGame("freecell")
        #expect(relaunched.game.state.piles == freeCellPiles)
        #expect(relaunched.elapsed == 12)
    }

    @Test func winningAGameClearsItsSavedDealAndRecordsTheWonDeal() throws {
        let directory = v211Directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeV211Model(directory)
        model.selectGame("klondike")
        model.dealStock()
        let wonDeal = model.game.state.dealNumber
        model.game.state.won = true
        model.selectGame("freecell")
        #expect(model.profile.wonDeals(for: "klondike").contains(wonDeal))
        #expect(model.savedSessionsByGameID["klondike"] == nil)
        model.selectGame("klondike")
        #expect(model.game.metadata.id == "klondike")
        #expect(!model.game.state.won)
        #expect(model.game.state.moveCount == 0)
        #expect(model.game.state.dealNumber != wonDeal)
    }

    @Test func legacySingleSessionSavesMigrateIntoThePerGameArchive() throws {
        let directory = v211Directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        // Write saves the way an earlier build did: one current deal and one parked deal.
        do {
            let model = makeV211Model(directory)
            model.selectGame("klondike")
            model.dealStock()
            model.elapsed = 21
            model.selectGame("freecell")
            model.dealStock()
            model.persist()
        }
        let store = GameStore(directory: directory)
        #expect(try store.loadPreviousSession()?.gameID == "klondike")
        try store.clearGameSessions()
        #expect(try store.loadGameSessions() == nil)

        let migrated = makeV211Model(directory)
        #expect(migrated.game.metadata.id == "freecell")
        let archive = try #require(try store.loadGameSessions())
        #expect(archive["klondike"]?.elapsedSeconds == 21)
        #expect(archive["freecell"] != nil)
        migrated.selectGame("spider-1")
        migrated.selectGame("klondike")
        #expect(migrated.game.metadata.id == "klondike")
        #expect(migrated.elapsed == 21)
        #expect(migrated.game.state.moveCount > 0)
    }

    @Test func newDealSkipsWonDealsAndStaysPerGame() throws {
        let directory = v211Directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeV211Model(directory)
        model.selectGame("klondike")
        let current = model.game.state.dealNumber
        model.profile.noteWonDeal(current + 1, for: "klondike")
        model.profile.noteWonDeal(current + 2, for: "klondike")
        model.newDeal()
        #expect(model.game.state.dealNumber == current + 3)

        // Another game does not inherit Klondike's won deals.
        #expect(model.profile.wonDeals(for: "freecell").isEmpty)
        #expect(model.unwonDealNumber(startingAt: current + 1, for: "freecell") == current + 1)

        // Explicit deal number and restart still allow a won deal.
        model.dealField = String(current + 1)
        model.commitDealField()
        if model.confirmDealAction { model.confirmPendingDealAction() }
        #expect(model.game.state.dealNumber == current + 1)
        model.restartDeal()
        if model.confirmDealAction { model.confirmPendingDealAction() }
        #expect(model.game.state.dealNumber == current + 1)
    }

    @Test func newDealFallsBackWhenEveryCandidateWasWon() throws {
        let directory = v211Directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeV211Model(directory)
        model.selectGame("klondike")
        let start = model.game.state.dealNumber + 1
        for n in start..<(start + 600) { model.profile.noteWonDeal(n, for: "klondike") }
        #expect(model.unwonDealNumber(startingAt: start, for: "klondike") == start)
    }

    @Test func solvableDealSkipsWonDealsAndFallsBackWhenAllWereWon() throws {
        let directory = v211Directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try SolvableDealStore.saveLocal(
            SolvableDealList(gameID: "klondike", deals: [4, 8, 15, 16], nextDeal: 17),
            storeDirectory: directory
        )
        let model = makeV211Model(directory)
        model.selectGame("klondike")
        let known = model.knownSolvableDeals(for: "klondike")
        try #require(known.contains(4) && known.contains(8))
        model.dealField = "4"
        model.commitDealField()
        let next = try #require(SolvableDealStore.nextDeal(after: 4, in: known))
        model.profile.noteWonDeal(next, for: "klondike")
        let picked = try #require(model.nextUnwonSolvableDeal(after: 4, for: "klondike"))
        #expect(picked != next)
        #expect(known.contains(picked))
        #expect(!model.profile.wonDeals(for: "klondike").contains(picked))
        model.newSolvableDeal()
        if model.confirmDealAction { model.confirmPendingDealAction() }
        #expect(model.game.state.dealNumber == picked)

        for n in known { model.profile.noteWonDeal(n, for: "klondike") }
        let fallback = try #require(model.nextUnwonSolvableDeal(after: 4, for: "klondike"))
        #expect(fallback == next)
    }

    @Test func restoringASavedGameSkipsTheDealAnimationWhileAFreshDealPlaysIt() throws {
        let directory = v211Directory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = makeV211Model(directory)
        let area = CGSize(width: 960, height: 640)
        model.updateTableArea(area)
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0

        func dealtInCards() -> Int {
            engine.visuals.values.filter { $0.openingDealCard || $0.dealLaunchOrder >= 0 }.count
        }
        func cardsAwayFromTargets(_ scene: MetalTableScene) -> Int {
            scene.cards.filter { card in
                guard card.cardID != CardInstance.noCardID,
                      (card.flags & CardInstance.flagStackEdge) == 0,
                      let v = engine.visuals[card.cardID] else { return false }
                return simd_distance(SIMD2(v.x.value, v.y.value), card.center) > 1
            }.count
        }

        // The table is on screen with the opening Klondike deal.
        engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
        model.dealStock()
        #expect(model.game.state.moveCount > 0)

        // First time in FreeCell: no saved game, so the fresh deal is dealt in.
        model.selectGame("freecell")
        #expect(model.dealAnimationEnabled)
        let fresh = TableCanvas.buildMetalScene(model: model, area: area)
        #expect(fresh.dealAnimationEnabled)
        t += 1.0 / 60.0
        engine.step(scene: fresh, at: t)
        #expect(dealtInCards() > 0)
        #expect(cardsAwayFromTargets(fresh) > 0)
        model.dealStock()

        // Back to the saved Klondike game: the table appears already laid out.
        model.selectGame("klondike")
        #expect(model.game.metadata.id == "klondike")
        #expect(!model.dealAnimationEnabled)
        let restored = TableCanvas.buildMetalScene(model: model, area: area)
        #expect(!restored.dealAnimationEnabled)
        #expect(restored.dealSerial == fresh.dealSerial + 1)
        t += 1.0 / 60.0
        engine.step(scene: restored, at: t)
        #expect(dealtInCards() == 0)
        #expect(cardsAwayFromTargets(restored) == 0)

        // A genuine new deal of the restored game is dealt in again.
        model.newDeal()
        if model.confirmDealAction { model.confirmPendingDealAction() }
        #expect(model.dealAnimationEnabled)
        let newDeal = TableCanvas.buildMetalScene(model: model, area: area)
        t += 1.0 / 60.0
        engine.step(scene: newDeal, at: t)
        #expect(dealtInCards() > 0)

        // Restart Deal is dealt in as well.
        model.restartDeal()
        if model.confirmDealAction { model.confirmPendingDealAction() }
        #expect(model.dealAnimationEnabled)
    }
}
