
import AppKit
import Foundation
import Metal
import GlassSolitaireEngine
import SwiftUI
import Testing
@testable import GlassSolitaireApp

@MainActor
@Suite struct MetalPhase3Tests {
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

    private func scene(_ cards: [CardInstance], serial: Int = 0, won: Bool = false) -> MetalTableScene {
        var s = MetalTableScene()
        s.cards = cards
        s.dealSerial = serial
        s.won = won
        s.canvasSize = SIMD2(900, 640)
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

    // MARK: Springs

    @Test func analyticalSpringConvergesWithoutBlowingUp() {
        for (damping, response) in [(Float(1.0), Float(0.30)), (Float(0.86), Float(0.26)), (Float(1.2), Float(0.2))] {
            var s = AnalyticalSpring(0)
            var maxValue: Float = 0
            var t: Float = 0
            while t < 3 {
                s.advance(toward: 100, dt: 1.0 / 120.0, response: response, dampingRatio: damping)
                maxValue = max(maxValue, s.value)
                t += 1.0 / 120.0
            }
            #expect(abs(s.value - 100) < 0.01)
            #expect(abs(s.velocity) < 0.05)
            if damping >= 1 { #expect(maxValue <= 100.01) } else { #expect(maxValue > 100 && maxValue < 104) }
        }
        // A long hitch stays stable because the solution is closed form.
        var hitch = AnalyticalSpring(0)
        hitch.advance(toward: 50, dt: 0.5, response: 0.3, dampingRatio: 1)
        #expect(hitch.value > 49 && hitch.value <= 50.001)
    }

    @Test func springIsFrameRateIndependentBetween60And120Hz() {
        for damping in [Float(1.0), Float(0.86)] {
            var a = AnalyticalSpring(0)
            var b = AnalyticalSpring(0)
            for _ in 0..<60 { a.advance(toward: 200, dt: 1.0 / 60.0, response: 0.28, dampingRatio: damping) }
            for _ in 0..<120 { b.advance(toward: 200, dt: 1.0 / 120.0, response: 0.28, dampingRatio: damping) }
            #expect(abs(a.value - b.value) < 0.001)
            #expect(abs(a.velocity - b.velocity) < 0.01)
        }
    }

    @Test func movesSpringToTheTargetAndThenReportNoActiveMotion() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 100
        engine.step(scene: scene([card(id: 1, at: SIMD2(100, 100))]), at: t)
        #expect(engine.hasActiveMotion == false)
        let moved = scene([card(id: 1, at: SIMD2(500, 300))])
        var out = engine.step(scene: moved, at: t)
        #expect(engine.hasActiveMotion)
        var previous: Float = 100
        var frames = 0
        var positions: [Float] = []
        while engine.hasActiveMotion && frames < 600 {
            t += 1.0 / 120.0
            out = engine.step(scene: moved, at: t)
            let x = out.first { $0.cardID == 1 }!.center.x
            #expect(x >= previous - 0.01)
            previous = x
            positions.append(x)
            frames += 1
        }
        #expect(frames > 10)
        #expect(frames < 240)
        #expect(engine.hasActiveMotion == false)
        #expect(out.first { $0.cardID == 1 }!.center == SIMD2(500, 300))
        // Scheduler pauses once motion is done.
        var scheduler = MetalFrameScheduler()
        scheduler.setContinuous(engine.hasActiveMotion)
        _ = scheduler.shouldDraw()
        scheduler.didDraw()
        #expect(scheduler.isPaused)
    }

    @Test func sixtyAndOneTwentyHzFollowTheSameTrajectory() {
        func run(hz: Double) -> [Float] {
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(false)
            var t: CFTimeInterval = 0
            engine.step(scene: scene([card(id: 7, at: SIMD2(0, 0))]), at: t)
            let target = scene([card(id: 7, at: SIMD2(300, 0))])
            engine.step(scene: target, at: t)
            var samples: [Float] = []
            // Sample at 0.1, 0.2, 0.3 s.
            for k in 1...3 {
                let end = Double(k) * 0.1
                while t < end - 1e-9 {
                    t = min(end, t + 1.0 / hz)
                    let out = engine.step(scene: target, at: t)
                    if abs(t - end) < 1e-9 { samples.append(out.first { $0.cardID == 7 }!.center.x) }
                }
            }
            return samples
        }
        let a = run(hz: 60)
        let b = run(hz: 120)
        #expect(a.count == 3 && b.count == 3)
        for (x, y) in zip(a, b) { #expect(abs(x - y) < 0.05) }
    }

    @Test func reduceMotionSnapsDirectlyToTheTarget() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(true)
        engine.step(scene: scene([card(id: 1, at: SIMD2(10, 10))]), at: 0)
        let out = engine.step(scene: scene([card(id: 1, at: SIMD2(400, 200), faceUp: false)]), at: 0.01)
        let c = out.first { $0.cardID == 1 }!
        #expect(c.center == SIMD2(400, 200))
        #expect(abs(c.flipAngle - .pi) < 1e-4)
        #expect(engine.hasActiveMotion == false)
    }

    // MARK: Drag tilt and stack lag

    @Test func velocityDrivenDragTiltLeansWithMotionAndReturnsFlat() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        engine.step(scene: scene([card(id: 1, at: SIMD2(100, 300))]), at: t)
        var x: Float = 100
        var lastTilt: Float = 0
        var lastRoll: Float = 0
        var elevation: Float = 0
        for _ in 0..<30 {
            t += 1.0 / 120.0
            x += 18 // ~2160 pt/s to the right
            let out = engine.step(scene: scene([card(id: 1, at: SIMD2(x, 300), held: true, stack: 0)]), at: t)
            let c = out.first { $0.cardID == 1 }!
            lastTilt = c.tiltY
            lastRoll = c.rotationZ
            elevation = c.elevation
            #expect((c.flags & CardInstance.flagMoving) != 0)
        }
        #expect(lastTilt > 0.04)
        #expect(lastTilt <= CardMotionTuning.maxTilt + 0.001)
        #expect(lastRoll > 0.01)
        #expect(elevation > 0.8)

        // Held still: tilt springs back to flat.
        for _ in 0..<90 {
            t += 1.0 / 120.0
            let out = engine.step(scene: scene([card(id: 1, at: SIMD2(x, 300), held: true, stack: 0)]), at: t)
            lastTilt = out.first { $0.cardID == 1 }!.tiltY
        }
        #expect(abs(lastTilt) < 0.01)

        // Released over an invalid spot: springs back home and ends exactly on the origin, solid.
        var returned: CardInstance?
        var frames = 0
        while frames < 600 {
            t += 1.0 / 120.0
            let out = engine.step(scene: scene([card(id: 1, at: SIMD2(100, 300))]), at: t)
            returned = out.first { $0.cardID == 1 }
            frames += 1
            if !engine.hasActiveMotion { break }
        }
        #expect(returned?.center == SIMD2(100, 300))
        #expect(returned?.opacity == 1)
        #expect(engine.hasActiveMotion == false)
    }

