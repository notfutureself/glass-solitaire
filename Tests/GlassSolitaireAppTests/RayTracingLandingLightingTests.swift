import Foundation
import simd
import Testing
@testable import GlassSolitaireApp

@MainActor
@Suite struct RayTracingLandingLightingTests {
    private func card(id: Int32, at center: SIMD2<Float>, moving: Bool = false) -> CardInstance {
        var c = CardInstance(
            center: center,
            size: SIMD2(86, 120),
            cornerRadius: 8,
            sliceIndex: CardSliceLayout.faceSlice(suit: .hearts, rank: .queen),
            borderAlpha: 0.28,
            cardScale: 1
        )
        c.cardID = id
        c.faceSlice = c.sliceIndex
        if moving { c.flags |= CardInstance.flagMoving }
        return c
    }

    private func edges(at center: SIMD2<Float>, count: Int, pile: Int) -> [CardInstance] {
        PileStackVolume.makeEdgeSlices(
            slotCenter: center,
            cardSize: SIMD2(86, 120),
            cornerRadius: 8,
            cardScale: 1,
            restingCount: count,
            pileIndex: pile
        ).map { slice in
            var slice = slice
            slice.motionPad = Float(count)
            return slice
        }
    }

    private func scene(_ cards: [CardInstance]) -> MetalTableScene {
        var s = MetalTableScene()
        s.cards = cards
        s.canvasSize = SIMD2(900, 640)
        return s
    }

    private func depth(_ cards: [CardInstance], pile: Int) -> Int {
        cards.filter { ($0.flags & CardInstance.flagStackEdge) != 0 && Int($0.stackIndex) == pile }
            .map { Int($0.motionPad.rounded()) }
            .max() ?? 0
    }

    @Test func landedFlightCardLeavesMovingLightingAndRestoresStackDepthBeforeTheRaiseTimer() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        let waste = SIMD2<Float>(420, 180)
        var t: CFTimeInterval = 1

        // Waste already holds two resting cards, so it shows one depth slice.
        var resting = edges(at: waste, count: 2, pile: 1)
        resting.append(card(id: 10, at: waste))
        _ = engine.step(scene: scene(resting), at: t)

        // The drawn card has reached the waste, but the scene still marks it as a flight
        // card and still reports the previous stack depth until the raise timer ends.
        var landed = edges(at: waste, count: 2, pile: 1)
        landed.append(card(id: 10, at: waste))
        landed.append(card(id: 11, at: waste, moving: true))
        t += 1.0 / 120.0
        let out = engine.step(scene: scene(landed), at: t)
        let drawn = out.first { $0.cardID == 11 }
        #expect(drawn != nil)
        #expect((drawn!.flags & CardInstance.flagMoving) == 0, "landed card stayed flagged moving for the raise-timer tail")
        #expect(depth(out, pile: 1) >= 3, "waste stack depth stayed at \(depth(out, pile: 1)) after the card landed")
    }

    @Test func cardStillFlyingKeepsMovingLightingAndDoesNotGrowTheDestinationStack() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        let stock = SIMD2<Float>(180, 180)
        let waste = SIMD2<Float>(420, 180)
        var t: CFTimeInterval = 1
        var start = edges(at: waste, count: 2, pile: 1)
        start.append(card(id: 10, at: waste))
        start.append(card(id: 11, at: stock, moving: true))
        _ = engine.step(scene: scene(start), at: t)

        var flying = edges(at: waste, count: 2, pile: 1)
        flying.append(card(id: 10, at: waste))
        flying.append(card(id: 11, at: waste, moving: true))
        t += 1.0 / 120.0
        let out = engine.step(scene: scene(flying), at: t)
        let drawn = out.first { $0.cardID == 11 }
        #expect(drawn != nil)
        #expect((drawn!.flags & CardInstance.flagMoving) != 0, "card in flight lost the moving flag")
        #expect(depth(out, pile: 1) == 2, "destination stack grew before the card arrived: \(depth(out, pile: 1))")
    }
}
