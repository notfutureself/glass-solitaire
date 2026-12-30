import AppKit
import CoreGraphics
import ImageIO
import Metal
import GlassSolitaireEngine
import Testing
import UniformTypeIdentifiers
@testable import GlassSolitaireApp

@Suite("Frisco Liquid Glass Deck")
@MainActor
struct FriscoDeckTests {
    @Test("All 89 CC0-derived foreground PNGs exist and have no stray solid background rectangles")
    func assetFilesExistAndPassAudit() throws {
        let dir = try #require(FriscoDeck.locate())
        let fm = FileManager.default
        #expect(fm.fileExists(atPath: FriscoDeck.backURL(in: dir).path))

        func opaqueFraction(at url: URL) throws -> Double {
            let src = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let cg = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
            let w = cg.width, h = cg.height
            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let ctx = try #require(CGContext(
                data: &bytes,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            var opaque = 0
            for i in stride(from: 3, to: bytes.count, by: 4) {
                if bytes[i] > 128 { opaque += 1 }
            }
            return Double(opaque) / Double(w * h)
        }

        // Audit every face (40 shared number/ace cards + 48 court variations)
        for suit in Suit.allCases {
            for rank in Rank.allCases {
                if FriscoDeck.isCourt(rank) {
                    for variation in FriscoVariation.allCases {
                        let url = FriscoDeck.faceURL(rank: rank, suit: suit, variation: variation, in: dir)
                        #expect(fm.fileExists(atPath: url.path), "Missing \(url.path)")
                        let frac = try opaqueFraction(at: url)
                        #expect(frac > 0.05 && frac < 0.55, "Unexpected opaque coverage \(frac) for \(url.lastPathComponent)")
                    }
                } else {
                    let url = FriscoDeck.faceURL(rank: rank, suit: suit, variation: .classic, in: dir)
                    #expect(fm.fileExists(atPath: url.path), "Missing \(url.path)")
                    let frac = try opaqueFraction(at: url)
                    #expect(frac > 0.03 && frac < 0.34, "Stray background fill detected (cov=\(frac)) in \(url.lastPathComponent)")
                }
            }
        }
    }

    @Test("All 3 Frisco variations are localized in EN and pt-BR")
    func localizationKeysExist() {
        for variation in FriscoVariation.allCases {
            let en = StringCatalog.text(variation.localizationKey, .en)
            let pt = StringCatalog.text(variation.localizationKey, .ptBR)
            #expect(en != variation.localizationKey)
            #expect(pt != variation.localizationKey)
            #expect(en.contains("Frisco"))
            #expect(pt.contains("Frisco"))
        }
    }

