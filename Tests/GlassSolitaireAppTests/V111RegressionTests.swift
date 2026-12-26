import AppKit
import Foundation
import Metal
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite("Glass Solitaire v1.1.1 Headless Regressions")
struct V111RegressionTests {
    private static func makeFriscoAtlas(renderer: MetalTableRenderer, theme: FeltTheme = .itanhaem) throws -> CardTextureAtlas {
        let dir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/FriscoDeck")
        return try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.friscoClassic,
            cardset: nil,
            classicDeckURL: nil,
            friscoDeckURL: dir,
            art: CardArt(),
            theme: theme,
            backingScale: 2.0
        ))
    }

    private static func meanLuminance(bytes: [UInt8], width: Int, height: Int, rectPx: (x0: Int, y0: Int, x1: Int, y1: Int)) -> Double {
        let x0 = max(0, min(width - 1, rectPx.x0))
        let x1 = max(x0 + 1, min(width, rectPx.x1))
        let y0 = max(0, min(height - 1, rectPx.y0))
        let y1 = max(y0 + 1, min(height, rectPx.y1))
        var sum = 0.0
        var count = 0
        for y in y0..<y1 {
            let row = y * width * 4
            for x in x0..<x1 {
                let idx = row + x * 4
                let b = Double(bytes[idx]) / 255.0
                let g = Double(bytes[idx + 1]) / 255.0
                let r = Double(bytes[idx + 2]) / 255.0
                sum += 0.2126 * r + 0.7152 * g + 0.0722 * b
                count += 1
            }
        }
        return count > 0 ? sum / Double(count) : 0
    }

    // MARK: - Item 1: Upper-half & cross-pile Z-order regression tests

    @Test func draggedCardStaysAboveUpperAndLowerHalfOfOtherPiles() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("v111-zorder-\(UUID().uuidString)", isDirectory: true)
        let model = AppModel(storeDirectory: dir)
        defer { try? FileManager.default.removeItem(at: dir) }
        model.cancelSolverSearch()
        let area = CGSize(width: 1100, height: 800)
        model.updateTableArea(area)

        let geometry = model.layout(in: area)
        let tableauPiles = model.game.layout.tableau
        #expect(tableauPiles.count >= 3)

        // Pick top card from tableau column 0 and hover it over column 2's top card (upper half & lower half).
        let sourcePile = tableauPiles[0]
        let targetPile = tableauPiles[2]
        let sourceFrame = try #require(geometry.cards.last { $0.pile == sourcePile })
        let targetFrame = try #require(geometry.cards.last { $0.pile == targetPile })

        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 1.0

        for (label, dyOffset) in [("upper-half", CGFloat(-28)), ("lower-half", CGFloat(28))] {
            let translation = CGSize(
                width: targetFrame.rect.midX - sourceFrame.rect.midX,
                height: (targetFrame.rect.midY + dyOffset) - sourceFrame.rect.midY
            )
            model.updateDrag(frame: sourceFrame, translation: translation)
            let updated = model.layout(in: area)

            var instances: [CardInstance] = []
            var cardPiles: [Int32: Int] = [:]
            for frame in updated.cards {
                let held = model.isDragged(frame)
                let offset = model.presentationOffset(for: frame)
                var inst = CardInstance(
                    center: SIMD2(Float(frame.rect.midX + offset.width), Float(frame.rect.midY + offset.height)),
                    size: SIMD2(Float(frame.rect.width), Float(frame.rect.height)),
                    elevation: held ? 1 : 0,
                    cornerRadius: 8,
                    sliceIndex: 0,
                    cardScale: 1,
                    flags: held ? (CardInstance.flagHeld | CardInstance.flagMoving) : 0,
                    cardID: Int32(frame.cardID),
                    faceSlice: 0
                )
                if held { inst.stackIndex = 0 }
                cardPiles[inst.cardID] = frame.pile
                instances.append(inst)
            }
            // Sort held cards last, matching TableView's CardStacking.flight ordering.
            instances.sort { lhs, rhs in
                let lm = (lhs.flags & CardInstance.flagMoving) != 0
                let rm = (rhs.flags & CardInstance.flagMoving) != 0
                return !lm && rm
            }
            var scene = MetalTableScene(cards: instances)
            scene.cardPiles = cardPiles
            scene.dealSerial = 1

            // Step several frames while hovering so any liftLandedCascadeChildren promotion would trigger.
            var out: [CardInstance] = []
            for _ in 0..<5 {
                t += 1.0 / 60.0
                out = engine.step(scene: scene, at: t)
            }

            let heldIdx = try #require(out.firstIndex { $0.cardID == Int32(sourceFrame.cardID) })
            let targetIdx = try #require(out.firstIndex { $0.cardID == Int32(targetFrame.cardID) })
            #expect(heldIdx > targetIdx, "Held card passed behind stationary card during \(label) hover (held=\(heldIdx), target=\(targetIdx))")
            #expect((out[targetIdx].flags & CardInstance.flagDrawWithMoving) == 0, "Stationary card in another pile must never get flagDrawWithMoving during \(label) hover")
        }
    }

    @Test func cardFlyingToFoundationStaysAboveTableauColumnDirectlyBelow() throws {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        let colX: Float = 320
        let foundationY: Float = 110
        let tableauY: Float = 270
        let size = SIMD2<Float>(86, 124)

        let tabCard1 = CardInstance(center: SIMD2(colX, tableauY), size: size, cornerRadius: 8, sliceIndex: 1, cardScale: 1, flags: 0, cardID: 10, faceSlice: 1)
        let tabCard2 = CardInstance(center: SIMD2(colX, tableauY + 30), size: size, cornerRadius: 8, sliceIndex: 2, cardScale: 1, flags: 0, cardID: 11, faceSlice: 2)
        let flyingStart = CardInstance(center: SIMD2(colX + 200, tableauY + 60), size: size, cornerRadius: 8, sliceIndex: 3, cardScale: 1, flags: 0, cardID: 20, faceSlice: 3)

        var s0 = MetalTableScene(cards: [tabCard1, tabCard2, flyingStart])
        s0.cardPiles = [10: 6, 11: 6, 20: 7]
        s0.dealSerial = 1
        _ = engine.step(scene: s0, at: 1.0)

        // Card 20 now flies to Foundation (pile 2) directly above Tableau column (pile 6) at identical X!
        let flyingToFoundation = CardInstance(center: SIMD2(colX, foundationY), size: size, cornerRadius: 8, sliceIndex: 3, cardScale: 1, flags: CardInstance.flagMoving, cardID: 20, faceSlice: 3)
        var s1 = MetalTableScene(cards: [tabCard1, tabCard2, flyingToFoundation])
        s1.cardPiles = [10: 6, 11: 6, 20: 2]
        s1.dealSerial = 1

        let out = engine.step(scene: s1, at: 1.0 + 1.0 / 60.0)
        let flyIdx = try #require(out.firstIndex { $0.cardID == 20 })
        let t1Idx = try #require(out.firstIndex { $0.cardID == 10 })
        let t2Idx = try #require(out.firstIndex { $0.cardID == 11 })
        #expect(flyIdx > t1Idx && flyIdx > t2Idx, "Card flying to foundation must draw above tableau column directly below it")
        #expect((out[t1Idx].flags & CardInstance.flagDrawWithMoving) == 0)
        #expect((out[t2Idx].flags & CardInstance.flagDrawWithMoving) == 0)
    }

    // MARK: - Item 2: Stock/Waste 1-frame luminance flash regression tests

    @Test func stockToWasteDealAndRecycleHaveNoLuminanceFlash() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let renderer = try MetalTableRenderer(device: device)
        guard renderer.supportsRayTracing else { return }
        let atlas = try Self.makeFriscoAtlas(renderer: renderer)
        let glass = GlassAppearance(glow: .goldenGate, rayTracing: true)

        let pw = 1000
        let ph = 600
        let pts = CGSize(width: 500, height: 300)
        let uniforms = FeltUniforms.make(theme: .itanhaem, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: pts, pixelsPerPoint: 2)

        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        let stock = SIMD2<Float>(120, 150)
        let waste = SIMD2<Float>(260, 150)
        let cardSize = SIMD2<Float>(86, 124)
        let stockRect = (x0: Int((stock.x - 43) * 2), y0: Int((stock.y - 62) * 2), x1: Int((stock.x + 43) * 2), y1: Int((stock.y + 62) * 2))
        let wasteRect = (x0: Int((waste.x - 43) * 2), y0: Int((waste.y - 62) * 2), x1: Int((waste.x + 43) * 2), y1: Int((waste.y + 62) * 2))

        func makeScene(stockCount: Int, wasteCount: Int, mover: (id: Int32, dst: SIMD2<Float>, slice: UInt32, face: UInt32, spawn: CardSpawnTransition?)?) -> MetalTableScene {
            var cards: [CardInstance] = []
            for var e in PileStackVolume.makeEdgeSlices(slotCenter: stock, cardSize: cardSize, cornerRadius: 8, cardScale: 1, restingCount: stockCount, pileIndex: 0) {
                e.flags |= CardInstance.flagGlassEdge
                e.motionPad = Float(stockCount)
                cards.append(e)
            }
            if stockCount > 0 {
                cards.append(CardInstance(center: stock, size: cardSize, cornerRadius: 8, sliceIndex: CardSliceLayout.backSlice, cardScale: 1, flags: 0, cardID: 1, faceSlice: 0, flipAngle: .pi))
            }
            for var e in PileStackVolume.makeEdgeSlices(slotCenter: waste, cardSize: cardSize, cornerRadius: 8, cardScale: 1, restingCount: wasteCount, pileIndex: 1) {
                e.flags |= CardInstance.flagGlassEdge
                e.motionPad = Float(wasteCount)
                cards.append(e)
            }
            if wasteCount > 0 {
                cards.append(CardInstance(center: waste, size: cardSize, cornerRadius: 8, sliceIndex: 5, cardScale: 1, flags: 0, cardID: 2, faceSlice: 5))
            }
            if let mover {
                cards.append(CardInstance(center: mover.dst, size: cardSize, cornerRadius: 8, sliceIndex: mover.slice, cardScale: 1, flags: CardInstance.flagMoving, cardID: mover.id, faceSlice: mover.face))
            }
            var s = MetalTableScene(cards: cards)
            s.glassAppearance = glass
            s.dealSerial = 1
            if let mover, let spawn = mover.spawn {
                s.spawnTransitions[mover.id] = spawn
            }
            return s
        }

        // Resting baseline
        var t: CFTimeInterval = 1.0
        let restOut = engine.step(scene: makeScene(stockCount: 20, wasteCount: 4, mover: nil), at: t)
        let b0 = try #require(renderer.renderOffscreen(uniforms: uniforms, tile: nil, cards: restOut, cardAtlas: atlas, pixelWidth: pw, pixelHeight: ph, glass: glass))
        let baseStockLum = Self.meanLuminance(bytes: b0, width: pw, height: ph, rectPx: stockRect)
        let baseWasteLum = Self.meanLuminance(bytes: b0, width: pw, height: ph, rectPx: wasteRect)

        // (a) Stock -> Waste deal
        var maxStockSpike = 0.0
        var maxWasteSpike = 0.0
        for f in 1...20 {
            t += 1.0 / 60.0
            let spawn = f == 1 ? CardSpawnTransition(origin: stock, faceDown: true) : nil
            let out = engine.step(scene: makeScene(stockCount: 19, wasteCount: 4, mover: (100, waste, 10, 10, spawn)), at: t)
            let b = try #require(renderer.renderOffscreen(uniforms: uniforms, tile: nil, cards: out, cardAtlas: atlas, pixelWidth: pw, pixelHeight: ph, glass: glass))
            let sLum = Self.meanLuminance(bytes: b, width: pw, height: ph, rectPx: stockRect)
            let wLum = Self.meanLuminance(bytes: b, width: pw, height: ph, rectPx: wasteRect)
            maxStockSpike = max(maxStockSpike, sLum - baseStockLum)
            maxWasteSpike = max(maxWasteSpike, wLum - baseWasteLum)
        }
        #expect(maxStockSpike < 0.025, "Stock->Waste deal produced a luminance flash on stock (spike=\(maxStockSpike))")
        #expect(maxWasteSpike < 0.035, "Stock->Waste deal produced a luminance flash on waste (spike=\(maxWasteSpike))")

        // (b) Waste -> Stock recycle / Undo return
        var maxReturnSpike = 0.0
        for f in 1...20 {
            t += 1.0 / 60.0
            let spawn = f == 1 ? CardSpawnTransition(origin: waste, faceDown: false) : nil
            let out = engine.step(scene: makeScene(stockCount: 19, wasteCount: 3, mover: (101, stock, CardSliceLayout.backSlice, 10, spawn)), at: t)
            let b = try #require(renderer.renderOffscreen(uniforms: uniforms, tile: nil, cards: out, cardAtlas: atlas, pixelWidth: pw, pixelHeight: ph, glass: glass))
            let sLum = Self.meanLuminance(bytes: b, width: pw, height: ph, rectPx: stockRect)
            maxReturnSpike = max(maxReturnSpike, sLum - baseStockLum)
        }
        #expect(maxReturnSpike < 0.025, "Waste->Stock return/undo produced a luminance flash on stock (spike=\(maxReturnSpike))")
    }

    // MARK: - Item 3: Ink mask / AA smoothness verification

    @Test func friscoCardFacesRenderCrisplyAtStandardAndFillScale() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let renderer = try MetalTableRenderer(device: device)
        let atlas = try Self.makeFriscoAtlas(renderer: renderer)
        let glass = GlassAppearance(glow: .goldenGate, rayTracing: renderer.supportsRayTracing)

        for scale in [Float(1.0), Float(1.65)] {
            let pw = 800, ph = 500
            let pts = CGSize(width: 400, height: 250)
            let uniforms = FeltUniforms.make(theme: .itanhaem, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: pts, pixelsPerPoint: 2)
            let w = 86 * scale, h = 124 * scale
            let cards = [
                CardInstance(center: SIMD2(110, 125), size: SIMD2(w, h), cornerRadius: 8 * scale, sliceIndex: CardSliceLayout.faceSlice(suit: .spades, rank: .ace), cardScale: scale, cardID: 1, faceSlice: CardSliceLayout.faceSlice(suit: .spades, rank: .ace)),
                CardInstance(center: SIMD2(210, 125), size: SIMD2(w, h), cornerRadius: 8 * scale, sliceIndex: CardSliceLayout.faceSlice(suit: .hearts, rank: .jack), cardScale: scale, cardID: 2, faceSlice: CardSliceLayout.faceSlice(suit: .hearts, rank: .jack)),
                CardInstance(center: SIMD2(310, 125), size: SIMD2(w, h), cornerRadius: 8 * scale, sliceIndex: CardSliceLayout.faceSlice(suit: .clubs, rank: .king), cardScale: scale, cardID: 3, faceSlice: CardSliceLayout.faceSlice(suit: .clubs, rank: .king))
            ]
            let bytes = try #require(renderer.renderOffscreen(uniforms: uniforms, tile: nil, cards: cards, cardAtlas: atlas, pixelWidth: pw, pixelHeight: ph, glass: glass))
            // Verify non-empty crisp contrast inside the Ace of Spades face region (dark ink vs luminous glass)
            var minL = 1.0, maxL = 0.0
            for y in 160..<340 {
                for x in 140..<300 {
                    let i = (y * pw + x) * 4
                    let l = 0.2126 * Double(bytes[i + 2]) / 255.0 + 0.7152 * Double(bytes[i + 1]) / 255.0 + 0.0722 * Double(bytes[i]) / 255.0
                    minL = min(minL, l)
                    maxL = max(maxL, l)
                }
            }
            #expect(maxL - minL > 0.35, "Card face at scale \(scale) lost ink/glass contrast (min=\(minL), max=\(maxL))")
        }
    }

    // MARK: - Item 4: 60 fps RT optimization at Fill & Full Screen resolutions

    @Test func rayTracingSustains60FPSAtFillAndFullScreenResolutions() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let renderer = try MetalTableRenderer(device: device)
        guard renderer.supportsRayTracing else { return }
        let atlas = try Self.makeFriscoAtlas(renderer: renderer)
        let glass = GlassAppearance(glow: .goldenGate, rayTracing: true)

        func makeScene(viewportPoints: CGSize, dragOffset: SIMD2<Float>) -> ([SlotInstance], [CardInstance]) {
            let w: Float = 92, h: Float = 132, gap: Float = 18, cols = 7
            let totalW = Float(cols) * w + Float(cols - 1) * gap
            let startX = (Float(viewportPoints.width) - totalW) * 0.5 + w * 0.5
            let topY: Float = 110, tabY: Float = topY + h + 28
            var slots: [SlotInstance] = []
            var cards: [CardInstance] = []
            var id: Int32 = 1
            for c in 0..<cols where c != 2 {
                slots.append(SlotInstance(center: SIMD2(startX + Float(c) * (w + gap), topY), size: SIMD2(w, h), cornerRadius: 10))
            }
            let stockCenter = SIMD2<Float>(startX, topY)
            for var edge in PileStackVolume.makeEdgeSlices(slotCenter: stockCenter, cardSize: SIMD2(w, h), cornerRadius: 10, cardScale: w / 86, restingCount: 20, pileIndex: 0) {
                edge.flags |= CardInstance.flagGlassEdge
                edge.motionPad = 20
                cards.append(edge)
            }
            cards.append(CardInstance(center: stockCenter, size: SIMD2(w, h), cornerRadius: 10, sliceIndex: CardSliceLayout.backSlice, cardScale: w / 86, flags: 0, cardID: id, faceSlice: 0, flipAngle: .pi))
            id += 1
            for c in 0..<cols {
                let x = startX + Float(c) * (w + gap)
                for row in 0..<(c + 2) {
                    let y = tabY + Float(row) * 28
                    let faceUp = row >= max(0, c - 1)
                    let slice: UInt32 = faceUp ? UInt32((c * 7 + row) % 52) : CardSliceLayout.backSlice
                    cards.append(CardInstance(center: SIMD2(x, y), size: SIMD2(w, h), cornerRadius: 10, sliceIndex: slice, cardScale: w / 86, flags: 0, cardID: id, faceSlice: UInt32((c * 7 + row) % 52), flipAngle: faceUp ? 0 : .pi))
                    id += 1
                }
            }
            let dragBase = SIMD2<Float>(Float(viewportPoints.width) * 0.5, Float(viewportPoints.height) * 0.45) + dragOffset
            for k in 0..<3 {
                cards.append(CardInstance(center: dragBase + SIMD2(0, Float(k) * 30), size: SIMD2(w, h), elevation: 1.0, rotationZ: 0.035, scaleX: 1.04, scaleY: 1.04, cornerRadius: 10, sliceIndex: UInt32(30 + k), cardScale: w / 86, flags: CardInstance.flagMoving | CardInstance.flagHeld, cardID: id, faceSlice: UInt32(30 + k), stackIndex: Int32(k)))
                id += 1
            }
            return (slots, cards)
        }

        for (label, pw, ph) in [("2560x1664", 2560, 1664), ("2880x1864", 2880, 1864)] {
            let pts = CGSize(width: CGFloat(pw) / 2.0, height: CGFloat(ph) / 2.0)
            let uniforms = FeltUniforms.make(theme: .itanhaem, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: pts, pixelsPerPoint: 2)
            let hitsBefore = renderer.stationaryCacheHits
            var times: [Double] = []
            for frame in 0..<12 {
                let (slots, cards) = makeScene(viewportPoints: pts, dragOffset: SIMD2(Float(frame) * 14 - 80, sin(Float(frame) * 0.5) * 30))
                let res = try #require(renderer.renderOffscreenTimed(uniforms: uniforms, tile: nil, slots: slots, cards: cards, cardAtlas: atlas, pixelWidth: pw, pixelHeight: ph, glass: glass, readPixels: false))
                if frame >= 2 { times.append(res.gpuMs) }
            }
            let avg = times.reduce(0, +) / Double(times.count)
            let hits = renderer.stationaryCacheHits - hitsBefore
            print(String(format: "PERF_RT %@: avg=%.2f ms max=%.2f ms cacheHits=%d", label, avg, times.max() ?? 0, hits))
            #expect(hits >= 10, "RT stationary cache should hit on consecutive drag frames at \(label)")
            #expect(avg < 10.0, "RT drag GPU time at \(label) exceeded 10 ms target (avg=\(avg) ms)")
        }
    }

    // MARK: - Item 5: Fullscreen sidebar native chrome policy

    @Test func fullscreenChromePolicyHidesToolbarAndRemovesSeparators() {
        #expect(FullscreenChromePolicy.titlebarSeparatorStyle(inFullScreen: true) == .none)
        #expect(FullscreenChromePolicy.titlebarSeparatorStyle(inFullScreen: false) == .automatic)
        #expect(FullscreenChromePolicy.titlebarSeparatorStyle(inFullScreen: false, windowed: .line) == .line)
        #expect(FullscreenChromePolicy.toolbarIsVisible(inFullScreen: true, windowed: true) == false)
        #expect(FullscreenChromePolicy.toolbarIsVisible(inFullScreen: true, windowed: false) == false)
        #expect(FullscreenChromePolicy.toolbarIsVisible(inFullScreen: false, windowed: true) == true)
        #expect(FullscreenChromePolicy.toolbarIsVisible(inFullScreen: false, windowed: false) == false)
        #expect(FullscreenChromePolicy.splitViewItemTitlebarSeparatorStyle(inFullScreen: true) == .none)
        #expect(FullscreenChromePolicy.splitViewItemTitlebarSeparatorStyle(inFullScreen: false) == .automatic)
    }

    // MARK: - Deep waste pile is not treated as a vertical cascade

    @Test(arguments: ["klondike", "klondike-draw3"])
    func deepKlondikeWasteNeverLiftsBuriedWasteCards(game: String) async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("v111-deep-waste-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        model.cancelSolverSearch()
        model.reduceMotionOverride = false
        model.installGame(try #require(GameCatalog.make(id: game, dealNumber: 1)))
        let area = CGSize(width: 1200, height: 820)
        model.updateTableArea(area)
        model.clearFlight()

        let waste = try #require(model.game.layout.waste.first)
        let talon = try #require(model.game.layout.talon.first)
        let wasteSlot = try #require(model.layout(in: area).slots.first { $0.pile == waste }).rect
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 1
        _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)

        // Waste cards and cards dealt from the stock rest on the waste row (Draw 3 fans them sideways).
        func onWasteRow(_ c: CardInstance) -> Bool {
            c.cardID != CardInstance.noCardID && abs(CGFloat(c.center.y) - wasteSlot.midY) < wasteSlot.height * 0.5
                && CGFloat(c.center.x) >= wasteSlot.minX - wasteSlot.width * 0.5
        }

        var deepDeals = 0
        var flightFrames = 0
        var checkedCards = 0
        var violations: [String] = []
        for deal in 1...40 {
            if model.game.state.piles[talon].cards.isEmpty { break }
            let wasteBefore = model.game.state.piles[waste].cards.count
            model.dealStock()
            let deadline = Date().addingTimeInterval(4)
            var sawFlight = false
            while Date() < deadline {
                try await Task.sleep(for: .milliseconds(8))
                t += 1.0 / 60.0
                let scene = TableCanvas.buildMetalScene(model: model, area: area)
                let out = engine.step(scene: scene, at: t)
                let dealt = Set(model.stockDealIDs.map { Int32($0) })
                let flyingDealt = out.filter { dealt.contains($0.cardID) && ($0.flags & CardInstance.flagMoving) != 0 }
                if !flyingDealt.isEmpty { sawFlight = true }
                if wasteBefore >= 16 {
                    if !flyingDealt.isEmpty { flightFrames += 1 }
                    var restY: [Int32: Float] = [:]
                    for card in scene.cards where card.cardID != CardInstance.noCardID { restY[card.cardID] = card.center.y }
                    // Draw order is the array order: a later index paints on top.
                    let topFlying = flyingDealt.compactMap { f in out.firstIndex { $0.cardID == f.cardID } }.max()
                    for (index, card) in out.enumerated() where onWasteRow(card) && !dealt.contains(card.cardID) {
                        checkedCards += 1
                        if (card.flags & CardInstance.flagDrawWithMoving) != 0 {
                            // Legitimate only for a card resting strictly below a moving card of a vertical cascade.
                            let below = flyingDealt.contains { m in
                                guard let yc = restY[card.cardID], let ym = restY[m.cardID] else { return false }
                                return yc > ym + 0.5
                            }
                            if !below { violations.append("deal \(deal): waste card \(card.cardID) lifted") }
                        }
                        if let topFlying, !flyingDealt.isEmpty, index > topFlying, (card.flags & CardInstance.flagMoving) == 0 {
                            violations.append("deal \(deal): resting waste card \(card.cardID) painted above the incoming card")
                        }
                    }
                }
                if sawFlight && model.stockDealIDs.isEmpty && model.stockDeal.isEmpty { break }
            }
            if wasteBefore >= 16 { deepDeals += 1 }
            for _ in 0..<30 {
                t += 1.0 / 60.0
                _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
            }
        }
        #expect(deepDeals >= 2, "\(game): expected stock deals onto a waste pile of 16+ cards, got \(deepDeals)")
        #expect(flightFrames > 0, "\(game): no frame with a dealt card in flight was sampled during deep deals")
        #expect(checkedCards > 0, "\(game): no resting waste card was sampled during deep deals")
        #expect(violations.isEmpty, "\(game): buried waste cards drawn above the incoming dealt card: \(violations.prefix(5))")
        print("DEEP_WASTE \(game) deepDeals=\(deepDeals) flightFrames=\(flightFrames) checkedCards=\(checkedCards) violations=\(violations.count)")
    }

    /// Synthetic stacked pile: three cards share one resting spot (like a waste pile) and the
    /// top card travels sideways, which is not a deal flight. Cards earlier in the
    /// scene are lower in the stack, so the old pile-order fallback treated them as cascade children.
    @Test func stackedSameSpotPileNeverLiftsBuriedCardsUnderAMovingTopCard() throws {
        func card(_ id: Int32, moving: Bool) -> CardInstance {
            var c = CardInstance(
                center: SIMD2(300, 120),
                size: SIMD2(86, 120),
                elevation: moving ? 1 : 0,
                cornerRadius: 8,
                sliceIndex: UInt32(id),
                cardScale: 1,
                flags: 0,
                cardID: id,
                faceSlice: UInt32(id)
            )
            if moving {
                // Not held: the engine sees the card travel away from its resting spot and marks it moving.
                c.center.x += 40
            }
            return c
        }
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 1
        var rest = MetalTableScene(cards: [card(1, moving: false), card(2, moving: false), card(3, moving: false)])
        rest.cardPiles = [1: 1, 2: 1, 3: 1]
        rest.dealSerial = 1
        _ = engine.step(scene: rest, at: t)

        var lifted: [Int32] = []
        for frame in 1...12 {
            t += 1.0 / 60.0
            var top = card(3, moving: true)
            top.center.x += Float(frame) * 6
            var scene = MetalTableScene(cards: [top, card(1, moving: false), card(2, moving: false)])
            scene.cardPiles = [1: 1, 2: 1, 3: 1]
            scene.dealSerial = 1
            let out = engine.step(scene: scene, at: t)
            for c in out where (c.cardID == 1 || c.cardID == 2) && (c.flags & CardInstance.flagDrawWithMoving) != 0 {
                lifted.append(c.cardID)
            }
        }
        #expect(lifted.isEmpty, "buried cards of a stacked same-spot pile were lifted into the moving pass: \(lifted)")
    }
}
