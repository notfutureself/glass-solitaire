import AppKit
import CoreGraphics
import Foundation
import Metal
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite struct MetallicCardReflectionTests {

    private let w = 480, h = 300

    private func friscoAtlas(_ renderer: MetalTableRenderer, theme: FeltTheme) throws -> CardTextureAtlas {
        let dir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/FriscoDeck")
        return try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.friscoClassic, cardset: nil, classicDeckURL: nil,
            friscoDeckURL: dir, art: CardArt(), theme: theme, backingScale: 2.0
        ))
    }

    private func card(x: Float, y: Float, elevation: Float = 0, moving: Bool = false) -> CardInstance {
        var c = CardInstance()
        c.center = SIMD2(x, y)
        c.size = SIMD2(86, 120)
        c.cornerRadius = 8
        c.elevation = elevation
        if moving { c.flags |= CardInstance.flagMoving | CardInstance.flagHeld }
        return c
    }

    private func render(_ renderer: MetalTableRenderer, theme: FeltTheme, cards: [CardInstance],
                        atlas: CardTextureAtlas?, glass: GlassAppearance?) throws -> [UInt8] {
        let u = FeltUniforms.make(theme: theme, tile: nil, tileTexture: nil, scale: .tile,
                                  viewportPoints: CGSize(width: w, height: h), pixelsPerPoint: 1)
        return try #require(renderer.renderOffscreen(uniforms: u, tile: nil, cards: cards, cardAtlas: atlas,
                                                     pixelWidth: w, pixelHeight: h, glass: glass))
    }

    private func rgb(_ b: [UInt8], _ x: Int, _ y: Int) -> (Int, Int, Int) {
        let o = (y * w + x) * 4
        return (Int(b[o + 2]), Int(b[o + 1]), Int(b[o]))
    }

    private func lumaDelta(_ a: [UInt8], _ b: [UInt8], _ x: Int, _ y: Int) -> Int {
        let p = rgb(a, x, y), q = rgb(b, x, y)
        return (q.0 + q.1 + q.2) - (p.0 + p.1 + p.2)
    }

    @Test func reflectionUniformLayoutMatchesShader() {
        #expect(MemoryLayout<MetallicReflectionUniforms>.stride == 32)
        #expect(MemoryLayout<FeltUniforms>.stride == 128)
        #expect(MetallicReflectionUniforms.strength > 0 && MetallicReflectionUniforms.strength <= 0.35)
    }

    @Test func restingCardLeavesSubtleSatinSheenAroundItOnMetallicTable() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try friscoAtlas(renderer, theme: .obsidian)
        var glass = GlassAppearance()
        glass.rayTracing = false
        let empty = try render(renderer, theme: .obsidian, cards: [], atlas: atlas, glass: glass)
        let withCard = try render(renderer, theme: .obsidian, cards: [card(x: 240, y: 150)], atlas: atlas, glass: glass)
        // Just outside the right edge of the card (card spans x 197...283).
        let near = lumaDelta(empty, withCard, 292, 150)
        // Far from the card the metal is untouched.
        let far = lumaDelta(empty, withCard, 440, 30)
        #expect(near > 6, "sheen next to the card should brighten the metal (delta \(near))")
        #expect(near < 120, "sheen must stay subtle, never mirror-like (delta \(near))")
        #expect(abs(far) <= 3, "far metal changed by \(far)")
    }

    @Test func sheenIsTintedByTheFriscoInternalLight() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try friscoAtlas(renderer, theme: .obsidian)
        var golden = GlassAppearance(glow: .goldenGate, rayTracing: false)
        var bay = GlassAppearance(glow: .theBay, rayTracing: false)
        golden.rayTracing = false
        bay.rayTracing = false
        let empty = try render(renderer, theme: .obsidian, cards: [], atlas: atlas, glass: golden)
        let g = try render(renderer, theme: .obsidian, cards: [card(x: 240, y: 150)], atlas: atlas, glass: golden)
        let b = try render(renderer, theme: .obsidian, cards: [card(x: 240, y: 150)], atlas: atlas, glass: bay)
        let e = rgb(empty, 292, 150)
        let gg = rgb(g, 292, 150)
        let bb = rgb(b, 292, 150)
        // Golden Gate adds relatively more red than blue; The Bay adds relatively more blue than red.
        let goldenBias = (gg.0 - e.0) - (gg.2 - e.2)
        let bayBias = (bb.0 - e.0) - (bb.2 - e.2)
        #expect(goldenBias > bayBias, "golden \(goldenBias) vs bay \(bayBias)")
    }

    @Test func liftedDraggedCardNeverSpreadsABrightPoolWiderThanARestingCard() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try friscoAtlas(renderer, theme: .obsidian)
        let glass = GlassAppearance(glow: .goldenGate, rayTracing: false)
        let empty = try render(renderer, theme: .obsidian, cards: [], atlas: atlas, glass: glass)
        let resting = try render(renderer, theme: .obsidian, cards: [card(x: 240, y: 150)], atlas: atlas, glass: glass)
        let lifted = try render(renderer, theme: .obsidian, cards: [card(x: 240, y: 150, elevation: 1, moving: true)], atlas: atlas, glass: glass)
        // Just past the right edge (card spans x 197...283) and 30 pt past it.
        let restNear = lumaDelta(empty, resting, 290, 150)
        let liftNear = lumaDelta(empty, lifted, 290, 150)
        let liftFar = lumaDelta(empty, lifted, 313, 150)
        // A lifted card sits farther from the metal: its ambient reflection fades instead of
        // blooming into the wide circular halo that used to follow dragged cards.
        #expect(liftNear <= restNear, "lifted near \(liftNear) should not exceed resting near \(restNear)")
        #expect(liftFar <= 3, "lifted card brightened the metal 30 pt away by \(liftFar)")
    }

    @Test func sheenFollowsTheMovingCardPosition() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try friscoAtlas(renderer, theme: .obsidian)
        var glass = GlassAppearance(glow: .goldenGate, rayTracing: true)
        glass.rayTracing = true
        guard MTLCreateSystemDefaultDevice()?.supportsRaytracing == true else { return }
        let empty = try render(renderer, theme: .obsidian, cards: [], atlas: atlas, glass: glass)
        let left = try render(renderer, theme: .obsidian, cards: [card(x: 140, y: 150, elevation: 1, moving: true)], atlas: atlas, glass: glass)
        let right = try render(renderer, theme: .obsidian, cards: [card(x: 340, y: 150, elevation: 1, moving: true)], atlas: atlas, glass: glass)
        // With ray tracing, a point beside the left lifted card catches its soft transmitted
        // light only when the card is on the left.
        let leftNear = lumaDelta(empty, left, 192, 150)
        let rightNear = lumaDelta(empty, right, 192, 150)
        #expect(leftNear > rightNear + 4, "left \(leftNear) right \(rightNear)")
    }

    @Test func paperDecksKeepThePlainMetallicSurface() throws {
        let renderer = try MetalTableRenderer()
        let u = FeltUniforms.make(theme: .obsidian, tile: nil, tileTexture: nil, scale: .tile,
                                  viewportPoints: CGSize(width: w, height: h), pixelsPerPoint: 1)
        let plain = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, pixelWidth: w, pixelHeight: h))
        // No atlas: the non-glass path. Binding an empty reflection must not change the surface.
        let again = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, cards: [card(x: 240, y: 150)], pixelWidth: w, pixelHeight: h))
        var maxDiff = 0
        for i in stride(from: 0, to: plain.count, by: 4) {
            for k in 0..<3 { maxDiff = max(maxDiff, abs(Int(plain[i + k]) - Int(again[i + k]))) }
        }
        // Cards themselves draw on top, so compare only a far corner.
        let far = lumaDelta(plain, again, 10, 10)
        #expect(abs(far) <= 1, "corner changed by \(far), max \(maxDiff)")
    }

    @Test func reflectionIsStatelessSoIdleBoardsNeverRedraw() throws {
        // The scheduler stays paused after a requested frame: no continuous loop.
        var s = MetalFrameScheduler()
        #expect(s.isPaused)
        s.requestFrame()
        let drew = s.shouldDraw()
        #expect(drew)
        s.didDraw()
        #expect(s.isPaused)
        let idle = s.shouldDraw()
        #expect(!idle)

        // The reflection shader has no time input, so it cannot drive animation by itself.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let shader = try String(contentsOf: root.appendingPathComponent("Sources/GlassSolitaireApp/Shaders/CardTableShaders.metal"), encoding: .utf8)
        let start = try #require(shader.range(of: "static float3 applyMetallicCardReflection"))
        let end = try #require(shader.range(of: "fragment float4 feltFragment"))
        let body = shader[start.lowerBound..<end.lowerBound]
        #expect(!body.contains("time"))
        let uniforms = try #require(shader.range(of: "struct MetallicReflectionUniforms"))
        let uniformsBody = shader[uniforms.lowerBound...].prefix(400)
        #expect(!uniformsBody.contains("time"))
    }

    @Test func draggedCascadeNeverBloomsIntoAWideHalo() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try friscoAtlas(renderer, theme: .obsidian)
        let glass = GlassAppearance(glow: .goldenGate, rayTracing: false)
        let empty = try render(renderer, theme: .obsidian, cards: [], atlas: atlas, glass: glass)
        var stack: [CardInstance] = []
        for i in 0..<5 {
            var c = card(x: 240, y: 75 + Float(i) * 32, elevation: 1, moving: true)
            c.stackIndex = Int32(i)
            stack.append(c)
        }
        let multi = try render(renderer, theme: .obsidian, cards: stack, atlas: atlas, glass: glass)
        // Beside the cascade and well away from it, a dragged stack must not brighten the metal.
        let beside = lumaDelta(empty, multi, 298, 140)
        let lower = lumaDelta(empty, multi, 298, 210)
        #expect(beside <= 3, "dragged cascade brightened the metal beside it by \(beside)")
        #expect(lower <= 3, "dragged cascade brightened the metal at its lower end by \(lower)")
    }

    @Test func heldSevenCardCascadeDoesNotBlowOutFinalCardBrightness() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try friscoAtlas(renderer, theme: .obsidian)
        let glass = GlassAppearance(glow: .goldenGate, rayTracing: true)

        var refCard = card(x: 240, y: 210, elevation: 0, moving: false)
        refCard.sliceIndex = CardSliceLayout.faceSlice(suit: .hearts, rank: .three)
        let resting = try render(renderer, theme: .obsidian, cards: [refCard], atlas: atlas, glass: glass)

        let ranks: [Rank] = [.nine, .eight, .seven, .six, .five, .four, .three]
        let suits: [Suit] = [.hearts, .spades, .diamonds, .clubs, .hearts, .spades, .hearts]
        var cascade: [CardInstance] = []
        for i in 0..<7 {
            var c = card(x: 240, y: 90 + Float(i) * 20, elevation: 1, moving: true)
            c.sliceIndex = CardSliceLayout.faceSlice(suit: suits[i], rank: ranks[i])
            c.stackIndex = Int32(i)
            cascade.append(c)
        }
        let dragged = try render(renderer, theme: .obsidian, cards: cascade, atlas: atlas, glass: glass)

        func meanLuma(_ b: [UInt8]) -> Double {
            var sum = 0.0
            var count = 0
            for y in stride(from: 222, through: 252, by: 3) {
                for x in stride(from: 216, through: 264, by: 3) {
                    let p = rgb(b, x, y)
                    sum += (Double(p.0) + Double(p.1) + Double(p.2)) / 3.0
                    count += 1
                }
            }
            return sum / Double(count)
        }
        let restLuma = meanLuma(resting)
        let dragLuma = meanLuma(dragged)
        #expect(dragLuma < 230, "7-card dragged cascade final card washed out (mean luma (dragLuma))")
        #expect(dragLuma - restLuma < 36, "7-card dragged cascade brightened too much vs resting: (dragLuma) vs (restLuma)")
    }

    @Test func liveRTTransparencyUpdatesDuringDragFramesNotDeferredToPostDrop() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try friscoAtlas(renderer, theme: .obsidian)
        let glass = GlassAppearance(glow: .goldenGate, rayTracing: true)

        var lower = card(x: 240, y: 120, elevation: 1, moving: true)
        lower.sliceIndex = CardSliceLayout.faceSlice(suit: .spades, rank: .ace)
        lower.stackIndex = 0
        var upper = card(x: 240, y: 155, elevation: 1, moving: true)
        upper.sliceIndex = CardSliceLayout.faceSlice(suit: .hearts, rank: .two)
        upper.stackIndex = 1

        let soloUpper = try render(renderer, theme: .obsidian, cards: [upper], atlas: atlas, glass: glass)
        let pairDragged = try render(renderer, theme: .obsidian, cards: [lower, upper], atlas: atlas, glass: glass)

        var totalDiff = 0
        var samples = 0
        for y in stride(from: 118, through: 170, by: 4) {
            for x in stride(from: 215, through: 265, by: 4) {
                let a = rgb(soloUpper, x, y)
                let b = rgb(pairDragged, x, y)
                totalDiff += abs(a.0 - b.0) + abs(a.1 - b.1) + abs(a.2 - b.2)
                samples += 1
            }
        }
        let meanDiff = Double(totalDiff) / Double(samples)
        #expect(meanDiff > 8.0, "dragged upper card must refract lower dragged card live (mean channel diff (meanDiff))")
    }

    @Test func passingDraggedGlassCardSubtlyBouncesLightOntoAdjacentStationaryCard() throws {
        let renderer = try MetalTableRenderer()
        guard renderer.supportsRayTracing else { return }
        let atlas = try friscoAtlas(renderer, theme: .obsidian)
        let glass = GlassAppearance(glow: .goldenGate, rayTracing: true)

        var stationary = card(x: 180, y: 150, elevation: 0, moving: false)
        stationary.sliceIndex = CardSliceLayout.faceSlice(suit: .clubs, rank: .four)
        var passer = card(x: 292, y: 150, elevation: 1, moving: true)
        passer.sliceIndex = CardSliceLayout.faceSlice(suit: .diamonds, rank: .queen)

        let alone = try render(renderer, theme: .obsidian, cards: [stationary], atlas: atlas, glass: glass)
        let withPasser = try render(renderer, theme: .obsidian, cards: [stationary, passer], atlas: atlas, glass: glass)

        let edgeDelta = lumaDelta(alone, withPasser, 220, 150)
        #expect(edgeDelta > 2, "stationary card rim facing passing card should catch subtle light bounce (delta (edgeDelta))")
        #expect(edgeDelta < 95, "card-to-card light bounce must stay tasteful, never washing out the card (delta (edgeDelta))")
    }

    @Test func aboutTabsEachOwnTheirScrollView() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let src = try String(contentsOf: root.appendingPathComponent("Sources/GlassSolitaireApp/AboutView.swift"), encoding: .utf8)
        #expect(src.contains("aboutTabScroll(visible: model.aboutTab == .credits"))
        #expect(src.contains("aboutTabScroll(visible: model.aboutTab == .algorithms"))
        #expect(!src.contains("switch model.aboutTab"))
    }
}