    @Test func trailingCardsInADraggedStackLagBehindTheLeader() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        func stack(dx: Float, held: Bool) -> MetalTableScene {
            scene([
                card(id: 1, at: SIMD2(200 + dx, 200), held: held, stack: held ? 0 : -1),
                card(id: 2, at: SIMD2(200 + dx, 230), held: held, stack: held ? 1 : -1),
                card(id: 3, at: SIMD2(200 + dx, 260), held: held, stack: held ? 2 : -1),
            ])
        }
        engine.step(scene: stack(dx: 0, held: false), at: t)
        var dx: Float = 0
        var lag1: Float = 0
        var lag2: Float = 0
        for _ in 0..<24 {
            t += 1.0 / 120.0
            dx += 15
            let out = engine.step(scene: stack(dx: dx, held: true), at: t)
            let p = Dictionary(uniqueKeysWithValues: out.map { ($0.cardID, $0.center.x) })
            lag1 = p[1]! - p[2]!
            lag2 = p[2]! - p[3]!
        }
        #expect(lag1 > 0.5)
        #expect(lag2 > 0.3)
        // Lag stays small: the stack never feels sluggish (well under a card width).
        #expect(lag1 < 40)
        // Leader tracks the pointer closely.
        let leader = engine.visuals[1]!
        #expect(abs(leader.x.value - (200 + dx)) < 30)

