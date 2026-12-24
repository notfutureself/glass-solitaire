import ImageIO
import UniformTypeIdentifiers
import CoreGraphics
import Foundation
import Testing
import simd
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// v6: subsequent Spider stock-row deals use the initial-deal pipeline with a readable cadence.
@Suite struct MegaV6Tests {
    @Test @MainActor func spiderSubsequentStockDealUsesDealPipelineWithSmoothCadence() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-mega-v6-spider-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        model.selectGame("spider-1")
        let area = CGSize(width: 1100, height: 800)
        model.updateTableArea(area)

        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var t: CFTimeInterval = 0
        // First scene, then the initial deal plays out.
        engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
        model.performNewDeal()
        for _ in 0..<600 {
            t += 1.0 / 120
            engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
            if !engine.hasActiveMotion { break }
        }
        #expect(!engine.hasActiveMotion)

        let before = TableCanvas.buildMetalScene(model: model, area: area)
        let talon = try #require(model.game.layout.talon.first)
        let stockBefore = Set(model.game.state.piles[talon].cards.map { Int32($0.id) })
        #expect(model.canDealStock)
        model.dealStock()
        let dealt = TableCanvas.buildMetalScene(model: model, area: area)
        let dealtIDs = stockBefore.subtracting(Set(model.game.state.piles[talon].cards.map { Int32($0.id) }))
        #expect(dealtIDs.count == 10)
        #expect(dealt.spawnTransitions.count >= 9)
        _ = before

        let origin = try #require(dealt.dealOrigin)
        var departFrame: [Int32: Int] = [:]
        var landFrame: [Int32: Int] = [:]
        var previousMoving: Set<Int32> = []
        var waitingChecked = false
        var f = 0
        while f < 600 {
            t += 1.0 / 120
            if f == 1 { try await Task.sleep(for: .milliseconds(80)) }
            let shot = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
            f += 1
            let moving = shot.filter { dealtIDs.contains($0.cardID) && ($0.flags & CardInstance.flagMoving) != 0 }
            let movingIDs = Set(moving.map(\.cardID))
            for c in moving where departFrame[c.cardID] == nil { departFrame[c.cardID] = f }
            for id in previousMoving.subtracting(movingIDs) where landFrame[id] == nil { landFrame[id] = f }
            previousMoving = movingIDs

            // Waiting dealt cards sit flat and face-down at the stock, never flagged moving,
            // and are drawn before (below) every moving card.
            let waiting = shot.enumerated().filter { dealtIDs.contains($0.element.cardID) && departFrame[$0.element.cardID] == nil }
            if f > 2 && !waiting.isEmpty {
                waitingChecked = true
                for (idx, c) in waiting {
                    #expect(simd_distance(c.center, origin) < 3, "waiting card away from stock")
                    #expect((c.flags & CardInstance.flagMoving) == 0)
                    #expect(c.sliceIndex == CardSliceLayout.backSlice)
                    #expect(abs(c.elevation) < 0.01)
                    for (mIdx, m) in shot.enumerated() where (m.flags & CardInstance.flagMoving) != 0 {
                        #expect(idx < mIdx)
                    }
                }
            }
            // Cards in flight over the stock never turn fully edge-on while still on the stock.
            for c in moving where simd_distance(c.center, origin) < 12 {
                #expect(abs(cos(c.flipAngle)) > 0.2 || simd_distance(c.center, origin) < 1)
            }
            if f <= 3 || f % 8 == 0 {
            }
            if !engine.hasActiveMotion && f > 5 { break }
        }
        #expect(waitingChecked)
        #expect(departFrame.count == 10)
        let order = dealtIDs.sorted { (departFrame[$0] ?? 0) < (departFrame[$1] ?? 0) }
        // No two cards leave on the same frame, and launches are spaced by about 80 ms.
        for i in 1..<order.count {
            let gap = Double((departFrame[order[i]] ?? 0) - (departFrame[order[i - 1]] ?? 0)) / 120.0
            #expect(gap >= 0.06, "stagger too short: \(gap)")
            #expect(gap <= 0.11, "stagger too long: \(gap)")
        }
        // Left-to-right destination order.
        let xs = order.map { id in dealt.cards.first { $0.cardID == id }?.center.x ?? 0 }
        #expect(xs == xs.sorted())
        // Each flight lasts about 0.13-0.20 s.
        for id in order {
            let d = Double((landFrame[id] ?? f) - (departFrame[id] ?? 0)) / 120.0
            #expect(d >= 0.10 && d <= 0.26, "flight duration \(d)")
        }
        #expect(Double(f) / 120.0 <= 1.4)
    }
}

