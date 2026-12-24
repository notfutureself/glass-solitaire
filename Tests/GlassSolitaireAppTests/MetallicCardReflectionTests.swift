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

    @Test func liftedDraggedCardSpreadsItsSheenWiderThanARestingCard() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try friscoAtlas(renderer, theme: .obsidian)
        let glass = GlassAppearance(glow: .goldenGate, rayTracing: false)
        let empty = try render(renderer, theme: .obsidian, cards: [], atlas: atlas, glass: glass)
        let resting = try render(renderer, theme: .obsidian, cards: [card(x: 240, y: 150)], atlas: atlas, glass: glass)
        let lifted = try render(renderer, theme: .obsidian, cards: [card(x: 240, y: 150, elevation: 1, moving: true)], atlas: atlas, glass: glass)
        // 30 pt past the card edge: the lifted card's wider pool still reaches here.
        let restFar = lumaDelta(empty, resting, 313, 150)
        let liftFar = lumaDelta(empty, lifted, 313, 150)
        #expect(liftFar > restFar + 3, "lifted \(liftFar) should exceed resting \(restFar)")
    }

    @Test func sheenFollowsTheMovingCardPosition() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try friscoAtlas(renderer, theme: .obsidian)
        let glass = GlassAppearance(glow: .goldenGate, rayTracing: false)
        let empty = try render(renderer, theme: .obsidian, cards: [], atlas: atlas, glass: glass)
        let left = try render(renderer, theme: .obsidian, cards: [card(x: 140, y: 150, elevation: 1, moving: true)], atlas: atlas, glass: glass)
        let right = try render(renderer, theme: .obsidian, cards: [card(x: 340, y: 150, elevation: 1, moving: true)], atlas: atlas, glass: glass)
        // A point beside the left card brightens only when the card is on the left.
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

    @Test func aboutTabsEachOwnTheirScrollView() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let src = try String(contentsOf: root.appendingPathComponent("Sources/GlassSolitaireApp/AboutView.swift"), encoding: .utf8)
        #expect(src.contains("aboutTabScroll(visible: model.aboutTab == .credits"))
        #expect(src.contains("aboutTabScroll(visible: model.aboutTab == .algorithms"))
        #expect(!src.contains("switch model.aboutTab"))
    }
}