        // Stop moving: the stack catches up and lines up again.
        for _ in 0..<120 {
            t += 1.0 / 120.0
            let out = engine.step(scene: stack(dx: dx, held: true), at: t)
            let p = Dictionary(uniqueKeysWithValues: out.map { ($0.cardID, $0.center.x) })
            lag1 = p[1]! - p[2]!
        }
        #expect(abs(lag1) < 0.2)
    }

    // MARK: 3D flip

    @Test func faceChangeRunsAHalfTurnFlipAndLandsOnTheNewSide() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        engine.step(scene: scene([card(id: 5, at: SIMD2(200, 200), faceUp: false)]), at: t)
        #expect(abs(engine.visuals[5]!.flip - .pi) < 1e-4)
        let up = scene([card(id: 5, at: SIMD2(200, 200), faceUp: true)])
        var angles: [Float] = []
        var sawMoving = false
        for _ in 0..<80 {
            t += 1.0 / 120.0
            let out = engine.step(scene: up, at: t)
            let c = out.first { $0.cardID == 5 }!
            angles.append(c.flipAngle)
            if engine.visuals[5]!.flipping { sawMoving = sawMoving || (c.flags & CardInstance.flagMoving) != 0 }
        }
        #expect(sawMoving)
        #expect(angles.contains { $0 > .pi + 1.2 && $0 < .pi + 1.9 })
        #expect(abs(angles.last!.truncatingRemainder(dividingBy: 2 * .pi)) < 1e-4)
        #expect(engine.hasActiveMotion == false)
    }

    @Test(arguments: [1, 2, 3]) func offscreenFlipShowsPerspectiveForeshorteningAndBackToFaceSwap(scale: Int) throws {
        let renderer = try MetalTableRenderer()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset, cardset: nil, classicDeckURL: nil,
            art: CardArt(), theme: .lawn, backingScale: CGFloat(scale)
        ))
        let pw = 400, ph = 300
        let w = pw * scale, h = ph * scale
        var u = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile,
                                  viewportPoints: CGSize(width: pw, height: ph), pixelsPerPoint: CGFloat(scale))
        u.grainStrength = 0

        // Card turning from back (pi) to face (2pi): 180, 135, 90, 45, 0 degrees of remaining turn.
        func render(_ degrees: Float) throws -> [UInt8] {
            var c = card(id: 1, at: SIMD2(200, 150), faceUp: true)
            c.flipAngle = degrees * .pi / 180
            let bytes = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, cards: [c], cardAtlas: atlas, pixelWidth: w, pixelHeight: h))
            savePNG(bytes, width: w, height: h, name: "flip-\(Int(degrees))deg-\(scale)x.png")
            return bytes
        }
        func paperWidth(_ bytes: [UInt8]) -> Int {
            // Horizontal span of non-felt pixels through the card center, ignoring soft shadow.
            let felt = pixel(bytes, width: w, x: 4 * scale, y: 4 * scale)
            var minX = w, maxX = -1
            for x in 0..<w {
                let p = pixel(bytes, width: w, x: x, y: 150 * scale)
                let diff = abs(p.r - felt.r) + abs(p.g - felt.g) + abs(p.b - felt.b)
                if diff > 90 {
                    minX = min(minX, x)
                    maxX = max(maxX, x)
                }
            }
            return maxX >= minX ? maxX - minX + 1 : 0
        }
        let angles: [Float] = [0, 45, 90, 135, 180]
        var widths: [Float: Int] = [:]
        for a in angles {
            let bytes = try render(a)
            widths[a] = paperWidth(bytes)
            savePNG(bytes, width: w, height: h, name: "flip-\(Int(a))deg-\(scale)x.png")
        }
        let full = 86 * scale
        // 0 and 180 show the full card width.
        #expect(abs(widths[0]! - full) <= 3 * scale)
        #expect(abs(widths[180]! - full) <= 3 * scale)
        // 45 and 135 are foreshortened, 90 is a thin edge.
        #expect(widths[45]! < widths[0]! - 10 * scale)
        #expect(widths[135]! < widths[180]! - 10 * scale)
        #expect(widths[90]! < 14 * scale)
        #expect(widths[90]! < widths[45]! && widths[90]! < widths[135]!)

        // Face at 0 degrees, back at 180 degrees.
        let face = try render(0)
        let back = try render(180)
        let faceSample = pixel(face, width: w, x: 200 * scale, y: 150 * scale)
        #expect(faceSample.r > 225 && faceSample.g > 220 && faceSample.b > 215)
        let backSample = pixel(back, width: w, x: 200 * scale, y: 120 * scale)
        #expect(backSample.b > backSample.r + 30)
        // Just before 90 the face still shows; just after 90 the back shows.
        let before = pixel(try render(80), width: w, x: 200 * scale, y: 150 * scale)
        #expect(before.r > 150 && before.g > 150 && before.b > 150)
        let after = pixel(try render(100), width: w, x: 200 * scale, y: 120 * scale)
        #expect(after.b > after.r + 20)
        savePNG(try render(86), width: w, height: h, name: "flip-86deg-\(scale)x.png")
    }

    @Test func flippingCardDrawsAboveSlotGlyphsAndPileBadges() throws {
        let renderer = try MetalTableRenderer()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset, cardset: nil, classicDeckURL: nil,
            art: CardArt(), theme: .lawn, backingScale: 2
        ))
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        engine.step(scene: scene([card(id: 3, at: SIMD2(200, 150), faceUp: false)]), at: t)
        var mid: CardInstance?
        for _ in 0..<9 {
            t += 1.0 / 120
            let out = engine.step(scene: scene([card(id: 3, at: SIMD2(200, 150), faceUp: true)]), at: t)
            mid = out.first { $0.cardID == 3 }
        }
        let flipping = try #require(mid)
        #expect(engine.visuals[3]!.flipping)
        #expect((flipping.flags & CardInstance.flagMoving) != 0)

        let w = 800, h = 600
        var u = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile,
                                  viewportPoints: CGSize(width: 400, height: 300), pixelsPerPoint: 2)
        u.grainStrength = 0
        let glyph = TableDecorator(style: .slotSymbol, text: "♠", center: SIMD2(200, 150), scale: 1)
        let badge = TableDecorator(style: .pileBadge, text: "23", center: SIMD2(200, 150), scale: 1)
        let withDecor = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, slotGlyphs: [glyph], cards: [flipping], pileBadges: [badge], cardAtlas: atlas, pixelWidth: w, pixelHeight: h))
        let without = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, cards: [flipping], cardAtlas: atlas, pixelWidth: w, pixelHeight: h))
        let decorOnly = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, slotGlyphs: [glyph], pileBadges: [badge], cardAtlas: atlas, pixelWidth: w, pixelHeight: h))
        let plain = try #require(renderer.renderOffscreen(uniforms: u, tile: nil, cardAtlas: atlas, pixelWidth: w, pixelHeight: h))
        // The decorators really are there when no card covers them.
        #expect(decorOnly != plain)
        // Compare the card body (inside the foreshortened card), where decorators would show through.
        let halfSpan = Int(43 * 2 * abs(cos(flipping.flipAngle)))
        var diff = 0
        for y in (150 * 2 - 50 * 2)..<(150 * 2 + 50 * 2) {
            for x in (200 * 2 - max(halfSpan - 6, 1))..<(200 * 2 + max(halfSpan - 6, 1)) {
                let i = (y * w + x) * 4
                for k in 0..<3 where abs(Int(withDecor[i + k]) - Int(without[i + k])) > 2 { diff += 1 }
            }
        }
        #expect(halfSpan > 8)
        #expect(diff == 0)
        savePNG(withDecor, width: w, height: h, name: "flip-over-decorators-2x.png")
    }

    // MARK: Victory cascade

    @Test func victoryCascadeLaunchesBouncesAndResetsOnNewDeal() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        var launchers: [CardInstance] = []
        for i in 0..<8 {
            var c = card(id: -1, at: SIMD2(Float(500 + i * 20), 60))
            c.cardID = CardInstance.noCardID
            launchers.append(c)
        }
        engine.step(scene: scene([card(id: 1, at: SIMD2(100, 100))], serial: 1), at: t)
        var won = scene([card(id: 1, at: SIMD2(100, 100))], serial: 1, won: true)
        won.victoryCards = launchers
        engine.step(scene: won, at: t)
        #expect(engine.isCascadeRunning)
        #expect(engine.hasActiveMotion)
        var maxInstances = 0
        var sawAboveFloor = false
        for _ in 0..<(120 * 3) {
            t += 1.0 / 120
            let out = engine.step(scene: won, at: t)
            let cascade = out.filter { $0.cardID == CardInstance.noCardID }
            maxInstances = max(maxInstances, cascade.count)
            if cascade.contains(where: { $0.center.y > 200 }) { sawAboveFloor = true }
            for c in cascade {
                #expect(c.center.y <= 640 - 60 + 0.5)
            }
        }
        #expect(maxInstances > 8) // trails stamped
        #expect(sawAboveFloor)
        #expect(engine.cascade.bounces > 0)

        // New deal: cascade cleared, nothing moving, link can pause.
        t += 1.0 / 120
        let out = engine.step(scene: scene([card(id: 1, at: SIMD2(100, 100))], serial: 2, won: false), at: t)
        #expect(engine.isCascadeRunning == false)
        #expect(out.allSatisfy { $0.cardID != CardInstance.noCardID })
        #expect(engine.hasActiveMotion == false)

        // Cascade ends by itself after its finite duration.
        var won2 = scene([card(id: 1, at: SIMD2(100, 100))], serial: 3, won: true)
        won2.victoryCards = launchers
        engine.step(scene: won2, at: t)
        #expect(engine.isCascadeRunning)
        for _ in 0..<(120 * 16) {
            t += 1.0 / 120
            engine.step(scene: won2, at: t)
        }
        #expect(engine.isCascadeRunning == false)
        #expect(engine.hasActiveMotion == false)
    }

    @Test func reduceMotionSkipsTheVictoryCascade() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(true)
        engine.step(scene: scene([card(id: 1, at: SIMD2(100, 100))]), at: 0)
        var won = scene([card(id: 1, at: SIMD2(100, 100))], won: true)
        won.victoryCards = [card(id: -1, at: SIMD2(500, 60))]
        engine.step(scene: won, at: 0.01)
        #expect(engine.isCascadeRunning == false)
    }

    // MARK: Profile compatibility

    @Test func olderProfilesWithFadeOrCardMotionStyleDecodeAsOverlap() throws {
        let fade = Data(#"{"cardMotion":"fade","soundEnabled":false,"language":"pt-BR"}"#.utf8)
        let p1 = try JSONDecoder().decode(PlayerProfile.self, from: fade)
        #expect(p1.cardMotion == .overlap)
        #expect(p1.soundEnabled == false)
        #expect(p1.language == .ptBR)
        let legacyKey = Data(#"{"cardMotionStyle":"fade","automaticHints":false}"#.utf8)
        let p2 = try JSONDecoder().decode(PlayerProfile.self, from: legacyKey)
        #expect(p2.cardMotion == .overlap)
        #expect(p2.automaticHints == false)
        let odd = Data(#"{"cardMotion":42}"#.utf8)
        let p3 = try JSONDecoder().decode(PlayerProfile.self, from: odd)
        #expect(p3.cardMotion == .overlap)
        var fresh = PlayerProfile()
        fresh.cardMotion = .fade
        let encoded = String(decoding: try JSONEncoder().encode(fresh), as: UTF8.self)
        #expect(encoded.contains(#""cardMotion":"overlap""#))
        #expect(fresh.cardMotion == .overlap)
    }

    @Test func fadeModeAndDryOverlapWordingAreGoneFromTheApp() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let sources = root.appendingPathComponent("Sources")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)!.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
        var hits: [String] = []
        for f in files {
            let text = try String(contentsOf: f, encoding: .utf8)
            for needle in ["Dry overlap", "Sobreposição seca", "sobreposição seca", "MotionPicker", "settings.motionFade", "settings.motionOverlap"] {
                if text.contains(needle) { hits.append("\(f.lastPathComponent): \(needle)") }
            }
        }
        #expect(hits.isEmpty, "\(hits)")
    }

    // MARK: Stock <-> Waste z-order & 3D flip

    @Test func stockToWasteDealFlipsIn3DAndRendersStrictlyAboveStockPile() throws {
        // 1. AppModel must keep the newly uncovered stock top card in the stationary layer
        //    (< CardStacking.flight) and seed the first dealt card synchronously on the stock.
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-stock-zorder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let model = AppModel(storeDirectory: dir)
        model.installGame(try #require(GameCatalog.make(id: "klondike", dealNumber: 1)))
        model.updateTableArea(CGSize(width: 1100, height: 800))
        let talon = try #require(model.game.layout.talon.first)
        let beforeTop = try #require(model.game.state.piles[talon].cards.last)

        model.dealStock()
        let newStockFrame = try #require(model.layout(in: model.tableArea).cards.first { $0.pile == talon })
        #expect(newStockFrame.cardID != beforeTop.id)
        #expect(model.stackOrder(for: newStockFrame) < CardStacking.flight)
        let firstDeal = try #require(model.stockDeal.first)
        #expect(firstDeal.cardID == beforeTop.id)
        #expect(firstDeal.showingFace == false)

        // 2. CardMotionEngine + offscreen Metal render: dealt card starts face-down (pi) at stock,
        //    flips in 3D toward 0 while springing to waste, carries flagMoving, and its pixels
        //    strictly occlude the stationary stock card in the overlap region.
        let renderer = try MetalTableRenderer()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset, cardset: nil, classicDeckURL: nil,
            art: CardArt(), theme: .lawn, backingScale: 2
        ))
        let stockCenter = SIMD2<Float>(140, 150)
        let wasteCenter = SIMD2<Float>(240, 150)
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)

        var t: CFTimeInterval = 0
        let initial = scene([card(id: 10, at: stockCenter, faceUp: false)])
        engine.step(scene: initial, at: t)
        #expect(abs(engine.visuals[10]!.flip - .pi) < 0.001)

        // Flip begins on top of the stock, then slides toward waste (matching startStockDeal);
        // sample once the card is past 90 degrees (bright white face visible) while still overlapping stock.
        var midOut: [CardInstance] = []
        for step in 0..<22 {
            t += 1.0 / 120
            let target = step < 16 ? stockCenter : wasteCenter
            let next = scene([
                card(id: 11, at: stockCenter, faceUp: false),
                card(id: 10, at: target, faceUp: true),
            ])
            midOut = engine.step(scene: next, at: t)
        }
        let stationaryStock = try #require(midOut.first { $0.cardID == 11 })
        let flyingDeal = try #require(midOut.first { $0.cardID == 10 })
        #expect((stationaryStock.flags & CardInstance.flagMoving) == 0)
        #expect((flyingDeal.flags & CardInstance.flagMoving) != 0)
        #expect(flyingDeal.center.x > stockCenter.x + 10)
        #expect(flyingDeal.center.x < wasteCenter.x - 10)
        #expect(engine.visuals[10]!.flipping)
        // Past 90 degrees (flipAngle > 1.5*pi toward 2*pi), cos(flipAngle) > 0 => face visible.
        #expect(cos(flyingDeal.flipAngle) > 0.25)

        let w = 800, h = 600
        var u = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile,
                                  viewportPoints: CGSize(width: 400, height: 300), pixelsPerPoint: 2)
        u.grainStrength = 0
        let badge = TableDecorator(style: .pileBadge, text: "23", center: SIMD2(stockCenter.x, stockCenter.y + 68), scale: 1)
        let both = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, cards: midOut, pileBadges: [badge], cardAtlas: atlas, pixelWidth: w, pixelHeight: h
        ))
        let flyingOnly = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, cards: [flyingDeal], cardAtlas: atlas, pixelWidth: w, pixelHeight: h
        ))
        let stockOnly = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, cards: [stationaryStock], cardAtlas: atlas, pixelWidth: w, pixelHeight: h
        ))

        // Sample the overlap region between the stationary stock card and the flying dealt card.
        let halfW = 43 * abs(cos(flyingDeal.flipAngle))
        let overlapLeft = max(stockCenter.x - 43, flyingDeal.center.x - halfW) + 5
        let overlapRight = min(stockCenter.x + 43, flyingDeal.center.x + halfW) - 5
        #expect(overlapRight > overlapLeft + 4, "Expected overlap between stock and flying dealt card")
        let sampleX = Int(((overlapLeft + overlapRight) * 0.5) * 2)
        let sampleY = Int(stockCenter.y * 2)
        let pBoth = pixel(both, width: w, x: sampleX, y: sampleY)
        let pFlying = pixel(flyingOnly, width: w, x: sampleX, y: sampleY)
        let pStock = pixel(stockOnly, width: w, x: sampleX, y: sampleY)
        // Stock back and flying face must differ, and the composite must match the flying card (strictly on top).
        let backVsFaceDiff = abs(pFlying.r - pStock.r) + abs(pFlying.g - pStock.g) + abs(pFlying.b - pStock.b)
        let compositeVsFlyingDiff = abs(pBoth.r - pFlying.r) + abs(pBoth.g - pFlying.g) + abs(pBoth.b - pFlying.b)
        #expect(backVsFaceDiff > 40)
        #expect(compositeVsFlyingDiff <= 4)
        savePNG(both, width: w, height: h, name: "stock-to-waste-midflight-2x.png")
    }

    @Test func undoWasteToStockFlipsIn3DAndRendersStrictlyAboveStockPile() throws {
        // 1. AppModel.undo() must keep the newly uncovered waste card stationary (< CardStacking.flight)
        //    while raising the returning card.
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-undo-zorder-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let model = AppModel(storeDirectory: dir)
        model.installGame(try #require(GameCatalog.make(id: "klondike", dealNumber: 1)))
        model.updateTableArea(CGSize(width: 1100, height: 800))
        let talon = try #require(model.game.layout.talon.first)
        let waste = try #require(model.game.layout.waste.first)
        model.dealStock()
        model.dealStock()
        let returningID = try #require(model.game.state.piles[waste].cards.last?.id)

        model.undo()
        let afterLayout = model.layout(in: model.tableArea)
        let returningFrame = try #require(afterLayout.cards.first { $0.cardID == returningID })
        let uncoveredWasteFrame = try #require(afterLayout.cards.first { $0.pile == waste })
        #expect(returningFrame.pile == talon)
        #expect(model.stackOrder(for: returningFrame) >= CardStacking.flight)
        #expect(model.stackOrder(for: uncoveredWasteFrame) < CardStacking.flight)

        // 2. CardMotionEngine + offscreen Metal render: returning card starts face-up (0) at waste,
        //    springs back to stock while flipping 0 -> pi with flagMoving, and renders strictly ON TOP OF
        //    the stationary stock card until settled.
        let renderer = try MetalTableRenderer()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset, cardset: nil, classicDeckURL: nil,
            art: CardArt(), theme: .lawn, backingScale: 2
        ))
        let stockCenter = SIMD2<Float>(140, 150)
        let wasteCenter = SIMD2<Float>(240, 150)
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)

        var t: CFTimeInterval = 0
        engine.step(scene: scene([
            card(id: 21, at: stockCenter, faceUp: false),
            card(id: 20, at: wasteCenter, faceUp: true),
        ]), at: t)
        #expect(abs(engine.visuals[20]!.flip) < 0.001)

        // Step until returning card is overlapping stock while still showing its face (cos > 0.25).
        var midOut: [CardInstance] = []
        for _ in 0..<12 {
            t += 1.0 / 120
            midOut = engine.step(scene: scene([
                card(id: 21, at: stockCenter, faceUp: false),
                card(id: 20, at: stockCenter, faceUp: false),
            ]), at: t)
        }
        let stationaryStock = try #require(midOut.first { $0.cardID == 21 })
        let returning = try #require(midOut.first { $0.cardID == 20 })
        #expect((stationaryStock.flags & CardInstance.flagMoving) == 0)
        #expect((returning.flags & CardInstance.flagMoving) != 0)
        #expect(engine.visuals[20]!.flipping)
        #expect(returning.flipAngle > 0.1 && returning.flipAngle < .pi - 0.1)
        #expect(cos(returning.flipAngle) > 0.25)

        let w = 800, h = 600
        var u = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile,
                                  viewportPoints: CGSize(width: 400, height: 300), pixelsPerPoint: 2)
        u.grainStrength = 0
        let both = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, cards: midOut, cardAtlas: atlas, pixelWidth: w, pixelHeight: h
        ))
        let returningOnly = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, cards: [returning], cardAtlas: atlas, pixelWidth: w, pixelHeight: h
        ))
        let stockOnly = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil, cards: [stationaryStock], cardAtlas: atlas, pixelWidth: w, pixelHeight: h
        ))

        let halfW = 43 * abs(cos(returning.flipAngle))
        let overlapLeft = max(stockCenter.x - 43, returning.center.x - halfW) + 5
        let overlapRight = min(stockCenter.x + 43, returning.center.x + halfW) - 5
        #expect(overlapRight > overlapLeft + 4)
        let sampleX = Int(((overlapLeft + overlapRight) * 0.5) * 2)
        let sampleY = Int(stockCenter.y * 2)
        let pBoth = pixel(both, width: w, x: sampleX, y: sampleY)
        let pReturning = pixel(returningOnly, width: w, x: sampleX, y: sampleY)
        let pStock = pixel(stockOnly, width: w, x: sampleX, y: sampleY)
        let backVsFaceDiff = abs(pReturning.r - pStock.r) + abs(pReturning.g - pStock.g) + abs(pReturning.b - pStock.b)
        let compositeVsReturningDiff = abs(pBoth.r - pReturning.r) + abs(pBoth.g - pReturning.g) + abs(pBoth.b - pReturning.b)
        #expect(backVsFaceDiff > 40)
        #expect(compositeVsReturningDiff <= 4)

        // Run to settle: returning card lands cleanly face-down (flipAngle == pi) at stockCenter.
        var settled: [CardInstance] = []
        for _ in 0..<180 {
            t += 1.0 / 120
            settled = engine.step(scene: scene([card(id: 20, at: stockCenter, faceUp: false)]), at: t)
        }
        let landed = try #require(settled.first { $0.cardID == 20 })
        #expect(!engine.visuals[20]!.flipping)
        #expect(abs(landed.flipAngle - .pi) < 0.005)
        #expect(hypot(landed.center.x - stockCenter.x, landed.center.y - stockCenter.y) < 0.2)
    }

    @Test func drawThreeStockDealAndUndoFlipIn3DAboveStock() throws {
        // 1. Draw 3 stock deal: all 3 cards spawn face-down at stock, flip in 3D, carry flagMoving,
        //    and layer cleanly above the stationary stock pile in deal order (1 < 2 < 3).
        let stockCenter = SIMD2<Float>(140, 150)
        let wasteCenter = SIMD2<Float>(240, 150)
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)

        var t: CFTimeInterval = 0
        engine.step(scene: scene([card(id: 100, at: stockCenter, faceUp: false)]), at: t)

        var dealScene = scene([
            card(id: 103, at: stockCenter, faceUp: false), // new stationary stock top
            card(id: 100, at: wasteCenter, faceUp: true),
            card(id: 101, at: wasteCenter, faceUp: true),
            card(id: 102, at: wasteCenter, faceUp: true),
        ])
        dealScene.spawnTransitions = [
            101: CardSpawnTransition(origin: stockCenter, faceDown: true),
            102: CardSpawnTransition(origin: stockCenter, faceDown: true),
        ]
        t += 1.0 / 120
        let firstStep = engine.step(scene: dealScene, at: t)
        let stockIdx = try #require(firstStep.firstIndex { $0.cardID == 103 })
        let idx1 = try #require(firstStep.firstIndex { $0.cardID == 100 })
        let idx2 = try #require(firstStep.firstIndex { $0.cardID == 101 })
        let idx3 = try #require(firstStep.firstIndex { $0.cardID == 102 })
        #expect((firstStep[stockIdx].flags & CardInstance.flagMoving) == 0)
        // The first two cards leave at once and fly above the stock. The third waits out its
        // 35 ms stagger flat at the stock, behind the stationary cards, so it never draws over
        // the cards already leaving.
        #expect(stockIdx < idx1 && idx1 < idx2)
        #expect(idx3 < stockIdx)
        for id: Int32 in [100, 101] {
            let inst = try #require(firstStep.first { $0.cardID == id })
            #expect((inst.flags & CardInstance.flagMoving) != 0)
            #expect(engine.visuals[id]!.flipping)
            #expect(inst.center.x < wasteCenter.x - 50)
        }
        let waitingThird = try #require(firstStep.first { $0.cardID == 102 })
        #expect((waitingThird.flags & CardInstance.flagMoving) == 0)
        #expect(!engine.visuals[102]!.flipping)
        #expect(waitingThird.sliceIndex == CardSliceLayout.backSlice)
        #expect(hypot(waitingThird.center.x - stockCenter.x, waitingThird.center.y - stockCenter.y) < 1)

        // After the stagger the third card departs, flips in 3D and flies above the stock.
        var departed: [CardInstance] = []
        for _ in 0..<8 {
            t += 1.0 / 120
            departed = engine.step(scene: dealScene, at: t)
            if engine.visuals[102]!.flipping { break }
        }
        let third = try #require(departed.first { $0.cardID == 102 })
        let stockLater = try #require(departed.firstIndex { $0.cardID == 103 })
        let thirdIdx = try #require(departed.firstIndex { $0.cardID == 102 })
        #expect((third.flags & CardInstance.flagMoving) != 0)
        #expect(engine.visuals[102]!.flipping)
        #expect(stockLater < thirdIdx)

        // 2. AppModel Draw-3 undo seeds spawnTransitions for the buried returning stock top card
        //    so Metal flies it from waste to stock and flips it 0 -> pi.
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-draw3-undo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let model = AppModel(storeDirectory: dir)
        model.installGame(try #require(GameCatalog.make(id: "klondike-draw3", dealNumber: 1)))
        model.updateTableArea(CGSize(width: 1100, height: 800))
        let talon = try #require(model.game.layout.talon.first)
        let waste = try #require(model.game.layout.waste.first)
        let stockBeforeTop = try #require(model.game.state.piles[talon].cards.last)
        let wasteSlot = try #require(model.layout(in: model.tableArea).slots.first { $0.pile == waste }?.rect)

        model.dealStock()
        // Draw 3 fans the waste: the card that was the stock top is drawn first and sits in the
        // leftmost fan slot, visible, so undo flies it home from that slot.
        let beforeUndo = try #require(model.layout(in: model.tableArea).cards.first { $0.cardID == stockBeforeTop.id })
        #expect(beforeUndo.pile == waste)
        model.undo()
        if let spawn = model.spawnTransitions[Int32(stockBeforeTop.id)] {
            #expect(spawn.faceDown == false)
            #expect(abs(spawn.origin.x - Float(wasteSlot.midX)) < 1)
            #expect(abs(spawn.origin.y - Float(wasteSlot.midY)) < 1)
        } else {
            let stockSlot = try #require(model.layout(in: model.tableArea).slots.first { $0.pile == talon }?.rect)
            let back = model.presentationOffset(for: CardFrame(
                cardID: stockBeforeTop.id, pile: talon, index: 0, count: 1, rect: stockSlot, z: 0
            ))
            #expect(abs(back.width - (beforeUndo.rect.minX - stockSlot.minX)) < 1)
            #expect(abs(back.height - (beforeUndo.rect.minY - stockSlot.minY)) < 1)
        }
    }

    // MARK: Drag-cancel under-card visibility & physical stack volume

    @Test func dragCancelKeepsUnderlyingCardVisibleOnFoundationWasteAndTableau() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let renderer = try MetalTableRenderer(device: device)
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-drag-cancel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let model = AppModel(storeDirectory: dir)
        var game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        let foundation = try #require(game.layout.foundations.first)
        let waste = try #require(game.layout.waste.first)
        let tableau = try #require(game.layout.tableau.first { game.state.piles[$0].cards.count >= 2 })

        // Seed Foundation with [Ace of Hearts, 2 of Hearts] and Waste with [7 of Spades, 8 of Spades].
        let fAce = Card(id: 9001, suit: .hearts, rank: .ace, faceUp: true)
        let fTwo = Card(id: 9002, suit: .hearts, rank: .two, faceUp: true)
        game.state.piles[foundation].cards = [fAce, fTwo]

        let wSeven = Card(id: 9003, suit: .spades, rank: .seven, faceUp: true)
        let wEight = Card(id: 9004, suit: .spades, rank: .eight, faceUp: true)
        game.state.piles[waste].cards = [wSeven, wEight]

        // Ensure tableau column has at least two face-up cards so the revealed under-card is bright paper.
        let tUnder = Card(id: 9005, suit: .clubs, rank: .king, faceUp: true)
        let tTop = Card(id: 9006, suit: .diamonds, rank: .queen, faceUp: true)
        game.state.piles[tableau].cards = [tUnder, tTop]

        model.installGame(game)
        let area = CGSize(width: 1100, height: 800)
        model.updateTableArea(area)

        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset, cardset: nil, classicDeckURL: nil,
            art: CardArt(), theme: .lawn, backingScale: 2
        ))

        let cases: [(name: String, pile: Int, topID: Int, underID: Int)] = [
            ("foundation", foundation, fTwo.id, fAce.id),
            ("waste", waste, wEight.id, wSeven.id),
            ("tableau", tableau, tTop.id, tUnder.id),
        ]

        for item in cases {
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(false)
            var t: CFTimeInterval = 0

            // 1. Resting frame
            let restScene = TableCanvas.buildMetalScene(model: model, area: area)
            engine.step(scene: restScene, at: t)

            // 2. Grab top card and drag far away from its pile
            let geom = model.layout(in: area)
            let topFrame = try #require(geom.cards.first { $0.cardID == item.topID })
            model.updateDrag(frame: topFrame, translation: CGSize(width: 220, height: 150))
            let dragScene = TableCanvas.buildMetalScene(model: model, area: area)
            for _ in 0..<6 {
                t += 1.0 / 120
                engine.step(scene: dragScene, at: t)
            }
            #expect(dragScene.cards.contains { $0.cardID == Int32(item.underID) },
                    "Underlying card must be in scene while dragging off \(item.name)")

            // 3. Release on an invalid drop so the card springs back to its home pile
            model.endDrag(at: CGPoint(x: 4, y: 4), area: area)
            #expect(model.drag == nil)
            let releaseScene = TableCanvas.buildMetalScene(model: model, area: area)
            t += 1.0 / 120
            let midReturn = engine.step(scene: releaseScene, at: t)

            // Assert underlying card is STILL present, stationary, and sorted below the returning card!
            let underIdx = try #require(midReturn.firstIndex { $0.cardID == Int32(item.underID) },
                                        "Underlying card vanished on drag-cancel for \(item.name)")
            let topIdx = try #require(midReturn.firstIndex { $0.cardID == Int32(item.topID) })
            #expect((midReturn[underIdx].flags & CardInstance.flagMoving) == 0,
                    "Underlying card must remain stationary on \(item.name)")
            #expect((midReturn[topIdx].flags & CardInstance.flagMoving) != 0,
                    "Returning card must be in moving layer on \(item.name)")
            #expect(underIdx < topIdx, "Underlying card must draw beneath returning card on \(item.name)")
            // Verify returning card is actually still mid-air (far from pile home)
            let dist = hypot(midReturn[topIdx].center.x - Float(topFrame.rect.midX),
                             midReturn[topIdx].center.y - Float(topFrame.rect.midY))
            #expect(dist > 80, "Returning card should still be mid-air on \(item.name), dist=\(dist)")

            // 4. Offscreen Metal pixel verification at the underlying card's center (2x Retina)
            let w = Int(area.width) * 2
            let h = Int(area.height) * 2
            let u = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: 2)
            let bytes = try #require(renderer.renderOffscreen(
                uniforms: u, tile: nil,
                slots: releaseScene.slots,
                slotGlyphs: releaseScene.slotGlyphs,
                cards: midReturn,
                pileBadges: releaseScene.pileBadges,
                cardAtlas: atlas,
                pixelWidth: w, pixelHeight: h
            ))
            if item.name == "foundation" {
                savePNG(bytes, width: w, height: h, name: "drag-cancel-foundation-under-card.png")
            }
            let underCenter = midReturn[underIdx].center
            // Sample a 5x5 grid inside the upper half of the underlying card and verify bright card paper
            // pixels dominate (immune to landing on a red pip or black court ink, while green felt has 0).
            var paperHits = 0
            for gy in -2...2 {
                for gx in -2...2 {
                    let sx = Int(underCenter.x * 2) + gx * 18
                    let sy = Int(underCenter.y * 2) - 36 + gy * 10
                    let px = pixel(bytes, width: w, x: sx, y: sy)
                    if px.r > 180 && px.g > 180 && px.b > 180 {
                        paperHits += 1
                    }
                }
            }
            #expect(paperHits >= 8,
                    "Expected visible underlying card paper at \(item.name) during spring-back, got only \(paperHits)/25 paper hits")
        }
    }

    @Test func physicalStackVolumeRendersCrispPaperEdgesAndScalesWithPileDepth() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let renderer = try MetalTableRenderer(device: device)
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-stack-volume-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let model = AppModel(storeDirectory: dir)
        var game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        let talon = try #require(game.layout.talon.first)
        let waste = try #require(game.layout.waste.first)
        let f0 = game.layout.foundations[0]
        let f1 = game.layout.foundations[1]

        // f0 has 1 card (flat), f1 has 6 cards (3 stack layers), waste has 3 cards (2 layers), stock has 24 cards (5 layers).
        game.state.piles[f0].cards = [Card(id: 8001, suit: .spades, rank: .ace, faceUp: true)]
        game.state.piles[f1].cards = [
            Card(id: 8010, suit: .hearts, rank: .ace, faceUp: true),
            Card(id: 8011, suit: .hearts, rank: .two, faceUp: true),
            Card(id: 8012, suit: .hearts, rank: .three, faceUp: true),
            Card(id: 8013, suit: .hearts, rank: .four, faceUp: true),
            Card(id: 8014, suit: .hearts, rank: .five, faceUp: true),
            Card(id: 8015, suit: .hearts, rank: .six, faceUp: true),
        ]
        game.state.piles[waste].cards = [
            Card(id: 8020, suit: .clubs, rank: .four, faceUp: true),
            Card(id: 8021, suit: .diamonds, rank: .nine, faceUp: true),
            Card(id: 8022, suit: .spades, rank: .jack, faceUp: true),
        ]

        model.installGame(game)
        let area = CGSize(width: 1100, height: 800)
        model.updateTableArea(area)

        let scene = TableCanvas.buildMetalScene(model: model, area: area)
        let stackEdges = scene.cards.filter { ($0.flags & CardInstance.flagStackEdge) != 0 }
        let expectedLayers = PileStackVolume.layerCount(for: game.state.piles[talon].cards.count)
            + PileStackVolume.layerCount(for: 3)
            + PileStackVolume.layerCount(for: 1)
            + PileStackVolume.layerCount(for: 6)
        #expect(stackEdges.count == expectedLayers)
        // All stack-edge slices must be strictly stationary (flagMoving == 0) and anonymous.
        for edge in stackEdges {
            #expect((edge.flags & CardInstance.flagMoving) == 0)
            #expect(edge.cardID == CardInstance.noCardID)
        }

        // Verify dragging the top card off a 2-card foundation reduces its stack volume from 1 -> 0.
        game.state.piles[f0].cards = [
            Card(id: 8001, suit: .spades, rank: .ace, faceUp: true),
            Card(id: 8002, suit: .spades, rank: .two, faceUp: true),
        ]
        model.installGame(game)
        model.updateTableArea(area)
        let sceneBeforeDrag = TableCanvas.buildMetalScene(model: model, area: area)
        let countBefore = sceneBeforeDrag.cards.filter { ($0.flags & CardInstance.flagStackEdge) != 0 }.count
        let geom = model.layout(in: area)
        let f0Top = try #require(geom.cards.first { $0.cardID == 8002 })
        model.updateDrag(frame: f0Top, translation: CGSize(width: 160, height: 100))
        let sceneDuringDrag = TableCanvas.buildMetalScene(model: model, area: area)
        let countDuring = sceneDuringDrag.cards.filter { ($0.flags & CardInstance.flagStackEdge) != 0 }.count
        #expect(countDuring == countBefore - 1, "Dragging top card off 2-card foundation should remove its 1 stack layer")
        model.endDrag(at: CGPoint(x: 4, y: 4), area: area)

        // Render full table at 2x Retina and verify paper-edge pixels appear beneath the 24-card Stock
        // (and not beneath a 1-card Foundation at the same down-right offset).
        game.state.piles[f0].cards = [Card(id: 8001, suit: .spades, rank: .ace, faceUp: true)]
        model.installGame(game)
        model.updateTableArea(area)
        let renderScene = TableCanvas.buildMetalScene(model: model, area: area)
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.builtinCardset, cardset: nil, classicDeckURL: nil,
            art: CardArt(), theme: .lawn, backingScale: 2
        ))
        let w = Int(area.width) * 2
        let h = Int(area.height) * 2
        let u = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: 2)
        let bytes = try #require(renderer.renderOffscreen(
            uniforms: u, tile: nil,
            slots: renderScene.slots,
            slotGlyphs: renderScene.slotGlyphs,
            cards: renderScene.cards,
            pileBadges: renderScene.pileBadges,
            cardAtlas: atlas,
            pixelWidth: w, pixelHeight: h
        ))
        savePNG(bytes, width: w, height: h, name: "stack-volume-table.png")

        let renderGeom = model.layout(in: area)
        let stockSlot = try #require(renderGeom.slots.first { $0.pile == talon })
        let f0Slot = try #require(renderGeom.slots.first { $0.pile == f0 })
        let scale = renderGeom.metrics.scale
        // Sample 2.5 * scale pts below the bottom edge of the top card (inside the 5-layer stack edge of Stock,
        // outside the 0-layer 1-card Foundation).
        let probeYOffset = Int((2.5 * scale) * 2)
        let stockPx = pixel(bytes, width: w, x: Int(stockSlot.rect.midX * 2), y: Int(stockSlot.rect.maxY * 2) + probeYOffset)
        let f0Px = pixel(bytes, width: w, x: Int(f0Slot.rect.midX * 2), y: Int(f0Slot.rect.maxY * 2) + probeYOffset)
        let stockLuma = stockPx.r + stockPx.g + stockPx.b
        let f0Luma = f0Px.r + f0Px.g + f0Px.b
        #expect(stockLuma > f0Luma + 140,
                "Expected bright ivory paper-edge below 24-card Stock (luma \(stockLuma)) vs felt/shadow below 1-card Foundation (luma \(f0Luma))")
    }
}

