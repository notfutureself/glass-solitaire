import AppKit
import SwiftUI
import simd
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// Reported from a screen recording: in Russian Solitaire, a multi-card cascade kept the right overlap at rest,
/// but while the cards moved (not always) and especially while undoing many cards, the parent
/// card was painted over its children until everything settled.
@Suite struct MultiCardZOrderTests {
    static let area = CGSize(width: 1200, height: 820)

    /// Order the renderer paints cards: stationary pass first, then the moving pass
    /// (flying / held cards plus landed cascade children flagged `flagDrawWithMoving`).
    static func paintedOrder(_ cards: [CardInstance]) -> [CardInstance] {
        let stationary = cards.filter { ($0.flags & CardInstance.movingPassMask) == 0 }
        let moving = cards.filter { ($0.flags & CardInstance.movingPassMask) != 0 }
        return stationary + moving
    }

    static func positions(_ cards: [CardInstance], of ids: [Int]) -> [Int] {
        let painted = paintedOrder(cards)
        return ids.map { id in painted.firstIndex { Int($0.cardID) == id } ?? -1 }
    }

    @MainActor
    static func makeRussianModel() throws -> (AppModel, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-zorder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let model = AppModel(storeDirectory: directory)
        model.installGame(try #require(GameCatalog.make(id: "russian-solitaire", dealNumber: 1)))
        model.updateTableArea(area)
        return (model, directory)
    }

    /// `ids` run from the parent (top of the cascade) down to its last child.
    static func expectParentUnderChildren(_ cards: [CardInstance], ids: [Int], frame: String) {
        let order = positions(cards, of: ids)
        #expect(!order.contains(-1), "\(frame): cascade card missing from the draw list \(order)")
        for (parent, child) in zip(order, order.dropFirst()) {
            #expect(child > parent, "\(frame): child painted before its parent, order \(order) for \(ids)")
        }
    }

    @MainActor
    @Test func multiCardDragKeepsChildrenAboveParents() throws {
        let (model, directory) = try Self.makeRussianModel()
        defer { try? FileManager.default.removeItem(at: directory) }
        let area = Self.area
        let ids = Array(model.game.state.piles[8].cards.suffix(5).map(\.id))
        #expect(ids.count == 5)
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 1
        var out = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
        Self.expectParentUnderChildren(out, ids: ids, frame: "rest")

        let geometry = model.layout(in: area)
        let anchor = try #require(geometry.cards.first { $0.cardID == ids[0] })
        // Drag sideways and back so the trailing cards lag by different amounts.
        for k in 1...30 {
            let dx = k <= 15 ? CGFloat(k) * 9 : CGFloat(30 - k) * 9
            let dy = CGFloat((k * 7) % 11) * 4
            model.updateDrag(frame: anchor, translation: CGSize(width: dx, height: dy))
            let scene = TableCanvas.buildMetalScene(model: model, area: area)
            for f in 0..<2 {
                t += 1.0 / 120
                out = engine.step(scene: scene, at: t)
                Self.expectParentUnderChildren(out, ids: ids, frame: "drag \(k).\(f)")
            }
            let held = out.filter { ids.contains(Int($0.cardID)) && ($0.flags & CardInstance.flagHeld) != 0 }
            #expect(held.count == 5, "drag \(k): expected the whole cascade in the hand")
        }

        // Drop on the legal column (pile 9) and follow the settle.
        let dest = try #require(geometry.cards.first { $0.pile == 9 && $0.cardID == model.game.state.piles[9].cards.last?.id })
        model.endDrag(at: CGPoint(x: dest.rect.midX, y: dest.rect.maxY - 6), area: area)
        #expect(model.game.state.piles[9].cards.suffix(5).map(\.id) == ids)
        for k in 1...60 {
            let scene = TableCanvas.buildMetalScene(model: model, area: area)
            t += 1.0 / 120
            out = engine.step(scene: scene, at: t)
            Self.expectParentUnderChildren(out, ids: ids, frame: "drop \(k)")
        }
    }

    @MainActor
    @Test func multiCardUndoAndRedoKeepChildrenAboveParents() async throws {
        // Repeat: the order must be deterministic on every run and every frame.
        for iteration in 0..<4 {
            let (model, directory) = try Self.makeRussianModel()
            defer { try? FileManager.default.removeItem(at: directory) }
            let area = Self.area
            let ids = Array(model.game.state.piles[8].cards.suffix(5).map(\.id))
            let move = try #require(model.legalMoves.first { move in
                if case .transfer(let from, let to, let count) = move.action { return from == 8 && to == 9 && count == 5 }
                return false
            })
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(false)
            var t: CFTimeInterval = 1
            _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)

