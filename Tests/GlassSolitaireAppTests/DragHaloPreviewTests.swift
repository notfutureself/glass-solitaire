import AppKit
import CoreGraphics
import Foundation
import ImageIO
import Metal
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite struct DragHaloPreviewTests {

    private func card(_ x: Float, _ y: Float, suit: Suit, rank: Rank, moving: Bool, stack: Int32 = 0) -> CardInstance {
        var c = CardInstance()
        c.center = SIMD2(x, y)
        c.size = SIMD2(86, 120)
        c.cornerRadius = 8
        c.elevation = moving ? 1 : 0
        c.sliceIndex = CardSliceLayout.faceSlice(suit: suit, rank: rank)
        c.faceSlice = c.sliceIndex
        c.stackIndex = stack
        if moving {
            c.flags |= CardInstance.flagMoving | CardInstance.flagHeld
            c.scaleX = 1.04
            c.scaleY = 1.04
        }
        return c
    }

    private func board() -> [CardInstance] {
        var cards: [CardInstance] = []
        // Resting tableau cards on the left and right of the dragged card.
        cards.append(card(150, 170, suit: .spades, rank: .king, moving: false))
        cards.append(card(150, 202, suit: .hearts, rank: .queen, moving: false))
        cards.append(card(150, 234, suit: .clubs, rank: .jack, moving: false))
        cards.append(card(560, 170, suit: .diamonds, rank: .nine, moving: false))
        cards.append(card(560, 202, suit: .spades, rank: .eight, moving: false))
        // Dragged 3-card cascade hovering partly over the left resting pile and over bare table.
        cards.append(card(215, 300, suit: .hearts, rank: .eight, moving: true, stack: 0))
        cards.append(card(217, 332, suit: .clubs, rank: .seven, moving: true, stack: 1))
        cards.append(card(219, 364, suit: .diamonds, rank: .six, moving: true, stack: 2))
        return cards
    }

    private func renderBytes(_ renderer: MetalTableRenderer, atlas: CardTextureAtlas, cards: [CardInstance], rt: Bool, w: Int, h: Int) throws -> [UInt8] {
        let u = FeltUniforms.make(theme: .itanhaem, tile: nil, tileTexture: nil, scale: .tile,
                                  viewportPoints: CGSize(width: w, height: h), pixelsPerPoint: 1)
        return try #require(renderer.renderOffscreen(uniforms: u, tile: nil, cards: cards, cardAtlas: atlas,
                                                     pixelWidth: w, pixelHeight: h,
                                                     glass: GlassAppearance(glow: .fogCity, rayTracing: rt)))
    }

    private func luma(_ b: [UInt8], _ w: Int, _ x: Int, _ y: Int) -> Double {
        let o = (y * w + x) * 4
        return 0.2126 * Double(b[o + 2]) + 0.7152 * Double(b[o + 1]) + 0.0722 * Double(b[o])
    }

    private func atlas(_ renderer: MetalTableRenderer) throws -> CardTextureAtlas {
        let dir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/FriscoDeck")
        return try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.friscoClassic, cardset: nil, classicDeckURL: nil,
            friscoDeckURL: dir, art: CardArt(), theme: .itanhaem, backingScale: 2.0
        ))
    }

    /// Mean brightening (vs. the empty table) in a band around the dragged cascade, on bare table.
    private func bandDelta(empty: [UInt8], img: [UInt8], w: Int, xs: ClosedRange<Int>, ys: ClosedRange<Int>) -> Double {
        var sum = 0.0, n = 0.0
        for y in ys { for x in xs { sum += luma(img, w, x, y) - luma(empty, w, x, y); n += 1 } }
        return sum / max(n, 1)
    }

    @Test func draggedCardOnItanhaemShowsNoCircularHaloAndRayTracingDiffersFromOff() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try atlas(renderer)
        let w = 720, h = 480
        let emptyOff = try renderBytes(renderer, atlas: atlas, cards: [], rt: false, w: w, h: h)
        let emptyOn = try renderBytes(renderer, atlas: atlas, cards: [], rt: true, w: w, h: h)
        let off = try renderBytes(renderer, atlas: atlas, cards: board(), rt: false, w: w, h: h)
        let on = try renderBytes(renderer, atlas: atlas, cards: board(), rt: true, w: w, h: h)

        // Right side of the dragged cascade (bare table): cascade right edge ~ x 219 + 45 = 264.
        // Near band 6..22 pt outside, far band 50..80 pt outside (the old circular halo peaked there).
        let nearOff = bandDelta(empty: emptyOff, img: off, w: w, xs: 270...286, ys: 290...370)
        let farOff = bandDelta(empty: emptyOff, img: off, w: w, xs: 314...344, ys: 290...370)
        let nearOn = bandDelta(empty: emptyOn, img: on, w: w, xs: 270...286, ys: 290...370)
        let farOn = bandDelta(empty: emptyOn, img: on, w: w, xs: 314...344, ys: 290...370)
        print("HALO nearOff \(nearOff) farOff \(farOff) nearOn \(nearOn) farOn \(farOn)")

        // RT OFF: no bright glow beside a dragged card, only the drop shadow (darkening allowed).
        #expect(nearOff < 6, "RT OFF near band brightened by \(nearOff)")
        #expect(farOff < 3, "RT OFF far band brightened by \(farOff)")
        // Neither mode may show a bright wide halo far from the card.
        #expect(farOn < 8, "RT ON far band brightened by \(farOn)")
        // RT ON adds a soft silhouette-hugging transmitted pool next to the lifted card.
        #expect(nearOn > nearOff + 2, "RT ON near \(nearOn) should differ from RT OFF near \(nearOff)")

        if let outDir = ProcessInfo.processInfo.environment["GLASS_RENDER_HALO_PREVIEWS"], !outDir.isEmpty {
            try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
            for (name, rt) in [("drag-halo-rt-off.png", false), ("drag-halo-rt-on.png", true)] {
                let u = FeltUniforms.make(theme: .itanhaem, tile: nil, tileTexture: nil, scale: .tile,
                                          viewportPoints: CGSize(width: 720, height: 480), pixelsPerPoint: 2)
                let cg = try #require(renderer.renderCGImage(
                    uniforms: u, tile: nil, slots: [], slotGlyphs: [], cards: board(), pileBadges: [],
                    cardAtlas: atlas, canvasOrigin: .zero, contentClipPixels: nil,
                    pixelWidth: 1440, pixelHeight: 960,
                    glass: GlassAppearance(glow: .fogCity, rayTracing: rt)))
                let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
                let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
                CGImageDestinationAddImage(dest, cg, nil)
                #expect(CGImageDestinationFinalize(dest))
            }
        }
    }
}
