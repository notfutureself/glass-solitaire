import AppKit
import SwiftUI
import simd
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// Large tableau cascades kept the right overlap at rest, but a rapid undo/redo mid-flight
/// left settled children in the stationary pass while their parents were still travelling,
/// so the parents painted over those children on the way back.
@Suite struct CascadeZOrderRegressionTests {
    static let area = CGSize(width: 1200, height: 820)

    static func painted(_ cards: [CardInstance]) -> [CardInstance] {
        cards.filter { ($0.flags & CardInstance.movingPassMask) == 0 } + cards.filter { ($0.flags & CardInstance.movingPassMask) != 0 }
    }

    static func desc(_ out: [CardInstance], scene: MetalTableScene, ids: [Int]) -> String {
        let p = painted(out)
        var parts: [String] = []
        var bad = false
        var sawMovingPass = false
        var prev = -1
        for id in ids {
            let pi = p.firstIndex { Int($0.cardID) == id } ?? -1
            let si = scene.cards.firstIndex { Int($0.cardID) == id } ?? -1
            let c = out.first { Int($0.cardID) == id }
            var f = "-"
            if let c { f = (c.flags & CardInstance.flagMoving) != 0 ? "m" : ((c.flags & CardInstance.flagDrawWithMoving) != 0 ? "w" : "s") }
            let sc = scene.cards.first { Int($0.cardID) == id }
            let sx = sc.map { Int($0.center.x) } ?? -999
            let cx = c.map { Int($0.center.x) } ?? -999
            let cy = c.map { Int($0.center.y) } ?? -999
            parts.append("\(id)\(f)p\(pi)s\(si)x\(sx)/\(cx),\(cy)")
            if pi < prev { bad = true }
            if let c {
                let moving = (c.flags & CardInstance.movingPassMask) != 0
                if moving { sawMovingPass = true }
                if sawMovingPass && !moving { bad = true }
            }
            prev = pi
        }
        return (bad ? "BAD " : "ok  ") + parts.joined(separator: " ")
    }

    @MainActor
    static func faceUpRun(_ model: AppModel, pile: Int) -> Int {
        let cards = model.game.state.piles[pile].cards
        var n = 0
        for c in cards.reversed() { if c.faceUp { n += 1 } else { break } }
        return n
    }

