import AppKit
import Foundation
import Metal
import GlassSolitaireEngine
import SwiftUI
import Testing
@testable import GlassSolitaireApp

/// Table decorators (empty-slot glyphs and pile count badges) are drawn inside the Metal pass,
/// so no stationary decorator ever covers a dragged or flying card or its shadow.
@MainActor
@Suite struct MetalDecoratorLayeringTests {
    private func pixel(_ bytes: [UInt8], width: Int, x: Int, y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        let i = (y * width + x) * 4
        return (Int(bytes[i + 2]), Int(bytes[i + 1]), Int(bytes[i]), Int(bytes[i + 3]))
    }

    private func difference(_ a: [UInt8], _ b: [UInt8], width: Int, in rect: CGRect, scale: Int) -> Int {
        var count = 0
        for y in Int(rect.minY) * scale..<Int(rect.maxY) * scale {
            for x in Int(rect.minX) * scale..<Int(rect.maxX) * scale {
                let pa = pixel(a, width: width, x: x, y: y)
                let pb = pixel(b, width: width, x: x, y: y)
                if abs(pa.r - pb.r) + abs(pa.g - pb.g) + abs(pa.b - pb.b) > 12 { count += 1 }
            }
        }
        return count
    }

    private func atlas(_ renderer: MetalTableRenderer, backingScale: CGFloat) throws -> CardTextureAtlas {
        try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset,
            cardset: nil,
            classicDeckURL: nil,
            art: CardArt(),
            theme: .classicGreen,
            backingScale: backingScale
        ))
    }

    @Test func decoratorInstanceLayoutMatchesShader() {
        #expect(MemoryLayout<DecoratorInstance>.stride == 40)
        #expect(MemoryLayout<DecoratorInstance>.offset(of: \DecoratorInstance.sliceIndex) == 16)
        #expect(MemoryLayout<DecoratorInstance>.offset(of: \DecoratorInstance.uvMax) == 24)
    }

    @Test func decoratorsRasterizeOncePerTextAndScaleAndFollowRetinaScale() throws {
        let renderer = try MetalTableRenderer()
        let atlas = renderer.decoratorAtlas
        let badge23 = TableDecorator(style: .pileBadge, text: "23", center: SIMD2(50, 50), scale: 1)
        let badge24 = TableDecorator(style: .pileBadge, text: "24", center: SIMD2(50, 50), scale: 1)
        let a = try #require(atlas.raster(for: badge23, backingScale: 2))
        _ = atlas.raster(for: badge23, backingScale: 2)
        #expect(atlas.cachedRasterCount == 1)
        _ = atlas.raster(for: badge24, backingScale: 2)
        #expect(atlas.cachedRasterCount == 2)
        let retina3 = try #require(atlas.raster(for: badge23, backingScale: 3))
        #expect(atlas.cachedRasterCount == 3)
        // Native pixel size follows the backing scale.
        #expect(abs(Double(a.texture.width) / 2 - Double(a.pointSize.x)) < 1)
        #expect(abs(Double(retina3.texture.width) - Double(a.texture.width) * 1.5) <= 2)
        // Serif slot glyph font: multi-character symbols use the smaller size, like SwiftUI.
        #expect(TableDecoratorAtlas.font(for: .slotSymbol, text: "10", scale: 1).pointSize == 18)
        #expect(TableDecoratorAtlas.font(for: .slotSymbol, text: "♥", scale: 1).pointSize == 26)
    }

    @Test(arguments: [1, 2, 3]) func movingCardsAndTheirShadowsCoverSlotGlyphsAndPileBadges(scale: Int) throws {
        let renderer = try MetalTableRenderer()
        let cards = try atlas(renderer, backingScale: CGFloat(scale))
        let w = 420 * scale, h = 260 * scale
        var u = FeltUniforms.make(theme: .classicGreen, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: CGSize(width: 420, height: 260), pixelsPerPoint: CGFloat(scale))
        u.grainStrength = 0

        let slot = SlotInstance(center: SIMD2(110, 120), size: SIMD2(86, 120), cornerRadius: 8)
        let glyph = TableDecorator(style: .slotSymbol, text: "♥", center: SIMD2(110, 120), scale: 1)
        // Badge centered on the second slot, so it overlaps a card placed there.
        let badge = TableDecorator(style: .pileBadge, text: "23", center: SIMD2(300, 120), scale: 1)

        func card(at center: SIMD2<Float>, moving: Bool) -> CardInstance {
            CardInstance(
                center: center,
                size: SIMD2(86, 120),
                elevation: moving ? 1 : 0,
                cornerRadius: 8,
                sliceIndex: CardSliceLayout.faceSlice(suit: .hearts, rank: .ace),
                borderAlpha: 0.28,
                cardScale: 1,
                flags: moving ? CardInstance.flagMoving : 0
            )
        }

        // 1. Decorators are visible when nothing covers them.
        let bare = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, slots: [slot], pixelWidth: w, pixelHeight: h))
        let decorated = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, slots: [slot], slotGlyphs: [glyph], pileBadges: [badge], pixelWidth: w, pixelHeight: h
        ))
        #expect(difference(bare, decorated, width: w, in: CGRect(x: 90, y: 100, width: 40, height: 40), scale: scale) > 20 * scale * scale)
        #expect(difference(bare, decorated, width: w, in: CGRect(x: 280, y: 108, width: 40, height: 24), scale: scale) > 20 * scale * scale)

        // 2. A dragged card over the glyph and over the badge hides both, shadows included.
        let movingCards = [card(at: SIMD2(110, 120), moving: true), card(at: SIMD2(300, 120), moving: true)]
        let movingOnly = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, slots: [slot], cards: movingCards, cardAtlas: cards, pixelWidth: w, pixelHeight: h
        ))
        let movingWithDecorators = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, slots: [slot], slotGlyphs: [glyph], cards: movingCards, pileBadges: [badge], cardAtlas: cards, pixelWidth: w, pixelHeight: h
        ))
        #expect(movingOnly == movingWithDecorators)

        // 3. A stationary card covers the slot glyph but stays under the pile badge.
        let restingCards = [card(at: SIMD2(110, 120), moving: false), card(at: SIMD2(300, 120), moving: false)]
        let restingOnly = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, slots: [slot], cards: restingCards, cardAtlas: cards, pixelWidth: w, pixelHeight: h
        ))
        let restingWithDecorators = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, slots: [slot], slotGlyphs: [glyph], cards: restingCards, pileBadges: [badge], cardAtlas: cards, pixelWidth: w, pixelHeight: h
        ))
        #expect(difference(restingOnly, restingWithDecorators, width: w, in: CGRect(x: 67, y: 60, width: 86, height: 120), scale: scale) == 0)
        #expect(difference(restingOnly, restingWithDecorators, width: w, in: CGRect(x: 257, y: 60, width: 86, height: 120), scale: scale) > 20 * scale * scale)
    }
}