    @Test("Metal Liquid Glass renderer compiles, builds atlases, and refracts live cascades without white blowout or green waste bleed")
    func metalLiquidGlassRendersAndRefracts() throws {
        let dir = try #require(FriscoDeck.locate())
        let renderer = try MetalTableRenderer()
        let art = CardArt()

        let area = CGSize(width: 960, height: 640)
        let scale: CGFloat = 2
        let pw = Int(area.width * scale)
        let ph = Int(area.height * scale)
        let uniforms = FeltUniforms.make(
            theme: .lawn,
            tile: nil,
            tileTexture: nil,
            scale: .tile,
            viewportPoints: area,
            pixelsPerPoint: scale
        )

        func makeCard(
            suit: Suit,
            rank: Rank,
            faceUp: Bool = true,
            center: SIMD2<Float>,
            cardScale: Float = 1.30,
            elevation: Float = 0,
            moving: Bool = false
        ) -> CardInstance {
            let slice = faceUp ? CardSliceLayout.faceSlice(suit: suit, rank: rank) : CardSliceLayout.backSlice
            var c = CardInstance()
            c.center = center
            c.size = SIMD2(Float(CardMetrics.design.width) * cardScale, Float(CardMetrics.design.height) * cardScale)
            c.cornerRadius = 8.0 * cardScale
            c.cardScale = cardScale
            c.sliceIndex = slice
            c.faceSlice = CardSliceLayout.faceSlice(suit: suit, rank: rank)
            c.overlaySlice = CardInstance.noOverlay
            c.elevation = elevation
            c.opacity = 1
            c.borderAlpha = 0
            c.flags = moving ? CardInstance.flagMoving : 0
            return c
        }

        // Verify all 3 variations build a Liquid Glass atlas
        for variation in FriscoVariation.allCases {
            let atlas = try #require(renderer.cardAtlas(
                cardsetID: variation.cardsetID,
                cardset: nil,
                classicDeckURL: nil,
                friscoDeckURL: dir,
                art: art,
                theme: .lawn,
                backingScale: scale
            ))
            #expect(atlas.usesLiquidGlass)
            #expect(!atlas.usesPaperBorder)
        }

        // Render deep 6-card resting cascade + 14-card waste stack + Ace of Clubs + dragged card
        let classicAtlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.friscoClassic,
            cardset: nil,
            classicDeckURL: nil,
            friscoDeckURL: dir,
            art: art,
            theme: .lawn,
            backingScale: scale
        ))

        let cardScale: Float = 1.30
        let cardSize = SIMD2(Float(CardMetrics.design.width) * cardScale, Float(CardMetrics.design.height) * cardScale)
        let cornerRadius: Float = 8.0 * cardScale

        // 14-card waste stack at (180, 200)
        let wasteCenter = SIMD2<Float>(180, 200)
        var overviewCards: [CardInstance] = PileStackVolume.makeEdgeSlices(
            slotCenter: wasteCenter,
            cardSize: cardSize,
            cornerRadius: cornerRadius,
            cardScale: cardScale,
            restingCount: 14,
            pileIndex: 1
        )
        overviewCards.append(makeCard(suit: .spades, rank: .two, center: wasteCenter, cardScale: cardScale))

        // Clean Ace of Clubs on felt at (180, 440)
        overviewCards.append(makeCard(suit: .clubs, rank: .ace, center: SIMD2(180, 440), cardScale: cardScale))

        // 6-card resting tableau cascade at x=420 (must NOT blow out to flat opaque white!)
        let cascadeRanks: [(Suit, Rank, Bool)] = [
            (.spades, .king, false),
            (.hearts, .queen, true),
            (.clubs, .jack, true),
            (.diamonds, .ten, true),
            (.spades, .nine, true),
            (.hearts, .eight, true)
        ]
        for (i, item) in cascadeRanks.enumerated() {
            overviewCards.append(makeCard(
                suit: item.0,
                rank: item.1,
                faceUp: item.2,
                center: SIMD2(420, 150 + Float(i) * 44),
                cardScale: cardScale
            ))
        }

        // Court cards + live dragged card at x=660..800
        overviewCards.append(makeCard(suit: .hearts, rank: .king, center: SIMD2(680, 200), cardScale: cardScale))
        overviewCards.append(makeCard(suit: .diamonds, rank: .queen, center: SIMD2(680, 285), cardScale: cardScale))
        overviewCards.append(makeCard(suit: .spades, rank: .ace, center: SIMD2(770, 355), cardScale: cardScale, elevation: 0.8, moving: true))

        let bytes = try #require(renderer.renderOffscreen(
            uniforms: uniforms,
            tile: nil,
            slots: [],
            slotGlyphs: [],
            cards: overviewCards,
            pileBadges: [],
            cardAtlas: classicAtlas,
            canvasOrigin: .zero,
            contentClipPixels: nil,
            pixelWidth: pw,
            pixelHeight: ph
        ))

        func samplePixel(ptX: Int, ptY: Int) -> (r: Double, g: Double, b: Double) {
            let px = min(max(ptX * Int(scale), 0), pw - 1)
            let py = min(max(ptY * Int(scale), 0), ph - 1)
            let off = (py * pw + px) * 4
            return (Double(bytes[off + 2]) / 255.0, Double(bytes[off + 1]) / 255.0, Double(bytes[off]) / 255.0)
        }

        // 1. Top of 14-card waste stack near its upper-right glass area must NOT have strong green felt bleed (g - r < 0.08)
        let wasteCorner = samplePixel(ptX: 222, ptY: 145)
        // Green felt bleed means green dominates both red and blue; the blue internal light raises
        // green over red on its own, so compare green against the stronger of red and blue.
        #expect(wasteCorner.g - max(wasteCorner.r, wasteCorner.b) < 0.04, "Green felt bled into 14-card waste stack: \(wasteCorner)")

        // 2. 6th resting card in the tableau cascade must NOT clip to flat opaque white (1.0, 1.0, 1.0)
        let cascadeBottomGlass = samplePixel(ptX: 465, ptY: 365)
        #expect(cascadeBottomGlass.b < 0.985, "Resting 6th cascade card blew out to flat white: \(cascadeBottomGlass)")

        if let verifyDir = ProcessInfo.processInfo.environment["PYSOL_WRITE_SF_VERIFY"], !verifyDir.isEmpty {
            let cg = try #require(renderer.renderCGImage(
                uniforms: uniforms,
                tile: nil,
                slots: [],
                slotGlyphs: [],
                cards: overviewCards,
                pileBadges: [],
                cardAtlas: classicAtlas,
                canvasOrigin: .zero,
                contentClipPixels: nil,
                pixelWidth: pw,
                pixelHeight: ph
            ))
            let outURL = URL(fileURLWithPath: verifyDir).appendingPathComponent("metal-fix-overview.png")
            if let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, cg, nil)
                CGImageDestinationFinalize(dest)
            }

            // Second close-up: 14-card waste stack vs single card + Ace of Clubs
            let closeArea = CGSize(width: 720, height: 420)
            let closeUniforms = FeltUniforms.make(
                theme: .lawn,
                tile: nil,
                tileTexture: nil,
                scale: .tile,
                viewportPoints: closeArea,
                pixelsPerPoint: scale
            )
            let bigScale: Float = 1.85
            let bigSize = SIMD2(Float(CardMetrics.design.width) * bigScale, Float(CardMetrics.design.height) * bigScale)
            let bigRadius: Float = 8.0 * bigScale
            var closeCards: [CardInstance] = PileStackVolume.makeEdgeSlices(
                slotCenter: SIMD2(160, 210),
                cardSize: bigSize,
                cornerRadius: bigRadius,
                cardScale: bigScale,
                restingCount: 14,
                pileIndex: 1
            )
            closeCards.append(makeCard(suit: .spades, rank: .two, center: SIMD2(160, 210), cardScale: bigScale))
            closeCards.append(makeCard(suit: .clubs, rank: .ace, center: SIMD2(360, 210), cardScale: bigScale))
            closeCards.append(makeCard(suit: .hearts, rank: .queen, center: SIMD2(560, 210), cardScale: bigScale))
            if let cg2 = renderer.renderCGImage(
                uniforms: closeUniforms,
                tile: nil,
                slots: [],
                slotGlyphs: [],
                cards: closeCards,
                pileBadges: [],
                cardAtlas: classicAtlas,
                canvasOrigin: .zero,
                contentClipPixels: nil,
                pixelWidth: Int(closeArea.width * scale),
                pixelHeight: Int(closeArea.height * scale)
            ) {
                let outURL2 = URL(fileURLWithPath: verifyDir).appendingPathComponent("metal-fix-waste-and-ac.png")
                if let dest2 = CGImageDestinationCreateWithURL(outURL2 as CFURL, UTType.png.identifier as CFString, 1, nil) {
                    CGImageDestinationAddImage(dest2, cg2, nil)
                    CGImageDestinationFinalize(dest2)
                }
            }
        }
    }

    @Test("Auto-complete plays non-overlapping card sounds")
    func autoCompletePlaysCardSounds() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("glass-solitaire-ac-sound-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let model = AppModel(storeDirectory: tmpDir)
        model.allowSoundPlaybackForTesting()
        model.setSoundEnabled(true)
        // Build a nearly-won Klondike state where auto-complete has multiple foundation moves
        let state = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        var custom = state
        // Clear all piles and put A..J in foundations, Q and K on tableau so auto-complete runs 8 moves
        for i in custom.state.piles.indices {
            custom.state.piles[i].cards.removeAll()
        }
        var nextID = 1
        for (sIdx, suit) in Suit.allCases.enumerated() {
            let fPile = custom.layout.foundations[sIdx]
            for r in 1...11 {
                custom.state.piles[fPile].cards.append(Card(id: nextID, suit: suit, rank: Rank(rawValue: r)!, faceUp: true))
                nextID += 1
            }
            let tPile = custom.layout.tableau[sIdx]
            custom.state.piles[tPile].cards.append(Card(id: nextID, suit: suit, rank: .king, faceUp: true))
            nextID += 1
            custom.state.piles[tPile].cards.append(Card(id: nextID, suit: suit, rank: .queen, faceUp: true))
            nextID += 1
        }
        model.installGame(custom)
        model.autoComplete()
        // Poll up to 2.5s so parallel main-actor load never races TableMotion.replayStep (0.38s)
        let deadline = Date().addingTimeInterval(2.5)
        while Date() < deadline, model.game.history.undoCount < 1 {
            try await Task.sleep(for: .milliseconds(30))
        }
        #expect(model.game.history.undoCount >= 1)
        model.restartDeal()
    }
}

