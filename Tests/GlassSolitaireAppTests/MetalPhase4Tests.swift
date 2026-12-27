import AppKit
import Foundation
import Metal
import GlassSolitaireEngine
import QuartzCore
import SwiftUI
import simd
import Testing
@testable import GlassSolitaireApp

@MainActor
@Suite struct MetalPhase4Tests {
    // Capture files are written only when GLASS_SOLITAIRE_CAPTURE_DIR is set, so normal test runs keep the Projects folder clean.
    private let outDir: URL? = ProcessInfo.processInfo.environment["GLASS_SOLITAIRE_CAPTURE_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }

    private func pixel(_ bytes: [UInt8], width: Int, x: Int, y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        let i = (y * width + x) * 4
        return (Int(bytes[i + 2]), Int(bytes[i + 1]), Int(bytes[i]), Int(bytes[i + 3]))
    }

    private func card(id: Int32, at center: SIMD2<Float>, faceUp: Bool = true, held: Bool = false, stack: Int32 = -1, slice: UInt32? = nil) -> CardInstance {
        let face = slice ?? CardSliceLayout.faceSlice(suit: .hearts, rank: .queen)
        var c = CardInstance(
            center: center,
            size: SIMD2(86, 120),
            cornerRadius: 8,
            sliceIndex: faceUp ? face : CardSliceLayout.backSlice,
            borderAlpha: 0.28,
            cardScale: 1
        )
        c.cardID = id
        c.faceSlice = face
        if held {
            c.flags |= CardInstance.flagHeld | CardInstance.flagMoving
            c.stackIndex = stack
            c.elevation = 1
        }
        return c
    }

    private func scene(_ cards: [CardInstance], serial: Int = 0, won: Bool = false, dealOrigin: SIMD2<Float>? = nil) -> MetalTableScene {
        var s = MetalTableScene()
        s.cards = cards
        s.dealSerial = serial
        s.won = won
        s.canvasSize = SIMD2(900, 640)
        s.dealOrigin = dealOrigin
        return s
    }

    private func savePNG(_ bytes: [UInt8], width: Int, height: Int, name: String) {
        guard let outDir else { return }
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else { return }
        let rep = NSBitmapImageRep(cgImage: image)
        try? rep.representation(using: .png, properties: [:])?.write(to: outDir.appendingPathComponent(name))
    }

    private func makeRendererAndAtlas(scale: Int) throws -> (MetalTableRenderer, CardTextureAtlas, FeltUniforms) {
        let renderer = try MetalTableRenderer()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset, cardset: nil, classicDeckURL: nil,
            art: CardArt(), theme: .lawn, backingScale: CGFloat(scale)
        ))
        var u = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile,
                                  viewportPoints: CGSize(width: 400, height: 300), pixelsPerPoint: CGFloat(scale))
        u.grainStrength = 0
        return (renderer, atlas, u)
    }

    private func temporaryModel() throws -> (AppModel, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-phase4-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (AppModel(storeDirectory: dir), dir)
    }

    // MARK: Victory cascade

    private func launchers(_ n: Int) -> [CardInstance] {
        (0..<n).map { i in
            var c = card(id: -1, at: SIMD2(Float(300 + i * 30), 60), slice: CardSliceLayout.faceSlice(suit: .spades, rank: .king))
            c.cardID = CardInstance.noCardID
            return c
        }
    }

    @Test func cascadeTrailIsABoundedRingOfFadingGhosts() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        engine.step(scene: scene([card(id: 1, at: SIMD2(100, 100))], serial: 1), at: t)
        var won = scene([card(id: 1, at: SIMD2(100, 100))], serial: 1, won: true)
        won.victoryCards = launchers(8)
        engine.step(scene: won, at: t)
        #expect(engine.isCascadeRunning)
        var maxGhosts = 0
        var sawFaded = false
        var sawGhost = false
        for _ in 0..<(120 * 4) {
            t += 1.0 / 120
            let out = engine.step(scene: won, at: t)
            let cascade = out.filter { $0.cardID == CardInstance.noCardID }
            let ghosts = cascade.filter { $0.opacity < 0.999 }
            maxGhosts = max(maxGhosts, ghosts.count)
            if !ghosts.isEmpty { sawGhost = true }
            if ghosts.contains(where: { $0.opacity < 0.3 }) { sawFaded = true }
            // Every ghost stays above the badges with the cascade cards.
            #expect(ghosts.allSatisfy { ($0.flags & CardInstance.flagMoving) != 0 })
            // Ring buffer bound: at most maxTrail ghosts per bouncing card.
            #expect(ghosts.count <= max(1, cascade.count - ghosts.count) * VictoryCascade.maxTrail)
        }
        #expect(sawGhost)
        #expect(sawFaded)
        #expect(maxGhosts <= 8 * VictoryCascade.maxTrail)
        #expect(VictoryCascade.maxTrail <= 8)
        #expect(engine.cascade.bounces > 0)
    }

    @Test func klondikeWinLaunchesTheCascadeFromItsFoundations() throws {
        let (model, dir) = try temporaryModel()
        defer { try? FileManager.default.removeItem(at: dir) }
        var game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        var nextID = 5000
        for f in game.layout.foundations {
            let suit = Suit.allCases[game.layout.foundations.firstIndex(of: f) ?? 0]
            game.state.piles[f].cards = Rank.allCases.map { rank in
                nextID += 1
                return Card(id: nextID, suit: suit, rank: rank, faceUp: true)
            }
        }
        for p in game.state.piles.indices where !game.layout.foundations.contains(p) {
            game.state.piles[p].cards = []
        }
        game.state.won = true
        model.installGame(game)
        model.updateTableArea(CGSize(width: 1100, height: 800))
        let built = TableCanvas.buildMetalScene(model: model, area: CGSize(width: 1100, height: 800))
        #expect(built.won)
        #expect(built.victoryCards.count == 52)

        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        engine.step(scene: built, at: 0)
        #expect(engine.isCascadeRunning)
    }

    @Test func winWithoutFoundationCardsFallsBackToOccupiedPiles() throws {
        let (model, dir) = try temporaryModel()
        defer { try? FileManager.default.removeItem(at: dir) }
        var game = try #require(GameCatalog.make(id: "spider-1", dealNumber: 1))
        // Simulate a finish where no foundation holds cards but columns still do.
        for f in game.layout.foundations where game.state.piles.indices.contains(f) {
            game.state.piles[f].cards = []
        }
        let tableau = game.layout.tableau.filter { game.state.piles.indices.contains($0) }
        var nextID = 6000
        for (k, pile) in tableau.enumerated() {
            game.state.piles[pile].cards = (0..<3).map { j in
                nextID += 1
                return Card(id: nextID, suit: .spades, rank: Rank.allCases[(k + j) % 13], faceUp: true)
            }
        }
        for p in game.state.piles.indices where !tableau.contains(p) {
            game.state.piles[p].cards = []
        }
        game.state.won = true
        model.installGame(game)
        model.updateTableArea(CGSize(width: 1200, height: 800))
        let built = TableCanvas.buildMetalScene(model: model, area: CGSize(width: 1200, height: 800))
        #expect(built.won)
        #expect(built.victoryCards.count == tableau.count * 3)

        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        engine.step(scene: built, at: 0)
        #expect(engine.isCascadeRunning)
        var t: CFTimeInterval = 0
        var launched = 0
        for _ in 0..<240 {
            t += 1.0 / 120
            let out = engine.step(scene: built, at: t)
            launched = max(launched, out.filter { $0.cardID == CardInstance.noCardID && $0.opacity > 0.999 }.count)
        }
        #expect(launched > 0)
        #expect(engine.cascade.bounces > 0)

        // Reduce Motion: no cascade for the same win.
        let calm = CardMotionEngine()
        calm.setReduceMotionForTesting(true)
        calm.step(scene: built, at: 0)
        #expect(calm.isCascadeRunning == false)
        #expect(calm.cascade.instances().isEmpty)
    }

    @Test func offscreenVictoryCascadeShowsTheFadingTrail() throws {
        let (renderer, atlas, u) = try makeRendererAndAtlas(scale: 2)
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        var won = scene([], serial: 1, won: true)
        won.victoryCards = launchers(6)
        engine.step(scene: scene([], serial: 1), at: t)
        engine.step(scene: won, at: t)
        var best: [CardInstance] = []
        var bestGhosts = 0
        for _ in 0..<150 {
            t += 1.0 / 120
            let out = engine.step(scene: won, at: t)
            let ghosts = out.filter { $0.cardID == CardInstance.noCardID && $0.opacity < 0.999 }.count
            if ghosts > bestGhosts {
                bestGhosts = ghosts
                best = out
            }
        }
        #expect(bestGhosts > 0)
        let bytes = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, cards: best, cardAtlas: atlas, pixelWidth: 800, pixelHeight: 600))
        savePNG(bytes, width: 800, height: 600, name: "victory-cascade-trail.png")
    }

    // MARK: 3D flip edge at 90 degrees

    @Test(arguments: [1, 2, 3]) func flipAtExactlyNinetyDegreesKeepsAVisiblePaperEdge(scale: Int) throws {
        let (renderer, atlas, u) = try makeRendererAndAtlas(scale: scale)
        let w = 400 * scale, h = 300 * scale
        func render(_ degrees: Float) throws -> [UInt8] {
            var c = card(id: 1, at: SIMD2(200, 150), faceUp: true)
            c.flipAngle = degrees * .pi / 180
            return try #require(renderer.renderOffscreen(uniforms: u, tile: nil, cards: [c], cardAtlas: atlas, pixelWidth: w, pixelHeight: h))
        }
        func edgeSpan(_ bytes: [UInt8]) -> (width: Int, bright: Int) {
            let felt = pixel(bytes, width: w, x: 4 * scale, y: 4 * scale)
            var minX = w, maxX = -1, bright = 0
            for y in (150 * scale - 40 * scale)..<(150 * scale + 40 * scale) {
                for x in 0..<w {
                    let p = pixel(bytes, width: w, x: x, y: y)
                    let diff = abs(p.r - felt.r) + abs(p.g - felt.g) + abs(p.b - felt.b)
                    if diff > 90 {
                        minX = min(minX, x)
                        maxX = max(maxX, x)
                        if p.r > 170 && p.g > 160 && p.b > 140 { bright += 1 }
                    }
                }
            }
            return (maxX >= minX ? maxX - minX + 1 : 0, bright)
        }
        let ninety = try render(90)
        savePNG(ninety, width: w, height: h, name: scale == 2 ? "flip-90-edge.png" : "flip-90-edge-\(scale)x.png")
        let span = edgeSpan(ninety)
        // A visible ivory sliver: at least ~1.5 pt wide, and clearly paper-bright pixels.
        #expect(span.width >= Int(1.5 * Double(scale)))
        #expect(span.width <= 12 * scale)
        #expect(span.bright >= 20 * scale * scale)

        // Just off 90 degrees the edge stays continuous (no pop between frames).
        var widths: [String] = ["90:\(span.width)"]
        for d: Float in [86, 88, 89, 91, 92, 94] {
            let rendered = try render(d)
            if scale == 2 { savePNG(rendered, width: w, height: h, name: "flip-\(Int(d))deg-edge-2x.png") }
            let s = edgeSpan(rendered)
            widths.append("\(Int(d)):\(s.width)")
            // Continuous: the edge never gets thinner than at exactly 90 degrees.
            #expect(s.width >= span.width - scale)
        }
        if let outDir {
            try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
            try? ("scale \(scale) " + widths.joined(separator: " ")).write(
                to: outDir.appendingPathComponent("flip-edge-widths-\(scale)x.txt"), atomically: true, encoding: .utf8)
        }

        // Flat cards are unchanged: full width at 0 and 180.
        #expect(abs(edgeSpan(try render(0)).width - 86 * scale) <= 3 * scale)
        #expect(abs(edgeSpan(try render(180)).width - 86 * scale) <= 3 * scale)
    }

    @Test func engineDrivenFlipPassesThroughNinetyWithTheEdgeVisible() throws {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        engine.step(scene: scene([card(id: 5, at: SIMD2(200, 150), faceUp: false)]), at: t)
        var closest: Float = 999
        for _ in 0..<60 {
            t += 1.0 / 120
            let out = engine.step(scene: scene([card(id: 5, at: SIMD2(200, 150), faceUp: true)]), at: t)
            let a = out.first { $0.cardID == 5 }!.flipAngle
            closest = min(closest, abs(abs(cos(a))))
        }
        #expect(closest < 0.2)
    }

    // MARK: Deal and flight arcs

    private func dealScene(serial: Int) -> MetalTableScene {
        var cards: [CardInstance] = []
        for i in 0..<7 {
            cards.append(card(id: Int32(10 + i), at: SIMD2(Float(150 + i * 100), 420)))
        }
        return scene(cards, serial: serial, dealOrigin: SIMD2(80, 60))
    }

    @Test func newDealFliesCardsFromTheStockWithStaggerArcsAndLift() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        engine.step(scene: scene([card(id: 1, at: SIMD2(100, 100))], serial: 1), at: t)
        let deal = dealScene(serial: 2)
        t += 1.0 / 120
        var out = engine.step(scene: deal, at: t)
        // Every dealt card starts at the stock.
        for i in 0..<7 {
            let c = out.first { $0.cardID == Int32(10 + i) }!
            #expect(simd_distance(c.center, SIMD2(80, 60)) < 1)
        }
        #expect(engine.hasActiveMotion)
        var departures: [Int: Int] = [:]
        var maxLift: Float = 0
        var maxBow: Float = 0
        var frame = 0
        var cues: [CardMotionSoundCue] = []
        while frame < 400 {
            t += 1.0 / 120
            out = engine.step(scene: deal, at: t)
            frame += 1
            cues += engine.drainSoundCues()
            for i in 0..<7 {
                let id = Int32(10 + i)
                let c = out.first { $0.cardID == id }!
                if departures[i] == nil, simd_distance(c.center, SIMD2(80, 60)) > 1.5 {
                    departures[i] = frame
                }
                maxLift = max(maxLift, c.elevation)
            }
            // Sideways bow: compare a card's drawn path against the straight line from stock to target.
            if let c = out.first(where: { $0.cardID == 16 }) {
                let target = SIMD2<Float>(750, 420)
                let origin = SIMD2<Float>(80, 60)
                let d = target - origin
                let rel = c.center - origin
                let cross = abs(d.x * rel.y - d.y * rel.x) / simd_length(d)
                maxBow = max(maxBow, cross)
            }
            if !engine.hasActiveMotion { break }
        }
        #expect(departures.count == 7)
        let order = (0..<7).compactMap { departures[$0] }
        #expect(order == order.sorted(by: <))
        // Sequential card-by-card pacing with distance-proportional flight time:
        // farther columns take strictly longer than closer columns.
        var gaps: [Double] = []
        for i in 1..<order.count {
            let gap = Double(order[i] - order[i - 1]) / 120.0
            #expect(gap >= 0.05 && gap <= 0.20)
            gaps.append(gap)
        }
        #expect(gaps.last! > gaps.first!)
        #expect(maxLift > 0.6)
        #expect(maxBow > 3)
        #expect(engine.hasActiveMotion == false)
        for i in 0..<7 {
            #expect(out.first { $0.cardID == Int32(10 + i) }!.center == SIMD2(Float(150 + i * 100), 420))
        }
        #expect(cues.filter { $0 == .landing }.count == 7)
        #expect(cues.filter { $0 == .departure }.count == 7)
    }

    @Test func reduceMotionSnapsTheNewDealIntoPlace() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(true)
        engine.step(scene: scene([card(id: 1, at: SIMD2(100, 100))], serial: 1), at: 0)
        let out = engine.step(scene: dealScene(serial: 2), at: 0.01)
        for i in 0..<7 {
            #expect(out.first { $0.cardID == Int32(10 + i) }!.center == SIMD2(Float(150 + i * 100), 420))
        }
        #expect(engine.hasActiveMotion == false)
        #expect(engine.drainSoundCues().isEmpty)
    }

    @Test func automaticFlightsArcAndStaggerAndReduceMotionSnaps() {
        func run(reduce: Bool) -> (bow: Float, lift: Float, settled: Bool, staggered: Bool) {
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(reduce)
            var t: CFTimeInterval = 0
            let start = [card(id: 1, at: SIMD2(200, 500)), card(id: 2, at: SIMD2(300, 500)), card(id: 3, at: SIMD2(400, 500))]
            engine.step(scene: scene(start, serial: 1), at: t)
            let end = [card(id: 1, at: SIMD2(600, 120)), card(id: 2, at: SIMD2(700, 120)), card(id: 3, at: SIMD2(800, 120))]
            let target = scene(end, serial: 1)
            var bow: Float = 0
            var lift: Float = 0
            var movedFrames: [Int32: Int] = [:]
            var frame = 0
            var out: [CardInstance] = []
            while frame < 400 {
                t += 1.0 / 120
                out = engine.step(scene: target, at: t)
                frame += 1
                for (i, id): (Int, Int32) in [(0, 1), (1, 2), (2, 3)] {
                    let c = out.first { $0.cardID == id }!
                    let origin = SIMD2<Float>(Float(200 + i * 100), 500)
                    if movedFrames[id] == nil, simd_distance(c.center, origin) > 1.5 { movedFrames[id] = frame }
                    lift = max(lift, c.elevation)
                    if id == 1 {
                        let dest = SIMD2<Float>(600, 120)
                        let d = dest - origin
                        let rel = c.center - origin
                        bow = max(bow, abs(d.x * rel.y - d.y * rel.x) / simd_length(d))
                    }
                }
                if !engine.hasActiveMotion && frame > 1 { break }
            }
            let settled = out.first { $0.cardID == 3 }!.center == SIMD2(800, 120)
            let frames = [movedFrames[1] ?? 0, movedFrames[2] ?? 0, movedFrames[3] ?? 0]
            return (bow, lift, settled && !engine.hasActiveMotion, frames[0] < frames[1] && frames[1] < frames[2])
        }
        let normal = run(reduce: false)
        #expect(normal.bow > 3)
        #expect(normal.lift > 0.6)
        #expect(normal.settled)
        #expect(normal.staggered)
        let calm = run(reduce: true)
        #expect(calm.bow < 0.01)
        #expect(calm.settled)
    }

    @Test func offscreenDealArcMidflight() throws {
        let (renderer, atlas, u) = try makeRendererAndAtlas(scale: 2)
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        var cards: [CardInstance] = []
        for i in 0..<7 {
            cards.append(card(id: Int32(10 + i), at: SIMD2(Float(60 + i * 48), 230), slice: CardSliceLayout.faceSlice(suit: .diamonds, rank: Rank.allCases[i])))
        }
        let deal = scene(cards, serial: 2, dealOrigin: SIMD2(40, 50))
        engine.step(scene: scene([], serial: 1), at: t)
        var shot: [CardInstance] = []
        for _ in 0..<34 {
            t += 1.0 / 120
            shot = engine.step(scene: deal, at: t)
        }
        let bytes = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, cards: shot, cardAtlas: atlas, pixelWidth: 800, pixelHeight: 600))
        savePNG(bytes, width: 800, height: 600, name: "deal-arc-midflight.png")
        let flying = shot.filter { $0.elevation > 0.3 }
        #expect(!flying.isEmpty)
    }

    // MARK: Cleanup parity

    @Test func metalSceneStillCarriesSlotsCardsDecoratorsAndStackVolume() throws {
        let (model, dir) = try temporaryModel()
        defer { try? FileManager.default.removeItem(at: dir) }
        model.installGame(try #require(GameCatalog.make(id: "klondike", dealNumber: 7)))
        let area = CGSize(width: 1100, height: 800)
        model.updateTableArea(area)
        let built = TableCanvas.buildMetalScene(model: model, area: area)
        #expect(!built.cards.isEmpty)
        #expect(!built.slots.isEmpty)
        #expect(built.cards.contains { ($0.flags & CardInstance.flagStackEdge) != 0 })
        #expect(built.dealOrigin != nil)
        #expect(built.cards.allSatisfy { $0.opacity == 1 })

        let (renderer, atlas, _) = try makeRendererAndAtlas(scale: 2)
        var u = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile,
                                  viewportPoints: CGSize(width: 1100, height: 800), pixelsPerPoint: 2)
        u.grainStrength = 0
        let bytes = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, slots: built.slots, slotGlyphs: built.slotGlyphs, cards: built.cards,
            pileBadges: built.pileBadges, cardAtlas: atlas, pixelWidth: 2200, pixelHeight: 1600
        ))
        savePNG(bytes, width: 2200, height: 1600, name: "table-cleanup-parity.png")
    }

    // MARK: Performance and layer invariants

    @Test func metalLayerIsDirectToDisplayReadyAndSchedulerPausesAtRest() throws {
        let view = MetalTableNSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        let layer = try #require(view.metalLayer)
        #expect(layer.framebufferOnly)
        #expect(layer.isOpaque)
        #expect(layer.presentsWithTransaction == false)
        #expect(layer.pixelFormat == .bgra8Unorm_srgb)
        #expect(layer.colorspace?.name == CGColorSpace.sRGB)
        #expect(layer.maximumDrawableCount == 3)
        #expect(view.scheduler.isPaused)

        // Pacing is locked per mode: Ray Tracing at 30 fps, classic (no RT) at 60 fps.
        let rt = MetalTableNSView.frameRateRange(rayTracing: true)
        #expect(rt.minimum == 30 && rt.maximum == 30 && rt.preferred == 30)
        let classic = MetalTableNSView.frameRateRange(rayTracing: false)
        #expect(classic.minimum == 60 && classic.maximum == 60 && classic.preferred == 60)

        var scheduler = MetalFrameScheduler()
        scheduler.requestFrame()
        let drew = scheduler.shouldDraw()
        #expect(drew)
        scheduler.didDraw()
        #expect(scheduler.isPaused)
        let drewAgain = scheduler.shouldDraw()
        #expect(drewAgain == false)
    }

    @Test func singlePassEncodingStaysWellUnderTheFrameBudgetAndEngineRestsAfterMotion() throws {
        let (renderer, atlas, u) = try makeRendererAndAtlas(scale: 2)
        let (model, dir) = try temporaryModel()
        defer { try? FileManager.default.removeItem(at: dir) }
        model.installGame(try #require(GameCatalog.make(id: "spider-1", dealNumber: 3)))
        let area = CGSize(width: 1400, height: 900)
        model.updateTableArea(area)
        let built = TableCanvas.buildMetalScene(model: model, area: area)
        var uu = u
        uu.viewportSize = SIMD2(1400, 900)
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: MetalTableRenderer.pixelFormat, width: 2800, height: 1800, mipmapped: false)
        td.usage = [.renderTarget]
        td.storageMode = .shared
        let target = try #require(renderer.device.makeTexture(descriptor: td))
        // Warm up atlases and pipelines.
        for _ in 0..<3 {
            let cb = try #require(renderer.commandQueue.makeCommandBuffer())
            renderer.encode(into: target, commandBuffer: cb, uniforms: uu, tile: nil, slots: built.slots, slotGlyphs: built.slotGlyphs,
                            cards: built.cards, pileBadges: built.pileBadges, cardAtlas: atlas,
                            viewportPoints: CGSize(width: 1400, height: 900))
            cb.commit()
            cb.waitUntilCompleted()
        }
        var worst: Double = 0
        var total: Double = 0
        let n = 60
        for _ in 0..<n {
            let cb = try #require(renderer.commandQueue.makeCommandBuffer())
            let start = CACurrentMediaTime()
            renderer.encode(into: target, commandBuffer: cb, uniforms: uu, tile: nil, slots: built.slots, slotGlyphs: built.slotGlyphs,
                            cards: built.cards, pileBadges: built.pileBadges, cardAtlas: atlas,
                            viewportPoints: CGSize(width: 1400, height: 900))
            let ms = (CACurrentMediaTime() - start) * 1000
            cb.commit()
            cb.waitUntilCompleted()
            worst = max(worst, ms)
            total += ms
        }
        let mean = total / Double(n)
        let report = String(format: "encode mean %.3f ms, worst %.3f ms, cards %d\n", mean, worst, built.cards.count)
        if let outDir {
            try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
            try? report.write(to: outDir.appendingPathComponent("encode-budget.txt"), atomically: true, encoding: .utf8)
        }
        // 120 Hz frame budget is 8.33 ms; CPU encoding must stay far below it.
        #expect(mean < 2.0)
        #expect(worst < 8.33)

        // Motion ends and reports rest, so the display link can pause (0 % GPU at rest).
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        engine.step(scene: scene([card(id: 1, at: SIMD2(100, 100))], serial: 1), at: t)
        let moved = scene([card(id: 1, at: SIMD2(600, 400))], serial: 1)
        engine.step(scene: moved, at: t)
        #expect(engine.hasActiveMotion)
        for _ in 0..<600 where engine.hasActiveMotion {
            t += 1.0 / 120
            engine.step(scene: moved, at: t)
        }
        #expect(engine.hasActiveMotion == false)
        var scheduler = MetalFrameScheduler()
        scheduler.setContinuous(engine.hasActiveMotion)
        _ = scheduler.shouldDraw()
        scheduler.didDraw()
        #expect(scheduler.isPaused)
    }

    // MARK: Phase 4 regression fixes (cascade emptying, WinOverlay click, rapid undo/autocomplete)

    @Test func victoryCascadeLaunchesStrictlyTopDownAndEmptiesAllPiles() throws {
        let (model, dir) = try temporaryModel()
        defer { try? FileManager.default.removeItem(at: dir) }
        var game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        var nextID = 8000
        var rankByID: [Int32: Rank] = [:]
        var foundationPiles: [Int] = []
        for (suitIndex, f) in game.layout.foundations.enumerated() {
            let suit = Suit.allCases[suitIndex]
            foundationPiles.append(f)
            game.state.piles[f].cards = Rank.allCases.map { rank in
                nextID += 1
                rankByID[Int32(nextID)] = rank
                return Card(id: nextID, suit: suit, rank: rank, faceUp: true)
            }
        }
        for p in game.state.piles.indices where !game.layout.foundations.contains(p) {
            game.state.piles[p].cards = []
        }
        game.state.won = true
        model.installGame(game)
        let area = CGSize(width: 1100, height: 760)
        model.updateTableArea(area)
        var built = TableCanvas.buildMetalScene(model: model, area: area)
        // Attach pile count badges for each foundation so we also verify dynamic badge countdown & disappearance.
        built.pileBadges = built.victoryPiles.map { vp in
            TableDecorator(
                style: .pileBadge,
                text: "\(vp.cards.count)",
                center: SIMD2(vp.slotCenter.x, vp.badgeBaseY + PileStackVolume.bottomThickness(for: vp.cards.count) * vp.cardScale),
                scale: vp.cardScale,
                pileIndex: vp.pileIndex
            )
        }
        #expect(built.won)
        #expect(built.victoryPiles.count == 4)
        #expect(built.victoryCards.count == 52)

        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        let (renderer, atlas, _) = try makeRendererAndAtlas(scale: 2)
        var uniforms = FeltUniforms.make(
            theme: .lawn, tile: nil, tileTexture: nil, scale: .tile,
            viewportPoints: area, pixelsPerPoint: 2
        )
        uniforms.grainStrength = 0

        var t: CFTimeInterval = 0
        _ = engine.step(scene: built, at: t)
        #expect(engine.isCascadeRunning)

        var capturedMid = false
        var finalCards: [CardInstance] = []
        var finalBadges: [TableDecorator] = []

        for _ in 0..<(120 * 16) {
            t += 1.0 / 120
            let out = engine.step(scene: built, at: t)
            let badges = engine.activePileBadges(for: built)

            // Mid-cascade check once exactly 16 cards (K, Q, J, 10 of all 4 suits) have launched:
            // each foundation must now show a 9 on top with 3 stack-edge layers (9 cards) and badge "9".
            if !capturedMid && engine.cascade.launchedOrder.count >= 16 {
                capturedMid = true
                for f in foundationPiles {
                    #expect(engine.cascade.remainingCount(forPile: f) == 9)
                }
                let stationaryCards = out.filter { ($0.flags & CardInstance.flagMoving) == 0 && ($0.flags & CardInstance.flagStackEdge) == 0 }
                #expect(stationaryCards.count == 4)
                for c in stationaryCards {
                    #expect(rankByID[c.cardID] == .nine)
                }
                let stackEdges = out.filter { ($0.flags & CardInstance.flagStackEdge) != 0 }
                #expect(stackEdges.count == 4 * PileStackVolume.layerCount(for: 9))
                #expect(badges.count == 4)
                #expect(badges.allSatisfy { $0.text == "9" })

                let bytes = try #require(renderer.renderOffscreen(
                    uniforms: uniforms, tile: nil,
                    slots: built.slots, slotGlyphs: built.slotGlyphs,
                    cards: out, pileBadges: badges,
                    cardAtlas: atlas, pixelWidth: 2200, pixelHeight: 1520
                ))
                savePNG(bytes, width: 2200, height: 1520, name: "cascade-mid-shrinking.png")
            }

            finalCards = out
            finalBadges = badges
            if !engine.isCascadeRunning && !engine.hasActiveMotion {
                break
            }
        }

        #expect(capturedMid)
        #expect(!engine.isCascadeRunning)
        #expect(!engine.hasActiveMotion)
        // Strict top-down round-robin launch order: 4 Kings, then 4 Queens, ..., down to 4 Aces.
        #expect(engine.cascade.launchedOrder.count == 52)
        let descendingRanks = Array(Rank.allCases.reversed())
        for (depth, expectedRank) in descendingRanks.enumerated() {
            let group = engine.cascade.launchedOrder[(depth * 4)..<(depth * 4 + 4)]
            for id in group {
                #expect(rankByID[id] == expectedRank)
            }
        }
        // End of cascade: 0 stationary cards, 0 stack edges, 0 pile badges left on top!
        let remainingStationary = finalCards.filter { ($0.flags & CardInstance.flagMoving) == 0 }
        let remainingEdges = finalCards.filter { ($0.flags & CardInstance.flagStackEdge) != 0 }
        #expect(remainingStationary.isEmpty)
        #expect(remainingEdges.isEmpty)
        #expect(finalBadges.isEmpty)

        let endBytes = try #require(renderer.renderOffscreen(
            uniforms: uniforms, tile: nil,
            slots: built.slots, slotGlyphs: built.slotGlyphs,
            cards: finalCards, pileBadges: finalBadges,
            cardAtlas: atlas, pixelWidth: 2200, pixelHeight: 1520
        ))
        savePNG(endBytes, width: 2200, height: 1520, name: "cascade-end-empty.png")
    }

    @Test func winOverlayNewDealWorksNormallyAndAfterWinUndoWinAndPointerPassesThrough() throws {
        let (model, dir) = try temporaryModel()
        defer { try? FileManager.default.removeItem(at: dir) }

        // Build a Klondike game 2 moves from winning so we can win -> undo -> win again -> newDealFromWinCard.
        var game = try #require(GameCatalog.make(id: "klondike", dealNumber: 10))
        let foundations = game.layout.foundations
        let tableau = game.layout.tableau
        for p in game.state.piles.indices {
            game.state.piles[p].cards = []
        }
        var nextID = 9000
        for (suitIndex, f) in foundations.enumerated() {
            let suit = Suit.allCases[suitIndex]
            let ranks = suitIndex < 2 ? Rank.allCases : Array(Rank.allCases.dropLast())
            game.state.piles[f].cards = ranks.map { rank in
                nextID += 1
                return Card(id: nextID, suit: suit, rank: rank, faceUp: true)
            }
        }
        // Put the last two Kings on tableau columns 0 and 1.
        nextID += 1
        game.state.piles[tableau[0]].cards = [Card(id: nextID, suit: Suit.allCases[2], rank: .king, faceUp: true)]
        nextID += 1
        game.state.piles[tableau[1]].cards = [Card(id: nextID, suit: Suit.allCases[3], rank: .king, faceUp: true)]

        model.installGame(game)
        let move1 = Move(action: .transfer(from: tableau[0], to: foundations[2], count: 1), label: "King 1")
        let move2 = Move(action: .transfer(from: tableau[1], to: foundations[3], count: 1), label: "King 2")

        // First win
        let w1 = model.game.apply(move1)
        let w2 = model.game.apply(move2)
        #expect(w1 && w2)
        #expect(model.game.state.won)

        // Rapid Cmd+Z after winning, then win again
        model.undo()
        model.undo()
        #expect(model.game.state.won == false)
        let w3 = model.game.apply(move1)
        let w4 = model.game.apply(move2)
        #expect(w3 && w4)
        #expect(model.game.state.won)

        // Verify TablePointerRouter does NOT swallow clicks over the table while WinOverlay is visible.
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let anchor = TableCanvasAnchor(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        anchor.model = model
        window.contentView?.addSubview(anchor)
        defer { anchor.removeFromSuperview() }
        let click = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: NSPoint(x: 300, y: 200),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1
        ))
        #expect(TablePointerRouter.consumes(click) == false)

        // Even if the solver was running when clicking "Nova distribuicao", newDealFromWinCard must succeed immediately.
        let dealBefore = model.game.state.dealNumber
        let serialBefore = model.dealSerial
        model.startManualSolver()
        model.newDealFromWinCard()
        #expect(model.game.state.won == false)
        #expect(model.game.state.dealNumber == dealBefore + 1)
        #expect(model.dealSerial == serialBefore + 1)
        #expect(model.solverRunning == false)
        #expect(model.confirmSolverCancel == false)
        #expect(model.isReplaying == false)
    }

    @Test func rapidUndoBurstAndAutoCompleteStayFastWithoutMainThreadStalls() async throws {
        let (model, dir) = try temporaryModel()
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        model.updateTableArea(CGSize(width: 1100, height: 760))
        model.setAutomaticSolver(true)
        // Build a deep undo history (40 stock deals/recycles) so SavedSession is realistic.
        for _ in 0..<40 {
            if model.canDealStock {
                model.dealStock()
            }
        }
        #expect(model.canUndo)

        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: CGSize(width: 1100, height: 760)), at: t)

        // Rapid burst of 30 Cmd+Z presses must stay fast on @MainActor (no synchronous JSON/fsync per undo).
        let start = CACurrentMediaTime()
        var undone = 0
        for _ in 0..<30 where model.canUndo {
            model.undo()
            undone += 1
            t += 1.0 / 60
            _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: CGSize(width: 1100, height: 760)), at: t)
        }
        let elapsedMs = (CACurrentMediaTime() - start) * 1000.0
        #expect(undone >= 20)
        // 30 undos + 30 Metal scene builds & motion steps must stay well under 250 ms total.
        #expect(elapsedMs < 250.0)
        model.stopSolver()
    }
    @Test func stagedDealLaunchesFaceDownFirstThenFlipsFaceUpAndWasteLast() throws {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        let origin = SIMD2<Float>(80, 70)
        // Stock top card (at origin), 6 Stage-0 face-down cards, 4 Stage-1 face-up cards, 1 Stage-2 waste card.
        var cards: [CardInstance] = [
            card(id: 1, at: origin, faceUp: false),
        ]
        var plan: [Int32: DealCardPlan] = [:]
        for i in 0..<6 {
            let id = Int32(10 + i)
            cards.append(card(id: id, at: SIMD2(Float(180 + i * 95), 260), faceUp: false))
            plan[id] = DealCardPlan(stage: 0, order: i)
        }
        for i in 0..<4 {
            let id = Int32(30 + i)
            cards.append(card(id: id, at: SIMD2(Float(180 + i * 95), 320), faceUp: true, slice: CardSliceLayout.faceSlice(suit: .hearts, rank: Rank.allCases[i])))
            plan[id] = DealCardPlan(stage: 1, order: i)
        }
        let wasteID: Int32 = 50
        cards.append(card(id: wasteID, at: SIMD2(180, 70), faceUp: true, slice: CardSliceLayout.faceSlice(suit: .spades, rank: .ace)))
        plan[wasteID] = DealCardPlan(stage: 2, order: 0)

        var deal = scene(cards, serial: 2, dealOrigin: origin)
        deal.dealPlan = plan

        var t: CFTimeInterval = 0
        engine.step(scene: scene([card(id: 99, at: SIMD2(100, 100))], serial: 1), at: t)
        t += 1.0 / 120
        var out = engine.step(scene: deal, at: t)

        // Frame 0: Stage 1 face-up cards and Stage 2 waste card are waiting face-down at the stock.
        for id in [Int32(30), 31, 32, 33, wasteID] {
            let c = try #require(out.first { $0.cardID == id })
            #expect(simd_distance(c.center, origin) < 1.0)
            #expect(cos(c.flipAngle) < -0.99)
            #expect(c.sliceIndex == CardSliceLayout.backSlice)
            #expect((c.flags & CardInstance.flagMoving) == 0)
        }

        var departureFrame: [Int32: Int] = [:]
        var sawMidFlipFaceUp = false
        var stockMoved = false
        var frame = 0
        while frame < 300 {
            t += 1.0 / 120
            out = engine.step(scene: deal, at: t)
            frame += 1
            if let stock = out.first(where: { $0.cardID == 1 }), simd_distance(stock.center, origin) > 0.5 {
                stockMoved = true
            }
            for c in out where c.cardID >= 10 {
                if departureFrame[c.cardID] == nil, simd_distance(c.center, origin) > 1.5 {
                    departureFrame[c.cardID] = frame
                }
                if (30...33).contains(c.cardID), abs(cos(c.flipAngle)) < 0.35 {
                    sawMidFlipFaceUp = true
                }
                // While still waiting at the stock, no face-up card may ever show its face.
                if departureFrame[c.cardID] == nil, c.cardID >= 30 {
                    #expect(cos(c.flipAngle) < -0.99)
                }
            }
            if !engine.hasActiveMotion { break }
        }

        #expect(!stockMoved)
        #expect(sawMidFlipFaceUp)
        let lastStage0 = try #require((10..<16).compactMap { departureFrame[Int32($0)] }.max())
        let firstStage1 = try #require((30..<34).compactMap { departureFrame[Int32($0)] }.min())
        let lastStage1 = try #require((30..<34).compactMap { departureFrame[Int32($0)] }.max())
        let wasteFrame = try #require(departureFrame[wasteID])
        #expect(lastStage0 < firstStage1)
        #expect(lastStage1 < wasteFrame)
        #expect(!engine.hasActiveMotion)
        // All face-up cards landed face-up (cos(flipAngle) > 0.99).
        for id in [Int32(30), 31, 32, 33, wasteID] {
            let c = try #require(out.first { $0.cardID == id })
            #expect(cos(c.flipAngle) > 0.99)
        }
    }

    @Test func offscreenStagedDealStage1AndStage2Renders() throws {
        let (model, dir) = try temporaryModel()
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        let area = CGSize(width: 960, height: 640)
        model.updateTableArea(area)

        let (renderer, atlas, _) = try makeRendererAndAtlas(scale: 2)
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)

        var t: CFTimeInterval = 0
        // Seed prior deal so serial transition triggers the initial deal animation.
        engine.step(scene: scene([], serial: model.dealSerial - 1), at: t)
        let dealScene = TableCanvas.buildMetalScene(model: model, area: area)
        let origin = try #require(dealScene.dealOrigin)
        let stage0IDs = Set(dealScene.dealPlan.filter { $0.value.stage == 0 }.map(\.key))
        let stage1IDs = Set(dealScene.dealPlan.filter { $0.value.stage == 1 }.map(\.key))
        #expect(stage0IDs.count == 21)
        #expect(stage1IDs.count == 7)

        let pixelW = Int(area.width * 2)
        let pixelH = Int(area.height * 2)
        let u = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: 2)

        let stage1Ordered = dealScene.dealPlan.filter { $0.value.stage == 1 }.sorted { $0.value.order < $1.value.order }.map(\.key)
        // Pick the Stage 2 face-up card destined for column 6 (index 5) so it flies right across columns 1..5.
        let col6FaceUpID = stage1Ordered[5]
        let targetByID = Dictionary(uniqueKeysWithValues: dealScene.cards.filter { $0.cardID != CardInstance.noCardID }.map { ($0.cardID, $0.center) })
        let col6Target = try #require(targetByID[col6FaceUpID])

        t += 1.0 / 120
        var shot = engine.step(scene: dealScene, at: t)
        var stage1Shot: [CardInstance] = []
        var stage2Shot: [CardInstance] = []
        var frame = 0
        while frame < 500 {
            t += 1.0 / 120
            shot = engine.step(scene: dealScene, at: t)
            frame += 1
            let movingNow = shot.filter { ($0.flags & CardInstance.flagMoving) != 0 }
            // Sequential card-by-card invariant: at most 1 card is ever in flight at a time.
            #expect(movingNow.count <= 1)
            if stage1Shot.isEmpty, frame == 145, movingNow.count == 1, stage0IDs.contains(movingNow[0].cardID) {
                stage1Shot = shot
            }
            if stage2Shot.isEmpty, let c = movingNow.first, c.cardID == col6FaceUpID {
                let prog = simd_distance(c.center, origin) / max(1, simd_distance(col6Target, origin))
                if prog >= 0.55 && prog <= 0.85 {
                    stage2Shot = shot
                }
            }
            if !engine.hasActiveMotion { break }
        }
        let totalSeconds = Double(frame) / 120.0
        #expect(totalSeconds >= 2.0 && totalSeconds <= 3.3)

        // Verify Stage 1 snapshot: exactly 1 face-down card flying, ZERO face-up cards in mid-air or showing face.
        let stage1FlyingFaceDown = stage1Shot.filter { stage0IDs.contains($0.cardID) && ($0.flags & CardInstance.flagMoving) != 0 }
        let stage1FlyingFaceUp = stage1Shot.filter { stage1IDs.contains($0.cardID) && ($0.flags & CardInstance.flagMoving) != 0 }
        let stage1FaceUpShowingFace = stage1Shot.filter { stage1IDs.contains($0.cardID) && cos($0.flipAngle) > 0 }
        #expect(stage1FlyingFaceDown.count == 1)
        #expect(stage1FlyingFaceUp.isEmpty)
        #expect(stage1FaceUpShowingFace.isEmpty)

        // Verify Stage 2 snapshot: exactly 1 face-up card flying/flipping strictly ABOVE all 21 landed face-down cards.
        let stage2FlyingFaceUp = stage2Shot.filter { stage1IDs.contains($0.cardID) && ($0.flags & CardInstance.flagMoving) != 0 }
        let stage2LandedFaceDown = stage2Shot.filter {
            stage0IDs.contains($0.cardID) && ($0.flags & CardInstance.flagMoving) == 0 && simd_distance($0.center, targetByID[$0.cardID] ?? .zero) < 0.5
        }
        #expect(stage2FlyingFaceUp.count == 1)
        #expect(stage2LandedFaceDown.count == 21)
        let flyingIdx = try #require(stage2Shot.firstIndex { $0.cardID == col6FaceUpID })
        for (idx, c) in stage2Shot.enumerated() where stage0IDs.contains(c.cardID) {
            #expect(flyingIdx > idx)
        }

        let bytes1 = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, slots: dealScene.slots, slotGlyphs: dealScene.slotGlyphs,
            cards: stage1Shot, pileBadges: dealScene.pileBadges, cardAtlas: atlas,
            pixelWidth: pixelW, pixelHeight: pixelH
        ))
        savePNG(bytes1, width: pixelW, height: pixelH, name: "deal-stage1-facedown.png")

        let bytes2 = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, slots: dealScene.slots, slotGlyphs: dealScene.slotGlyphs,
            cards: stage2Shot, pileBadges: dealScene.pileBadges, cardAtlas: atlas,
            pixelWidth: pixelW, pixelHeight: pixelH
        ))
        savePNG(bytes2, width: pixelW, height: pixelH, name: "deal-stage2-faceup.png")
    }

    @Test func undoAndRedoUseSevenSecondSolverDebounceThatResetsOnEachPress() async throws {
        let (model, dir) = try temporaryModel()
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        #expect(model.solverUndoDebounce == .seconds(7))

        model.setAutomaticSolver(true)
        model.dealStock()
        model.dealStock()
        model.dealStock()

        // With default 7s debounce, undo must NOT start the solver after 400 ms.
        model.undo()
        try await Task.sleep(for: .milliseconds(400))
        #expect(model.solverRunning == false)

        // With a short test override, consecutive undos reset the timer so it doesn't fire early,
        // then starts once after the timer elapses.
        model.solverUndoDebounce = .milliseconds(450)
        model.undo()
        try await Task.sleep(for: .milliseconds(150))
        #expect(model.solverRunning == false)
        // Second undo resets the 450 ms timer.
        model.undo()
        try await Task.sleep(for: .milliseconds(150))
        #expect(model.solverRunning == false)
        // After waiting past the full 450 ms from the last undo, the solver starts (or finishes).
        let deadline = Date().addingTimeInterval(2.0)
        while Date() < deadline, !model.solverRunning, model.solverVerdict == nil {
            try await Task.sleep(for: .milliseconds(30))
        }
        #expect(model.solverRunning || model.solverVerdict != nil)
        model.stopSolver()
    }

    @Test func freshProfileDefaultsToFriscoClassicCardset() throws {
        #expect(AppearanceID.defaultCardset == AppearanceID.friscoClassic)
        #expect(PlayerProfile().cardsetID == AppearanceID.friscoClassic)
        #expect(PlayerProfile().friscoGlow == .fogCity)
        #expect(PlayerProfile().friscoRayTracing == PlayerProfile.defaultRayTracingEnabled)
        // A saved legacy procedural deck preference migrates to the default Frisco deck.
        let savedBuiltin = #"{"cardsetID":"builtin"}"#
        let decoded = try JSONDecoder().decode(PlayerProfile.self, from: Data(savedBuiltin.utf8))
        #expect(decoded.cardsetID == AppearanceID.friscoClassic)
    }

    @Test func dealPeelsOffTopOfStockAboveStationaryStockCardAndRendersPeelFrames() throws {
        let (model, dir) = try temporaryModel()
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        let area = CGSize(width: 960, height: 640)
        model.updateTableArea(area)

        // Trigger a real newDeal() after a previous deal (this used to raise the new stock top card).
        model.performNewDeal()
        let dealScene = TableCanvas.buildMetalScene(model: model, area: area)
        let talonPile = try #require(model.game.layout.talon.first)
        let stockTopID = try #require(model.game.state.piles[talonPile].cards.last.map { Int32($0.id) })
        let stockSceneCard = try #require(dealScene.cards.first { $0.cardID == stockTopID })
        #expect((stockSceneCard.flags & CardInstance.flagMoving) == 0)

        let (renderer, atlas, _) = try makeRendererAndAtlas(scale: 2)
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        engine.step(scene: scene([], serial: model.dealSerial - 1), at: t)

        let stage0IDs = Set(dealScene.dealPlan.filter { $0.value.stage == 0 }.map(\.key))
        let stage1IDs = Set(dealScene.dealPlan.filter { $0.value.stage == 1 }.map(\.key))

        let stage0Ordered = dealScene.dealPlan.filter { $0.value.stage == 0 }.sorted { $0.value.order < $1.value.order }.map(\.key)
        let stage1Ordered = dealScene.dealPlan.filter { $0.value.stage == 1 }.sorted { $0.value.order < $1.value.order }.map(\.key)
        let origin = try #require(dealScene.dealOrigin)

        t += 1.0 / 120
        var shot = engine.step(scene: dealScene, at: t)
        var stage1PeelShot: [CardInstance] = []
        var stage2PeelShot: [CardInstance] = []
        var departFrame: [Int32: Int] = [:]
        var landFrame: [Int32: Int] = [:]
        var prevMoving: Set<Int32> = []
        var f = 0
        while f < 500 {
            t += 1.0 / 120
            shot = engine.step(scene: dealScene, at: t)
            f += 1
            let stockIdx = try #require(shot.firstIndex { $0.cardID == stockTopID })
            #expect((shot[stockIdx].flags & CardInstance.flagMoving) == 0)
            let movingNow = shot.enumerated().filter { ($0.element.flags & CardInstance.flagMoving) != 0 }
            // At most 1 deal card is in flight at any frame, and it emits strictly AFTER the stock & every landed card.
            #expect(movingNow.count <= 1)
            for (idx, c) in movingNow {
                #expect(idx > stockIdx)
                for (sIdx, sc) in shot.enumerated() where (sc.flags & CardInstance.flagMoving) == 0 {
                    #expect(idx > sIdx)
                }
                if departFrame[c.cardID] == nil { departFrame[c.cardID] = f }
            }
            let currentMovingIDs = Set(movingNow.map(\.element.cardID))
            for finishedID in prevMoving.subtracting(currentMovingIDs) where landFrame[finishedID] == nil {
                landFrame[finishedID] = f
            }
            prevMoving = currentMovingIDs

            if stage1PeelShot.isEmpty, let c = movingNow.first?.element, c.cardID == stage0Ordered[0], simd_distance(c.center, origin) > 25 {
                stage1PeelShot = shot
            }
            if stage2PeelShot.isEmpty, let c = movingNow.first?.element, c.cardID == stage1Ordered[1], simd_distance(c.center, origin) > 20 {
                stage2PeelShot = shot
            }
            if !engine.hasActiveMotion { break }
        }

        // Verify strict sequential non-overlapping launches across all 28 cards: card i+1 departs >= card i landing.
        let fullOrder = stage0Ordered + stage1Ordered
        for i in 1..<fullOrder.count {
            let prevLand = try #require(landFrame[fullOrder[i - 1]])
            let nextDepart = try #require(departFrame[fullOrder[i]])
            #expect(nextDepart >= prevLand - 1)
        }
        // Verify distance-proportional flight time: farthest Stage 0 card (col 6) takes longer than closest (col 1).
        let nearDur = try #require(landFrame[stage0Ordered[0]]) - (try #require(departFrame[stage0Ordered[0]]))
        let farDur = try #require(landFrame[stage0Ordered[5]]) - (try #require(departFrame[stage0Ordered[5]]))
        #expect(farDur > nearDur)

        // Verify Spider (54 cards) stays capped smoothly <= 3.6 seconds.
        model.selectGame("spider")
        let spiderScene = TableCanvas.buildMetalScene(model: model, area: area)
        let spiderEngine = CardMotionEngine()
        spiderEngine.setReduceMotionForTesting(false)
        var st: CFTimeInterval = 0
        spiderEngine.step(scene: scene([], serial: model.dealSerial - 1), at: st)
        var sf = 0
        while sf < 500 {
            st += 1.0 / 120
            _ = spiderEngine.step(scene: spiderScene, at: st)
            sf += 1
            if !spiderEngine.hasActiveMotion { break }
        }
        #expect(Double(sf) / 120.0 <= 3.6)

        // Verify Stage 2 peel frame has exactly 1 face-up card peeling off the top of the stock.
        let stage2Peeling = stage2PeelShot.filter { stage1IDs.contains($0.cardID) && ($0.flags & CardInstance.flagMoving) != 0 }
        #expect(stage2Peeling.count == 1)
        _ = stage0IDs

        let pixelW = Int(area.width * 2)
        let pixelH = Int(area.height * 2)
        let u = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: 2)
        let bytes1 = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, slots: dealScene.slots, slotGlyphs: dealScene.slotGlyphs,
            cards: stage1PeelShot, pileBadges: dealScene.pileBadges, cardAtlas: atlas,
            pixelWidth: pixelW, pixelHeight: pixelH
        ))
        savePNG(bytes1, width: pixelW, height: pixelH, name: "deal-stage1-peel-top.png")

        let bytes2 = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, slots: dealScene.slots, slotGlyphs: dealScene.slotGlyphs,
            cards: stage2PeelShot, pileBadges: dealScene.pileBadges, cardAtlas: atlas,
            pixelWidth: pixelW, pixelHeight: pixelH
        ))
        savePNG(bytes2, width: pixelW, height: pixelH, name: "deal-stage2-peel-top.png")
    }

}