extension MegaV6Tests {
    @Test @MainActor func customTableBackgroundPersistsAndClears() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-mega-v6-bg-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        // Make a small JPEG and a PNG source.
        let ctx = try #require(CGContext(data: nil, width: 64, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 40))
        let cg = try #require(ctx.makeImage())
        let jpeg = directory.appendingPathComponent("photo.jpg")
        let png = directory.appendingPathComponent("photo.png")
        let jpegDest = try #require(CGImageDestinationCreateWithURL(jpeg as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(jpegDest, cg, nil)
        #expect(CGImageDestinationFinalize(jpegDest))
        let pngDest = try #require(CGImageDestinationCreateWithURL(png as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(pngDest, cg, nil)
        #expect(CGImageDestinationFinalize(pngDest))

        let store = directory.appendingPathComponent("store", isDirectory: true)
        let model = AppModel(storeDirectory: store)
        #expect(!model.hasCustomTableBackground)
        #expect(!model.setCustomTableBackground(from: png), "PNG must be rejected")
        #expect(model.setCustomTableBackground(from: jpeg))
        #expect(model.hasCustomTableBackground)
        #expect(model.profile.customTableBackground == "custom-table-background.jpg")
        #expect(model.tableBackgroundScale == .aspect)
        let image = try #require(model.tableBackgroundImage())
        #expect(image.size.width == 64 && image.size.height == 40)

        // Survives relaunch.
        let reloaded = AppModel(storeDirectory: store)
        #expect(reloaded.hasCustomTableBackground)
        #expect(reloaded.profile.customTableBackground == "custom-table-background.jpg")

        // Choosing a felt clears it.
        reloaded.selectFelt(.resonance)
        #expect(!reloaded.hasCustomTableBackground)
        #expect(reloaded.profile.customTableBackground == nil)
        let again = AppModel(storeDirectory: store)
        #expect(!again.hasCustomTableBackground)

        // Remove Image clears it too.
        #expect(again.setCustomTableBackground(from: jpeg))
        again.clearCustomTableBackground()
        #expect(again.profile.customTableBackground == nil)
        #expect(!AppModel(storeDirectory: store).hasCustomTableBackground)

        // Profile coding round trip and rejection of path tricks.
        var profile = PlayerProfile()
        profile.customTableBackground = "custom-table-background.heic"
        let data = try JSONEncoder().encode(profile)
        #expect(try JSONDecoder().decode(PlayerProfile.self, from: data).customTableBackground == "custom-table-background.heic")
        let sneaky = try JSONDecoder().decode(PlayerProfile.self, from: Data(#"{"customTableBackground":"../x.jpg"}"#.utf8))
        #expect(sneaky.customTableBackground == nil)
    }

    @Test func legacyBuiltinDeckMigratesToFriscoClassic() throws {
        let decoded = try JSONDecoder().decode(PlayerProfile.self, from: Data(#"{"cardsetID":"builtin","tableID":"felt.resonance"}"#.utf8))
        #expect(decoded.cardsetID == AppearanceID.friscoClassic)
        #expect(decoded.tableID == "felt.resonance")
    }
}