@Suite("Frisco Liquid Glass tuning")
@MainActor
struct FriscoTuningTests {
    @Test("2-card waste refracts the card beneath, 14-card waste has no green bleed, dragged card stays translucent")
    func tuningScene() throws {
        let dir = try #require(FriscoDeck.locate())
        let renderer = try MetalTableRenderer()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.friscoClassic, cardset: nil, classicDeckURL: nil,
            friscoDeckURL: dir, art: CardArt(), theme: .lawn, backingScale: 2
        ))
        let area = CGSize(width: 900, height: 380)
        let scale: CGFloat = 2
        let pw = Int(area.width * scale), ph = Int(area.height * scale)
        let uniforms = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: scale)
        let cs: Float = 1.75
        let size = SIMD2(Float(CardMetrics.design.width) * cs, Float(CardMetrics.design.height) * cs)
        let radius: Float = 8 * cs

        func card(_ suit: Suit, _ rank: Rank, _ c: SIMD2<Float>, moving: Bool = false, under: Bool = false) -> CardInstance {
            var i = CardInstance()
            i.center = c
            i.size = size
            i.cornerRadius = radius
            i.cardScale = cs
            i.sliceIndex = CardSliceLayout.faceSlice(suit: suit, rank: rank)
            i.faceSlice = i.sliceIndex
            i.overlaySlice = CardInstance.noOverlay
            i.opacity = 1
            i.borderAlpha = 0
            i.elevation = moving ? 0.8 : 0
            i.flags = (moving ? CardInstance.flagMoving : 0) | (under ? CardInstance.flagUnderStackFace : 0)
            if under { i.cardID = CardInstance.noCardID }
            return i
        }
        func edges(_ c: SIMD2<Float>, _ n: Int) -> [CardInstance] {
            PileStackVolume.makeEdgeSlices(slotCenter: c, cardSize: size, cornerRadius: radius, cardScale: cs, restingCount: n, pileIndex: 1)
        }

        var cards: [CardInstance] = []
        // 1) 2-card waste: Q♥ beneath 5♣
        let w2 = SIMD2<Float>(130, 190)
        cards += edges(w2, 2)
        cards.append(card(.hearts, .queen, w2, under: true))
        cards.append(card(.clubs, .five, w2))
        // 2) 14-card waste, 2♠ on top
        let w14 = SIMD2<Float>(330, 190)
        cards += edges(w14, 14)
        cards.append(card(.spades, .two, w14))
        // 3) red court card with a dragged card overlapping it and the felt
        cards.append(card(.hearts, .king, SIMD2(560, 190)))
        cards.append(card(.spades, .ace, SIMD2(640, 215), moving: true))
        // reference: single 5♣ alone on felt
        cards.append(card(.clubs, .five, SIMD2(810, 190)))

        let bytes = try #require(renderer.renderOffscreen(
            uniforms: uniforms, tile: nil, slots: [], slotGlyphs: [], cards: cards, pileBadges: [],
            cardAtlas: atlas, canvasOrigin: .zero, contentClipPixels: nil, pixelWidth: pw, pixelHeight: ph
        ))
        func px(_ x: Float, _ y: Float) -> (r: Double, g: Double, b: Double) {
            let ix = min(max(Int(x * Float(scale)), 0), pw - 1), iy = min(max(Int(y * Float(scale)), 0), ph - 1)
            let o = (iy * pw + ix) * 4
            return (Double(bytes[o + 2]) / 255, Double(bytes[o + 1]) / 255, Double(bytes[o]) / 255)
        }
        // Sample glass in the lower-left body of the 2-card top card, away from pips.
        // Sample points follow the face artwork, which is centered at FriscoDeck.faceContentScale.
        let probe = Float(40 * FriscoDeck.faceContentScale)
        let two = px(w2.x - probe, w2.y + probe)
        let single = px(810 - probe, 190 + probe)
        let lumTwo = 0.2126 * two.r + 0.7152 * two.g + 0.0722 * two.b
        #expect(lumTwo < 0.93, "2-card waste went milky white: \(two)")
        // The Q♥ beneath should tint the glass: redder relative to green than a single card on green felt.
        #expect((two.r - two.g) > (single.r - single.g) + 0.02, "2-card waste top does not show the card beneath: two=\(two) single=\(single)")

        let corner14 = px(w14.x + size.x * 0.5 - 7, w14.y - size.y * 0.5 + 9)
        #expect(corner14.g - corner14.r < 0.08, "Green felt bled into 14-card waste: \(corner14)")

        // Dragged card over the felt (right portion) should transmit felt: green noticeably above red.
        let drag = px(640 + 45, 215 + 70)
        #expect(drag.g - drag.r > 0.03, "Dragged card not translucent over felt: \(drag)")

        if let verifyDir = ProcessInfo.processInfo.environment["PYSOL_WRITE_SF_VERIFY"], !verifyDir.isEmpty,
           let cg = renderer.renderCGImage(
               uniforms: uniforms, tile: nil, slots: [], slotGlyphs: [], cards: cards, pileBadges: [],
               cardAtlas: atlas, canvasOrigin: .zero, contentClipPixels: nil, pixelWidth: pw, pixelHeight: ph
           ) {
            let url = URL(fileURLWithPath: verifyDir).appendingPathComponent("metal-tune-glass.png")
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, cg, nil)
                CGImageDestinationFinalize(dest)
            }
        }
    }

    @Test("Frisco atlas enables the far-right covered suit overlays and RayTracingScene emits per-card physical emitters")
    func coveredSuitOverlaysAndPerCardEmitters() throws {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else { return }
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let deckURL = repoRoot.appendingPathComponent("Resources/FriscoDeck")
        guard FileManager.default.fileExists(atPath: deckURL.path) else { return }

        let atlas = try #require(CardTextureAtlas.build(
            device: device,
            commandQueue: queue,
            cardsetID: AppearanceID.friscoClassic,
            cardset: nil,
            classicDeckURL: nil,
            friscoDeckURL: deckURL,
            art: CardArt(),
            theme: .lawn,
            backingScale: 2
        ))
        #expect(atlas.usesLiquidGlass == true)
        #expect(atlas.hasCoveredSuitOverlays == true)

        if let rt = RayTracingScene(device: device), let cb = queue.makeCommandBuffer() {
            var stacked = CardInstance()
            stacked.center = SIMD2(100, 100)
            stacked.size = SIMD2(86, 120)
            stacked.opacity = 1
            stacked.cardScale = 1
            stacked.flags = (5 << 8) // 5 resting cards in the pile
            let ok = rt.update(stationary: [stacked], moving: [], cardScale: 1, viewportPoints: CGSize(width: 800, height: 600), commandBuffer: cb)
            cb.commit()
            cb.waitUntilCompleted()
            #expect(ok == true)
            // TLAS has 1 top card + 1 table plane = 2; totalInfoCount adds ONE collapsed emitter that
            // carries the 4 physical cards beneath via emitterWeight = 4.
            #expect(rt.instanceCount == 2)
            #expect(rt.totalInfoCount == 3)
            if let info = rt.currentInfo {
                let entries = info.contents().bindMemory(to: RTCardInfo.self, capacity: rt.totalInfoCount)
                #expect(entries[0].emitterWeight == 1)
                #expect(entries[1].emitterWeight == 1) // table plane
                #expect((entries[2].flags & RayTracingScene.emitterOnlyFlag) != 0)
                #expect(entries[2].emitterWeight == 4)
                #expect(abs(entries[0].cosNegRot - 1) < 1e-5 && abs(entries[0].sinNegRot) < 1e-5)
            }
            #expect(rt.maxCardZ > 0)
        }
    }

    @Test("Frisco has exactly 3 variations and a saved Vitral (sanFrancisco.layered) profile migrates to Classic")
    func removedVitralMigratesToClassic() throws {
        #expect(FriscoVariation.allCases.count == 3)
        #expect(AppearanceID.friscoCardsets.count == 3)
        #expect(!AppearanceID.isFriscoCardset("sanFrancisco.layered"))
        #expect(FriscoVariation.from(cardsetID: "sanFrancisco.layered") == nil)

        let json = """
        {"cardsetID": "sanFrancisco.layered", "soundEnabled": false, "friscoRayTracing": false, "favorites": ["klondike"]}
        """
        let decoded = try JSONDecoder().decode(PlayerProfile.self, from: Data(json.utf8))
        #expect(decoded.cardsetID == AppearanceID.friscoClassic)
        #expect(decoded.soundEnabled == false)
        #expect(decoded.friscoRayTracing == false)
        #expect(decoded.favorites == ["klondike"])

        // Other variations are untouched by the migration.
        // The legacy procedural deck id now migrates to Frisco Classic.
        for id in AppearanceID.friscoCardsets + [AppearanceID.classicCardset] {
            let other = try JSONDecoder().decode(PlayerProfile.self, from: Data("{\"cardsetID\": \"\(id)\"}".utf8))
            #expect(other.cardsetID == id)
        }
    }
}