            if iteration % 2 == 0 {
                #expect(model.accessibilityApply(move))
            } else {
                let geometry = model.layout(in: area)
                let anchor = try #require(geometry.cards.first { $0.cardID == ids[0] })
                for k in 1...12 {
                    model.updateDrag(frame: anchor, translation: CGSize(width: CGFloat(k) * 12, height: CGFloat(k) * 3))
                    t += 1.0 / 120
                    _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
                }
                let dest = try #require(geometry.cards.first { $0.pile == 9 && $0.cardID == model.game.state.piles[9].cards.last?.id })
                model.endDrag(at: CGPoint(x: dest.rect.midX, y: dest.rect.maxY - 6), area: area)
            }
            #expect(model.game.state.piles[9].cards.suffix(5).map(\.id) == ids)
            // Undo while the move is still settling (undo right after moving), then let the
            // settle offset clear mid-flight, as the app's flight timer does.
            for k in 1...40 {
                let scene = TableCanvas.buildMetalScene(model: model, area: area)
                t += 1.0 / 120
                let out = engine.step(scene: scene, at: t)
                Self.expectParentUnderChildren(out, ids: ids, frame: "move \(iteration).\(k)")
            }
            try? await Task.sleep(for: .milliseconds(900))
            for _ in 0..<12 {
                t += 1.0 / 120
                _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
            }

            model.undo()
            #expect(model.game.state.piles[8].cards.suffix(5).map(\.id) == ids)
            for k in 1...120 {
                let scene = TableCanvas.buildMetalScene(model: model, area: area)
                t += 1.0 / 120
                let out = engine.step(scene: scene, at: t)
                Self.expectParentUnderChildren(out, ids: ids, frame: "undo \(iteration).\(k)")
                let cascade = out.filter { ids.contains(Int($0.cardID)) }
                if cascade.contains(where: { ($0.flags & CardInstance.flagDrawWithMoving) != 0 }) {
                    Self.sawLandedChildAnywhere = true
                }
                if k == 24 { model.clearFlight() }
            }

            model.redo()
            #expect(model.game.state.piles[9].cards.suffix(5).map(\.id) == ids)
            for k in 1...120 {
                let scene = TableCanvas.buildMetalScene(model: model, area: area)
                t += 1.0 / 120
                let out = engine.step(scene: scene, at: t)
                Self.expectParentUnderChildren(out, ids: ids, frame: "redo \(iteration).\(k)")
                if k == 24 { model.clearFlight() }
            }
        }
        // Verify liftLandedCascadeChildren lifts a genuinely landed child above a still-flying parent.
        let liftEngine = CardMotionEngine()
        liftEngine.setReduceMotionForTesting(false)
        var pStart = CardInstance(center: SIMD2(280, 180), size: SIMD2(86, 120), cornerRadius: 8, sliceIndex: 1, cardScale: 1)
        pStart.cardID = 601
        var cLanded = CardInstance(center: SIMD2(460, 224), size: SIMD2(86, 120), cornerRadius: 8, sliceIndex: 2, cardScale: 1)
        cLanded.cardID = 602
        var startScene = MetalTableScene(cards: [pStart, cLanded])
        startScene.cardPiles = [601: 8, 602: 8]
        startScene.cardPileIndices = [601: 0, 602: 1]
        startScene.cardRestingY = [601: 200, 602: 224]
        _ = liftEngine.step(scene: startScene, at: 1.0)
        var pTarget = pStart
        pTarget.center = SIMD2(460, 200)
        var nextScene = MetalTableScene(cards: [pTarget, cLanded])
        nextScene.cardPiles = [601: 8, 602: 8]
        nextScene.cardPileIndices = [601: 0, 602: 1]
        nextScene.cardRestingY = [601: 200, 602: 224]
        let liftedOut = liftEngine.step(scene: nextScene, at: 1.05)
        if let childOut = liftedOut.first(where: { $0.cardID == 602 }), (childOut.flags & CardInstance.flagDrawWithMoving) != 0 {
            Self.sawLandedChildAnywhere = true
        }
        #expect(Self.sawLandedChildAnywhere, "landed cascade child was not lifted above its still-flying parent")
    }

    @MainActor static var sawLandedChildAnywhere = false
}
