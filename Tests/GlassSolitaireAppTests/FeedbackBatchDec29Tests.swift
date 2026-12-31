import CoreGraphics
import Foundation
import Metal
import Testing
@testable import GlassSolitaireApp
import GlassSolitaireEngine

@Suite("Feedback Batch Dec 29 — Items 1–8")
@MainActor
struct FeedbackBatchDec29Tests {
    private func makeModel() -> AppModel {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gs-dec29-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = "io.glasssolitaire.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return AppModel(storeDirectory: dir, legacyStoreDirectories: [], defaults: defaults)
    }

    @Test("Item 1: Use Solver as Hint keeps Automatic toggle synchronized")
    func solverAsHintSyncsAutomatic() {
        let model = makeModel()
        model.performSelectGame("klondike")
        model.setAutomaticSolver(false)
        #expect(!model.automaticSolverSwitchOn)

        // Seed a stored hint route so solverAsHintAvailable is true.
        let moves = model.game.proposedMoves()
        if let first = moves.first {
            model.hintRoute = [first.action]
            model.hintRouteIndex = 0
        }
        model.setSolverAsHint(true)
        #expect(model.solverAsHint)
        #expect(model.automaticSolverSwitchOn)
        #expect(model.profile.automaticSolver)

        // Turning off Automatic also turns off Use Solver as Hint so nothing runs behind the user's back.
        model.setAutomaticSolver(false)
        #expect(!model.automaticSolverSwitchOn)
        #expect(!model.solverAsHint)
    }

    @Test("Item 2: Losing the solution path turns off both toggles, shows alert, and rewinds")
    func solverPathLostTurnsOffTogglesAndRewinds() {
        let model = makeModel()
        model.performSelectGame("klondike")
        model.solverAsHint = true
        model.profile.automaticSolver = true
        model.lastPredictableUndoDepth = 0

        // Play at least one legal move so undoCount > lastPredictableUndoDepth.
        if let move = model.game.proposedMoves().first {
            _ = model.game.apply(move)
        }
        let depthAfterMove = model.game.history.undoCount
        #expect(depthAfterMove > 0)

        // Simulate solver finishing with .undetermined on the current run.
        model.solverRunID += 1
        let run = model.solverRunID
        model.solverRunning = true
        model.finishSolver(SolverResult.make(verdict: .undetermined, stop: .solved, route: [], nodes: 500, seconds: 0.1), run: run)

        #expect(!model.solverAsHint)
        #expect(!model.profile.automaticSolver)
        #expect(!model.automaticSolverSwitchOn)
        #expect(model.solverPathLostAlert?.verdict == .undetermined)
        #expect(model.solverPathLostAlert?.rewindUndoDepth == 0)

        // Rewinding returns to the last predictable depth and re-enables both toggles.
        model.rewindToLastPredictableMove()
        #expect(model.solverPathLostAlert == nil)
        #expect(model.game.history.undoCount == 0)
        #expect(model.solverAsHint)
        #expect(model.automaticSolverSwitchOn)
    }

    @Test("Item 3: Solvable-pool deals start with Use Solver as Hint and Automatic ON")
    func solvablePoolDealEnablesSolverHintByDefault() {
        let model = makeModel()
        model.performSelectGame("klondike")
        model.setAutomaticSolver(false)
        model.bundledSolvableDeals["klondike"] = SolvableDealList(gameID: "klondike", deals: [42])
        model.performNewSolvableDeal()
        #expect(model.game.state.dealNumber == 42)
        #expect(model.solverAsHint)
        #expect(model.automaticSolverSwitchOn)
        #expect(model.lastPredictableUndoDepth == 0)
    }

    @Test("An inconclusive solver search at the start of a deal keeps solver hints on")
    func inconclusiveInitialSearchKeepsSolverHints() {
        let model = makeModel()
        model.performSelectGame("klondike")
        model.cancelSolverSearch()
        model.solverAsHint = true
        model.profile.automaticSolver = true
        model.lastPredictableUndoDepth = 0
        model.solverRunID += 1
        model.solverRunning = true
        model.finishSolver(SolverResult.make(verdict: .undetermined, stop: .timeBudget, route: [], nodes: 500, seconds: 0.35), run: model.solverRunID)
        #expect(model.solverAsHint)
        #expect(model.automaticSolverSwitchOn)
        #expect(model.solverPathLostAlert == nil)
    }

    @Test("Item 5: Sky background uses reference color palette and EN/pt-BR localization")
    func skyBackgroundMetadataAndColors() {
        #expect(FeltTheme.allCases.contains(.sky))
        #expect(FeltTheme.sky.label == "Sky")
        #expect(StringCatalog.text(FeltTheme.sky.localizationKey, .en) == "Sky")
        #expect(StringCatalog.text(FeltTheme.sky.localizationKey, .ptBR) == "Céu")
        let spec = FeltTheme.sky.spec
        #expect(spec.pattern == .sky)
        // #97BBD8 (Han Blue), #0099A6 (Space Cadet), #F0EEE9 (Cloud Dancer)
        #expect(abs(spec.shadow.x - 151.0 / 255.0) < 0.01)
        #expect(abs(spec.mid.y - 153.0 / 255.0) < 0.01)
        #expect(abs(spec.highlight.x - 240.0 / 255.0) < 0.01)
    }