    @MainActor
    @Test func longCascadesKeepPileOrderThroughDragDropUndoRedoAndRapidUndo() throws {
        let area = Self.area
        var sawLiftedChild = false
        var exercisedLong = false
        var exercisedThirteen = false
        for deal in 1...30 {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("gs-cascade-z-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let model = AppModel(storeDirectory: directory)
            model.installGame(try #require(GameCatalog.make(id: "russian-solitaire", dealNumber: deal)))
            model.updateTableArea(area)
            // Play moves that lengthen face-up runs.
            for _ in 0..<60 {
                let longest = (0..<model.game.state.piles.count).map { Self.faceUpRun(model, pile: $0) }.max() ?? 0
                if longest >= 13, model.legalMoves.contains(where: { if case .transfer(_, _, let count) = $0.action { return count >= 13 }; return false }) { break }
                var choice: Move? = nil
                var choiceLen = longest
                for m in model.legalMoves {
                    if case .transfer(_, let to, let count) = m.action {
                        let len = Self.faceUpRun(model, pile: to) + count
                        if len > choiceLen { choice = m; choiceLen = len }
                    }
                }
                guard let choice else {
                    if let m = model.legalMoves.first { _ = model.accessibilityApply(m) } else { break }
                    continue
                }
                _ = model.accessibilityApply(choice)
            }
            model.clearFlight()
            var best: (Move, Int, Int, Int)? = nil
            for m in model.legalMoves {
                if case .transfer(let from, let to, let count) = m.action, count >= 6 {
                    if best == nil || count > best!.3 { best = (m, from, to, count) }
                }
            }
            guard let (_, from, to, count) = best else { continue }
            let ids = Array(model.game.state.piles[from].cards.suffix(count).map(\.id))
            if count >= 10 { exercisedLong = true }
            if count >= 13 { exercisedThirteen = true }
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(false)
            var t: CFTimeInterval = 1
            _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
            let geometry = model.layout(in: area)
            guard let anchor = geometry.cards.first(where: { $0.cardID == ids[0] }) else { continue }
            for k in 1...40 {
                let dx = CGFloat(k) * 7
                let dy = CGFloat(k) * 2
                model.updateDrag(frame: anchor, translation: CGSize(width: dx, height: dy))
                let scene = TableCanvas.buildMetalScene(model: model, area: area)
                for _ in 0..<2 {
                    t += 1.0 / 120
                    let out = engine.step(scene: scene, at: t)
                    let d = Self.desc(out, scene: scene, ids: ids)
                    if d.hasPrefix("BAD") { Issue.record("drag \(k): \(d)") }
                }
            }
            let destCards = geometry.cards.filter { $0.pile == to }
            let destPoint: CGPoint
            if let last = destCards.last { destPoint = CGPoint(x: last.rect.midX, y: last.rect.maxY - 6) }
            else if let slot = geometry.slots.first(where: { $0.pile == to }) { destPoint = CGPoint(x: slot.rect.midX, y: slot.rect.midY) }
            else { continue }
            model.endDrag(at: destPoint, area: area)
            #expect(model.game.state.piles[to].cards.suffix(count).map(\.id) == ids)
            for k in 1...150 {
                let scene = TableCanvas.buildMetalScene(model: model, area: area)
                t += 1.0 / 120
                let out = engine.step(scene: scene, at: t)
                let d = Self.desc(out, scene: scene, ids: ids)
                if d.hasPrefix("BAD") { Issue.record("drop \(k): \(d)") }
                if k == 30 { model.clearFlight() }
            }
            model.undo()
            for k in 1...150 {
                let scene = TableCanvas.buildMetalScene(model: model, area: area)
                t += 1.0 / 120
                let out = engine.step(scene: scene, at: t)
                let d = Self.desc(out, scene: scene, ids: ids)
                if d.hasPrefix("BAD") { Issue.record("undo \(k): \(d)") }
                if k == 30 { model.clearFlight() }
            }
            model.redo()
            for k in 1...150 {
                let scene = TableCanvas.buildMetalScene(model: model, area: area)
                t += 1.0 / 120
                let out = engine.step(scene: scene, at: t)
                let d = Self.desc(out, scene: scene, ids: ids)
                if d.hasPrefix("BAD") { Issue.record("redo \(k): \(d)") }
                if k == 30 { model.clearFlight() }
            }
            // rapid undo/redo
            for r in 0..<3 {
                model.undo()
                for k in 1...12 {
                    let scene = TableCanvas.buildMetalScene(model: model, area: area)
                    t += 1.0 / 120
                    let out = engine.step(scene: scene, at: t)
                    let d = Self.desc(out, scene: scene, ids: ids)
                    if d.hasPrefix("BAD") { Issue.record("rapid undo \(r).\(k): \(d)") } else if d.contains("w") { sawLiftedChild = true }
                }
                model.redo()
                for k in 1...12 {
                    let scene = TableCanvas.buildMetalScene(model: model, area: area)
                    t += 1.0 / 120
                    let out = engine.step(scene: scene, at: t)
                    let d = Self.desc(out, scene: scene, ids: ids)
                    if d.hasPrefix("BAD") { Issue.record("rapid redo \(r).\(k): \(d)") }
                }
            }
            if deal >= 9 && exercisedThirteen { break }
            if deal >= 30 { break }
        }
        // Also exercise the genuine landed-child + travelling-parent case directly (without
        // relying on settleOffsets dropping pending-flight cards into the stationary pass).
        let liftEngine = CardMotionEngine()
        liftEngine.setReduceMotionForTesting(false)
        var parentStart = CardInstance(center: SIMD2(300, 180), size: SIMD2(86, 120), cornerRadius: 8, sliceIndex: 1, cardScale: 1)
        parentStart.cardID = 501
        var childRest = CardInstance(center: SIMD2(500, 224), size: SIMD2(86, 120), cornerRadius: 8, sliceIndex: 2, cardScale: 1)
        childRest.cardID = 502
        var s0 = MetalTableScene(cards: [parentStart, childRest])
        s0.cardPiles = [501: 2, 502: 2]
        s0.cardPileIndices = [501: 0, 502: 1]
        s0.cardRestingY = [501: 200, 502: 224]
        _ = liftEngine.step(scene: s0, at: 1.0)
        var parentTarget = parentStart
        parentTarget.center = SIMD2(500, 200)
        var s1 = MetalTableScene(cards: [parentTarget, childRest])
        s1.cardPiles = [501: 2, 502: 2]
        s1.cardPileIndices = [501: 0, 502: 1]
        s1.cardRestingY = [501: 200, 502: 224]
        let liftedOut = liftEngine.step(scene: s1, at: 1.05)
        if let childOut = liftedOut.first(where: { $0.cardID == 502 }), (childOut.flags & CardInstance.flagDrawWithMoving) != 0 {
            sawLiftedChild = true
        }
        #expect(exercisedLong, "no cascade of 10 or more cards was exercised")
        #expect(exercisedThirteen, "no cascade of 13 cards was exercised")
        #expect(sawLiftedChild, "settled cascade children were never lifted into the moving pass above a travelling parent")
    }

    @MainActor
    @Test func nineteenOverlappingCardsKeepSeparateDepthLayers() {
        var cards: [CardInstance] = []
        for i in 0..<19 {
            var card = CardInstance(
                center: SIMD2(300, 200 + Float(i) * 22),
                size: SIMD2(100, 140),
                cornerRadius: 8,
                sliceIndex: 0,
                cardScale: 1
            )
            card.cardID = Int32(i)
            cards.append(card)
        }
        let layers = MetalTableRenderer.partitionDepthLayers(cards)
        #expect(layers.count == 19, "19 overlapping cascade cards collapsed into \(layers.count) depth layers")
        for (i, layer) in layers.enumerated() {
            #expect(layer.count == 1 && layer.first?.cardID == Int32(i), "layer \(i) holds \(layer.map(\.cardID))")
        }
    }
}
