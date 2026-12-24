import AppKit
import Foundation
import Metal
import GlassSolitaireEngine
import SwiftUI
import Testing
@testable import GlassSolitaireApp

@MainActor
@Suite struct MetalPhase2Tests {
    private func pixel(_ bytes: [UInt8], width: Int, x: Int, y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        let i = (y * width + x) * 4
        return (Int(bytes[i + 2]), Int(bytes[i + 1]), Int(bytes[i]), Int(bytes[i + 3]))
    }

    private func makeSolidPNG(color: NSColor, width: Int, height: Int, to url: URL) throws {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: width, height: height)).fill()
        NSGraphicsContext.restoreGraphicsState()
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: url)
    }

    @Test func textureArrayBuildsForBuiltinClassicAndBitmapCardsetsWithMipmaps() throws {
        let renderer = try MetalTableRenderer()
        let art = CardArt()

        // 1. Built-in vector deck at 2x Retina
        let builtin = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset,
            cardset: nil,
            classicDeckURL: nil,
            art: art,
            theme: .classicGreen,
            backingScale: 2
        ))
        #expect(builtin.texture.textureType == .type2DArray)
        #expect(builtin.texture.pixelFormat == .bgra8Unorm_srgb)
        #expect(builtin.texture.arrayLength == CardSliceLayout.totalSlices)
        #expect(builtin.texture.mipmapLevelCount > 1)
        #expect(builtin.sliceWidth == 344)
        #expect(builtin.sliceHeight == 480)
        #expect(builtin.hasCoveredSuitOverlays == false)
        #expect(builtin.usesPaperBorder == true)

        // Switching backing scale rebuilds at 1x resolution
        let builtin1x = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset,
            cardset: nil,
            classicDeckURL: nil,
            art: art,
            theme: .classicGreen,
            backingScale: 1
        ))
        #expect(builtin1x.sliceWidth == 258)
        #expect(builtin1x.sliceHeight == 360)
        #expect(builtin1x.key != builtin.key)

        // 2. ClassicDeck (if located in the repository)
        if let classicURL = ClassicDeck.locate() {
            let classic = try #require(renderer.cardAtlas(
                cardsetID: AppearanceID.classicCardset,
                cardset: nil,
                classicDeckURL: classicURL,
                art: art,
                theme: .burgundy,
                backingScale: 2
            ))
            #expect(classic.texture.textureType == .type2DArray)
            #expect(classic.texture.arrayLength == CardSliceLayout.totalSlices)
            #expect(classic.texture.mipmapLevelCount > 1)
            #expect(classic.hasCoveredSuitOverlays == true)
            #expect(classic.usesPaperBorder == true)
        }

        // 3. External bitmap cardset from AssetLibrary
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("pysol-metal-bitmap-cardset-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let dir = root.appendingPathComponent("cardsets/test-bitmap", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try """
        PySolFC cardset;7;.png;1;52;0
        test-bitmap; Test Bitmap
        73 97
        1
        back01.png
        back01.png
        """.write(to: dir.appendingPathComponent("config.txt"), atomically: true, encoding: .utf8)
        try makeSolidPNG(color: NSColor(srgbRed: 0.99, green: 0.98, blue: 0.96, alpha: 1), width: 73, height: 97, to: dir.appendingPathComponent("01c.png"))
        try makeSolidPNG(color: NSColor(srgbRed: 0.15, green: 0.85, blue: 0.25, alpha: 1), width: 73, height: 97, to: dir.appendingPathComponent("01s.png"))
        try makeSolidPNG(color: NSColor(srgbRed: 0.85, green: 0.20, blue: 0.75, alpha: 1), width: 73, height: 97, to: dir.appendingPathComponent("back01.png"))

        let lib = AssetLibrary.discover(roots: [root])
        let cardset = try #require(lib.cardsets.first)
        let bitmapAtlas = try #require(renderer.cardAtlas(
            cardsetID: cardset.id,
            cardset: cardset,
            classicDeckURL: nil,
            art: art,
            theme: .classicGreen,
            backingScale: 2
        ))
        #expect(bitmapAtlas.texture.textureType == .type2DArray)
        #expect(bitmapAtlas.texture.arrayLength == CardSliceLayout.totalSlices)
        #expect(bitmapAtlas.texture.mipmapLevelCount > 1)
        #expect(bitmapAtlas.hasCoveredSuitOverlays == false)
        #expect(bitmapAtlas.usesPaperBorder == false)

        // Render Ace of Spades and Card Back from bitmap cardset and verify their custom colors.
        let w = 320, h = 240
        var u = FeltUniforms.make(theme: .slate, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: CGSize(width: w, height: h), pixelsPerPoint: 1)
        u.grainStrength = 0
        let cards = [
            CardInstance(center: SIMD2(90, 120), size: SIMD2(86, 120), cornerRadius: 8, sliceIndex: CardSliceLayout.faceSlice(suit: .spades, rank: .ace), cardScale: 1),
            CardInstance(center: SIMD2(220, 120), size: SIMD2(86, 120), cornerRadius: 8, sliceIndex: CardSliceLayout.backSlice, cardScale: 1)
        ]
        let out = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, cards: cards, cardAtlas: bitmapAtlas, pixelWidth: w, pixelHeight: h))
        let facePx = pixel(out, width: w, x: 90, y: 120)
        #expect(facePx.g > 180 && facePx.r < 90 && facePx.b < 110)
        let backPx = pixel(out, width: w, x: 220, y: 120)
        #expect(backPx.r > 180 && backPx.b > 150 && backPx.g < 100)
    }

    @Test func instancedCardsDrawFacesRoundedCornersAndElevationSDFShadows() throws {
        let renderer = try MetalTableRenderer()
        let art = CardArt()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset,
            cardset: nil,
            classicDeckURL: nil,
            art: art,
            theme: .classicGreen,
            backingScale: 2
        ))

        let w = 400, h = 300
        var u = FeltUniforms.make(theme: .classicGreen, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: CGSize(width: w, height: h), pixelsPerPoint: 1)
        u.grainStrength = 0
        let plain = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, pixelWidth: w, pixelHeight: h))

        let resting = CardInstance(
            center: SIMD2(110, 140),
            size: SIMD2(86, 120),
            elevation: 0,
            cornerRadius: 8,
            sliceIndex: CardSliceLayout.faceSlice(suit: .hearts, rank: .two),
            borderAlpha: 0.28,
            cardScale: 1
        )
        let lifted = CardInstance(
            center: SIMD2(280, 140),
            size: SIMD2(86, 120),
            elevation: 1,
            cornerRadius: 8,
            sliceIndex: CardSliceLayout.backSlice,
            borderAlpha: 0.28,
            cardScale: 1
        )
        let rendered = try #require(renderer.renderOffscreen(
            uniforms: u,
            tile: nil,
            cards: [resting, lifted],
            cardAtlas: atlas,
            pixelWidth: w,
            pixelHeight: h
        ))

        // Face-up card interior is bright warm paper.
        let faceCenter = pixel(rendered, width: w, x: 110, y: 140)
        #expect(faceCenter.r > 235 && faceCenter.g > 230 && faceCenter.b > 225)

        // Face-down card interior is themed dark blue back (Classic Green uses navy back).
        let backSample = pixel(rendered, width: w, x: 260, y: 110)
        #expect(backSample.b > backSample.r + 30)

        // Rounded corner: extreme top-left bounding corner (110 - 43, 140 - 60) = (67, 80) is NOT white paper.
        let cornerPx = pixel(rendered, width: w, x: 67, y: 80)
        #expect(cornerPx.r < 120)

        // Resting SDF shadow darkens the felt 1 pt below the bottom edge (y = 201).
        let restShadow = pixel(rendered, width: w, x: 110, y: 201)
        let restPlain = pixel(plain, width: w, x: 110, y: 201)
        #expect(restShadow.g < restPlain.g - 8)

        // Lifted SDF shadow extends further down (14 pt below bottom edge, y = 214) than resting shadow.
        let liftFarShadow = pixel(rendered, width: w, x: 280, y: 214)
        let liftFarPlain = pixel(plain, width: w, x: 280, y: 214)
        #expect(liftFarShadow.g < liftFarPlain.g - 6)
        let restFarShadow = pixel(rendered, width: w, x: 110, y: 214)
        let restFarPlain = pixel(plain, width: w, x: 110, y: 214)
        #expect(abs(restFarShadow.g - restFarPlain.g) <= 2)
    }

    @Test func highlightRingsAndEmptySlotRingsRenderInSinglePass() throws {
        let renderer = try MetalTableRenderer()
        let art = CardArt()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset,
            cardset: nil,
            classicDeckURL: nil,
            art: art,
            theme: .classicGreen,
            backingScale: 2
        ))

        let w = 360, h = 240
        var u = FeltUniforms.make(theme: .classicGreen, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: CGSize(width: w, height: h), pixelsPerPoint: 1)
        u.grainStrength = 0

        let slot = SlotInstance(
            center: SIMD2(90, 120),
            size: SIMD2(86, 120),
            cornerRadius: 8,
            lineWidth: 3.5,
            fillAlpha: 0.16,
            strokeAlpha: 0.38,
            ringColor: FeltUniforms.srgbComponents(TableHighlight.destinationColor)
        )
        let card = CardInstance(
            center: SIMD2(240, 120),
            size: SIMD2(86, 120),
            cornerRadius: 8,
            sliceIndex: CardSliceLayout.faceSlice(suit: .clubs, rank: .two),
            ringWidth: 4,
            highlightColor: FeltUniforms.srgbComponents(TableHighlight.selectionColor),
            borderAlpha: 0.28,
            cardScale: 1
        )
        let out = try #require(renderer.renderOffscreen(
            uniforms: u,
            tile: nil,
            slots: [slot],
            cards: [card],
            cardAtlas: atlas,
            pixelWidth: w,
            pixelHeight: h
        ))

        // Slot top edge (x = 90, y = 61) has orange destination ring.
        let slotEdge = pixel(out, width: w, x: 90, y: 61)
        #expect(slotEdge.r > 180 && slotEdge.r > slotEdge.b + 100)

        // Card top edge (x = 240, y = 61) has gold selection ring.
        let cardEdge = pixel(out, width: w, x: 240, y: 61)
        #expect(cardEdge.r > 200 && cardEdge.g > 160 && cardEdge.b < 130)
    }

    @Test func instancedDrawRespectsBackToFrontZOrder() throws {
        let renderer = try MetalTableRenderer()
        let art = CardArt()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset,
            cardset: nil,
            classicDeckURL: nil,
            art: art,
            theme: .classicGreen,
            backingScale: 2
        ))

        let w = 260, h = 220
        var u = FeltUniforms.make(theme: .classicGreen, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: CGSize(width: w, height: h), pixelsPerPoint: 1)
        u.grainStrength = 0

        let backCard = CardInstance(
            center: SIMD2(120, 110),
            size: SIMD2(86, 120),
            cornerRadius: 8,
            sliceIndex: CardSliceLayout.backSlice,
            cardScale: 1
        )
        let faceCard = CardInstance(
            center: SIMD2(145, 110),
            size: SIMD2(86, 120),
            cornerRadius: 8,
            sliceIndex: CardSliceLayout.faceSlice(suit: .diamonds, rank: .two),
            cardScale: 1
        )

        // faceCard drawn second -> overlap at (132, 110) is white paper.
        let faceOnTop = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, cards: [backCard, faceCard], cardAtlas: atlas, pixelWidth: w, pixelHeight: h
        ))
        let px1 = pixel(faceOnTop, width: w, x: 125, y: 110)
        #expect(px1.r > 230 && px1.g > 230 && px1.b > 220)

        // backCard drawn second -> overlap at (132, 110) is dark blue back.
        let backOnTop = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, cards: [faceCard, backCard], cardAtlas: atlas, pixelWidth: w, pixelHeight: h
        ))
        let px2 = pixel(backOnTop, width: w, x: 125, y: 110)
        #expect(px2.b > px2.r + 30 && px2.r < 120)
    }
}