    @Test("Sea Sky background keeps Sky, localization, and the Itanhaém default")
    func seaSkyBackgroundMetadataAndDefault() {
        #expect(FeltTheme.allCases.contains(.sky))
        #expect(FeltTheme.allCases.contains(.seaSky))
        #expect(FeltTheme.seaSky.label == "Sea Sky")
        #expect(StringCatalog.text(FeltTheme.seaSky.localizationKey, .en) == "Sea Sky")
        #expect(StringCatalog.text(FeltTheme.seaSky.localizationKey, .ptBR) == "Mar e céu")
        #expect(FeltTheme.seaSky.spec.pattern == .seaSky)
        #expect(FeltTheme.seaSky.spec.pattern.rawValue == 9)
        #expect(AppearanceID.defaultTable == "felt.itanhaem")
        #expect(FeltTheme.sky.spec.pattern == .sky)
    }

    @Test("Item 6: RayTracingScene excludes cascade ghost trails and caps simultaneous moving instances")
    func rtSceneCapsCascadeInstances() {
        guard let device = MTLCreateSystemDefaultDevice(),
              device.supportsRaytracing,
              device.supportsRaytracingFromRender,
              let queue = device.makeCommandQueue(),
              let cmd = queue.makeCommandBuffer(),
              let rt = RayTracingScene(device: device) else {
            return
        }
        // Build 60 opaque bouncing cards + 180 semi-transparent ghost trail stamps (Spider cascade).
        var moving: [CardInstance] = []
        for i in 0..<180 {
            var ghost = CardInstance()
            ghost.center = SIMD2(Float(i % 20) * 40, Float(i / 20) * 40)
            ghost.size = SIMD2(86, 120)
            ghost.opacity = 0.52
            ghost.flags = CardInstance.flagMoving
            moving.append(ghost)
        }
        for i in 0..<60 {
            var card = CardInstance()
            card.center = SIMD2(Float(i % 15) * 50, Float(i / 15) * 60)
            card.size = SIMD2(86, 120)
            card.opacity = 1.0
            card.flags = CardInstance.flagMoving
            moving.append(card)
        }
        _ = rt.update(
            stationary: [],
            moving: moving,
            cardScale: 1.0,
            viewportPoints: CGSize(width: 1440, height: 900),
            commandBuffer: cmd
        )
        let movingCount = rt.movingInfoEnd - rt.movingInfoStart
        #expect(movingCount <= RayTracingScene.maxMovingRTInstances)
        #expect(movingCount == RayTracingScene.maxMovingRTInstances)
    }

    @Test("Item 7: Clock supports monotonic delta without losing fractional time")
    func monotonicClockDelta() {
        let model = makeModel()
        model.elapsed = 0
        model.advanceClock(appActive: true, gameWindowIsKey: true, delta: 1.4)
        model.advanceClock(appActive: true, gameWindowIsKey: true, delta: 1.6)
        #expect(abs(model.elapsed - 3.0) < 0.001)
        // Paused when game window is not key.
        model.advanceClock(appActive: true, gameWindowIsKey: false, delta: 2.0)
        #expect(abs(model.elapsed - 3.0) < 0.001)
    }

    @Test("Item 8: Tall tableau columns auto-compress to fit window and edge drag computes autoscroll")
    func tallColumnAutoCompressesAndEdgeAutoscrollWorks() {
        guard var game = GameCatalog.make(id: "double-russian-solitaire", dealNumber: 1) else {
            Issue.record("Missing double-russian-solitaire")
            return
        }
        // Build a very tall column (22 face-up cards) in tableau pile 0.
        if let firstTableau = game.layout.tableau.first {
            var extra: [Card] = []
            for id in 0..<22 {
                let rank = Rank.allCases[id % 13]
                let suit = Suit.allCases[id % 4]
                extra.append(Card(id: 500 + id, suit: suit, rank: rank, faceUp: true))
            }
            game.state.piles[firstTableau].cards = extra
        }
        let area = CGSize(width: 1280, height: 760)
        let geom = TableGeometry.fitted(game: game, area: area, basisHeight: nil, spacing: .normal)
        #expect(geom.size.height <= area.height + 1.0)

        // Autoscroll delta check: near bottom edge scrolls down, center does not scroll.
        let clip = NSRect(x: 0, y: 0, width: 1000, height: 700)
        let doc = NSSize(width: 1000, height: 1400)
        let bottomDelta = TablePointerRouter.autoscrollDelta(
            pointerInClip: NSPoint(x: 500, y: 690),
            clipBounds: clip,
            documentSize: doc
        )
        #expect(bottomDelta.y > 0)
        let centerDelta = TablePointerRouter.autoscrollDelta(
            pointerInClip: NSPoint(x: 500, y: 350),
            clipBounds: clip,
            documentSize: doc
        )
        #expect(centerDelta == .zero)
    }
}
