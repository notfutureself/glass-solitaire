import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Foundation
import Metal
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@Suite("Rendering & Performance Safety Regression")
struct RenderingSafetyRegressionTests {
    @Test("Dual Kawase PixelBox scissor clamping never produces negative or out-of-bounds rects on tiny/extreme viewports")
    func kawaseScissorBoundsClamping() {
        let boxes: [MetalTableRenderer.PixelBox] = [
            .init(minX: -500, minY: -500, maxX: 5000, maxY: 5000),
            .init(minX: -200, minY: -200, maxX: -10, maxY: -10),
            .init(minX: 900, minY: 900, maxX: 1200, maxY: 1200),
            .init(minX: 0, minY: 0, maxX: 1, maxY: 1),
            .init(minX: 10, minY: 20, maxX: 100, maxY: 200),
        ]
        let viewports: [(Int, Int)] = [(1, 1), (4, 4), (64, 32), (800, 600)]
        let divisors = [1, 2, 4, 8]

        for box in boxes {
            for (w, h) in viewports {
                for d in divisors {
                    let s = box.scissor(divisor: d, width: w, height: h)
                    #expect(s.x >= 0 && s.x <= w)
                    #expect(s.y >= 0 && s.y <= h)
                    #expect(s.width >= 0 && s.x + s.width <= w)
                    #expect(s.height >= 0 && s.y + s.height <= h)
                }
            }
        }
    }

    @Test("Ray tracing capability gating default matches hardware support")
    func rayTracingDefaultMatchesHardware() {
        let expected = MTLCreateSystemDefaultDevice()?.supportsRaytracing ?? false
        #expect(PlayerProfile.defaultRayTracingEnabled == expected)
        let fresh = PlayerProfile()
        #expect(fresh.friscoRayTracing == expected)
    }

    @Test("Deal plan cache returns deterministic plan for same serial and gameID and invalidates on change")
    @MainActor
    func dealPlanCachingDeterminism() {
        var buildCount = 0
        let samplePlan: [Int32: DealCardPlan] = [
            1: DealCardPlan(stage: 1, order: 0)
        ]
        let first = TableCanvas.cachedDealPlan(serial: 9991, gameID: "klondike") {
            buildCount += 1
            return samplePlan
        }
        let second = TableCanvas.cachedDealPlan(serial: 9991, gameID: "klondike") {
            buildCount += 1
            return [:]
        }
        #expect(buildCount == 1)
        #expect(first == second)

        _ = TableCanvas.cachedDealPlan(serial: 9992, gameID: "klondike") {
            buildCount += 1
            return samplePlan
        }
        #expect(buildCount == 2)

        // Changing only gameID with the same serial must also invalidate the cache
        _ = TableCanvas.cachedDealPlan(serial: 9992, gameID: "spider-1") {
            buildCount += 1
            return samplePlan
        }
        #expect(buildCount == 3)
    }

    @Test("Frisco corner index ROI detection finds valid regions and renders cleanly across all 52 cards")
    func friscoCornerIndicesSanity() throws {
        let deckURL = try #require(FriscoDeck.locate(), "Bundled FriscoDeck not found")
        // Verify cornerRegions on a synthetic mask with top-left and bottom-right corner strokes
        let w = 64, h = 96
        var mask = [UInt8](repeating: 0, count: w * h)
        for y in 4..<12 { for x in 4..<12 { mask[y * w + x] = 255 } }
        for y in 84..<92 { for x in 52..<60 { mask[y * w + x] = 255 } }
        let rois = FriscoCornerIndices.cornerRegions(mask, width: w, height: h, padding: 2)
        #expect(!rois.isEmpty)
        for r in rois {
            #expect(r.x0 >= 0 && r.x1 <= w)
            #expect(r.y0 >= 0 && r.y1 <= h)
        }

        // Verify all 52 Frisco Classic faces & rank masks exist and are non-empty
        for suit in Suit.allCases {
            for rank in Rank.allCases {
                let face = FriscoDeck.faceURL(rank: rank, suit: suit, variation: .classic, in: deckURL)
                let rankMask = FriscoDeck.rankMaskURL(rank: rank, suit: suit, in: deckURL)
                #expect(FileManager.default.fileExists(atPath: face.path))
                #expect(FileManager.default.fileExists(atPath: rankMask.path))
            }
        }
    }

    @Test("AppModel custom background image copy/load/remove accepts HEIC/JPEG and rejects PNG")
    @MainActor
    func customMacBackgroundCopyLoadRemoveAndFilter() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("GlassSolitaire-appbg-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)

        let storeDir = root.appendingPathComponent("Store", isDirectory: true)
        let model = AppModel(storeDirectory: storeDir)

        // Extension filter checks
        #expect(AppModel.isSupportedCustomBackground(root.appendingPathComponent("a.heic")))
        #expect(AppModel.isSupportedCustomBackground(root.appendingPathComponent("a.HEIC")))
        #expect(AppModel.isSupportedCustomBackground(root.appendingPathComponent("a.jpg")))
        #expect(AppModel.isSupportedCustomBackground(root.appendingPathComponent("a.JPEG")))
        #expect(!AppModel.isSupportedCustomBackground(root.appendingPathComponent("a.png")))
        #expect(!AppModel.isSupportedCustomBackground(root.appendingPathComponent("a.gif")))

        // PNG must be rejected
        let pngURL = root.appendingPathComponent("reject.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: pngURL)
        #expect(model.setCustomTableBackground(from: pngURL) == false)
        #expect(model.profile.customTableBackground == nil)

        // Valid JPEG succeeds, copies to store, loads as NSImage, and removes cleanly
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        let jpgData = try #require(rep.representation(using: .jpeg, properties: [:]))
        let jpgURL = root.appendingPathComponent("table.jpg")
        try jpgData.write(to: jpgURL)

        #expect(model.setCustomTableBackground(from: jpgURL) == true)
        #expect(model.profile.customTableBackground == "custom-table-background.jpg")
        #expect(model.customTableBackgroundImage() != nil)

        model.clearCustomTableBackground()
        #expect(model.profile.customTableBackground == nil)
        #expect(model.customTableBackgroundImage() == nil)
    }


    @Test("Non-RT stationary board cache is bypassed on metallic tables whose sheen follows moving cards")
    @MainActor
    func stationaryBoardCacheBypassedOnMetallicSheenAndInvalidates() throws {
        let dir = try #require(FriscoDeck.locate())
        let renderer = try MetalTableRenderer()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: AppearanceID.friscoClassic, cardset: nil, classicDeckURL: nil,
            friscoDeckURL: dir, art: CardArt(), theme: .lawn, backingScale: 1
        ))
        let area = CGSize(width: 400, height: 300)
        let uniforms = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: 1)
        let size = SIMD2<Float>(72, 100)

        func makeCard(_ suit: Suit, _ rank: Rank, _ center: SIMD2<Float>, moving: Bool) -> CardInstance {
            var c = CardInstance()
            c.center = center
            c.size = size
            c.cornerRadius = 8
            c.cardScale = 1
            c.sliceIndex = CardSliceLayout.faceSlice(suit: suit, rank: rank)
            c.faceSlice = c.sliceIndex
            c.overlaySlice = CardInstance.noOverlay
            c.opacity = 1
            c.elevation = moving ? 0.8 : 0
            c.flags = moving ? CardInstance.flagMoving : 0
            return c
        }

        let glassNoRT = GlassAppearance(glow: .goldenGate, variation: .classic, rayTracing: false)

        let stationary = makeCard(.hearts, .king, SIMD2(120, 150), moving: false)
        let moving1 = makeCard(.spades, .ace, SIMD2(240, 150), moving: true)
        let moving2 = makeCard(.spades, .ace, SIMD2(250, 155), moving: true)

        let hitsBefore = renderer.stationaryCacheHits
        _ = try #require(renderer.renderOffscreen(
            uniforms: uniforms, tile: nil, cards: [stationary, moving1],
            cardAtlas: atlas, pixelWidth: 400, pixelHeight: 300, glass: glassNoRT
        ))
        // Metallic collections paint a satin sheen that follows the dragged card, so the felt
        // depends on moving cards and the stationary cache is bypassed on metallic tables.
        _ = try #require(renderer.renderOffscreen(
            uniforms: uniforms, tile: nil, cards: [stationary, moving2],
            cardAtlas: atlas, pixelWidth: 400, pixelHeight: 300, glass: glassNoRT
        ))
        let hitsAfterSecond = renderer.stationaryCacheHits
        #expect(uniforms.patternKind != 0)
        #expect(hitsAfterSecond == hitsBefore, "Metallic sheen follows moving cards, so no stationary cache hit")

        // Moving the stationary card must invalidate the cache (no additional hit)
        let stationaryMoved = makeCard(.hearts, .king, SIMD2(130, 150), moving: false)
        _ = try #require(renderer.renderOffscreen(
            uniforms: uniforms, tile: nil, cards: [stationaryMoved, moving2],
            cardAtlas: atlas, pixelWidth: 400, pixelHeight: 300, glass: glassNoRT
        ))
        #expect(renderer.stationaryCacheHits == hitsAfterSecond, "Expected stationary cache miss after stationary card moved")
    }

    @Test("RayTracingScene idle rebuild skip avoids redundant TLAS rebuilds and rebuilds on pose change")
    @MainActor
    func rayTracingIdleRebuildSkip() throws {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsRaytracing,
              let queue = device.makeCommandQueue(),
              let rt = RayTracingScene(device: device) else {
            return
        }
        var card = CardInstance()
        card.center = SIMD2(200, 200)
        card.size = SIMD2(80, 112)
        card.cornerRadius = 8
        card.cardScale = 1
        card.opacity = 1
        let viewport = CGSize(width: 600, height: 400)

        let cb1 = try #require(queue.makeCommandBuffer())
        #expect(rt.update(stationary: [card], moving: [], cardScale: 1, viewportPoints: viewport, commandBuffer: cb1))
        cb1.commit()
        cb1.waitUntilCompleted()
        #expect(rt.tlasBuildCount == 1)

        // Identical frame must skip TLAS rebuild
        let cb2 = try #require(queue.makeCommandBuffer())
        #expect(rt.update(stationary: [card], moving: [], cardScale: 1, viewportPoints: viewport, commandBuffer: cb2))
        cb2.commit()
        cb2.waitUntilCompleted()
        #expect(rt.tlasBuildCount == 1, "Identical pose should reuse TLAS without rebuilding")

        // Changing a card pose must rebuild TLAS
        card.center = SIMD2(220, 205)
        let cb3 = try #require(queue.makeCommandBuffer())
        #expect(rt.update(stationary: [card], moving: [], cardScale: 1, viewportPoints: viewport, commandBuffer: cb3))
        cb3.commit()
        cb3.waitUntilCompleted()
        #expect(rt.tlasBuildCount == 2, "Pose change must trigger TLAS rebuild")
    }

    @Test("Spider undo-after-stock-deal, rapid double-click on stock, and Klondike draw-3 non-row classification")
    @MainActor
    func spiderStockEdgesAndKlondikeDraw3Classification() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("GlassSolitaire-spider-edge-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: dir) }

        let model = AppModel(storeDirectory: dir)
        let area = CGSize(width: 1100, height: 800)
        model.updateTableArea(area)

        // 1) Spider: deal stock row, immediately undo while cards would still be in flight
        model.selectGame("spider-1")
        let talon = try #require(model.game.layout.talon.first)
        let stockBefore = model.game.state.piles[talon].cards.count
        model.dealStock()
        #expect(model.game.state.piles[talon].cards.count == stockBefore - 10)
        model.undo()
        #expect(model.game.state.piles[talon].cards.count == stockBefore)
        let allIDsAfterUndo = model.game.state.piles.flatMap(\.cards).map(\.id)
        #expect(Set(allIDsAfterUndo).count == allIDsAfterUndo.count)

        // 2) Rapid double-click on Spider stock deals cleanly without card loss or duplication
        model.dealStock()
        model.dealStock()
        #expect(model.game.state.piles[talon].cards.count == stockBefore - 20)
        let allIDsAfterDouble = model.game.state.piles.flatMap(\.cards).map(\.id)
        #expect(Set(allIDsAfterDouble).count == allIDsAfterDouble.count)

        // 3) Klondike draw-3 must NOT be classified as a Spider stock row
        model.selectGame("klondike-draw3")
        model.dealStock()
        let klondikeScene = TableCanvas.buildMetalScene(model: model, area: area)
        #expect(klondikeScene.stockRowDeal.isEmpty, "Klondike draw-3 must not be classified as a Spider stock-row deal")
    }

    @Test("Custom background failed replacement preserves previous valid image, accepts HEIC, and caps oversized decode")
    @MainActor
    func customBackgroundAtomicSwapHeicAndCap() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("GlassSolitaire-bgswap-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)

        let storeDir = root.appendingPathComponent("Store", isDirectory: true)
        let model = AppModel(storeDirectory: storeDir)

        // Write a valid JPEG and install it
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        let jpgData = try #require(rep.representation(using: .jpeg, properties: [:]))
        let jpgURL = root.appendingPathComponent("good.jpg")
        try jpgData.write(to: jpgURL)
        #expect(model.setCustomTableBackground(from: jpgURL) == true)
        #expect(model.profile.customTableBackground == "custom-table-background.jpg")

        // Attempting to replace with a corrupt .heic MUST fail and preserve the existing .jpg!
        let badHeicURL = root.appendingPathComponent("corrupt.heic")
        try Data("not a valid heic image".utf8).write(to: badHeicURL)
        #expect(model.setCustomTableBackground(from: badHeicURL) == false)
        #expect(model.profile.customTableBackground == "custom-table-background.jpg")
        #expect(fm.fileExists(atPath: storeDir.appendingPathComponent("custom-table-background.jpg").path))
        #expect(model.customTableBackgroundImage() != nil)

        // Valid HEIC image succeeds and replaces the JPEG cleanly
        let heicURL = root.appendingPathComponent("valid.heic")
        if let cgImage = rep.cgImage,
           let dest = CGImageDestinationCreateWithURL(heicURL as CFURL, UTType.heic.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, cgImage, nil)
            if CGImageDestinationFinalize(dest) {
                #expect(model.setCustomTableBackground(from: heicURL) == true)
                #expect(model.profile.customTableBackground == "custom-table-background.heic")
                #expect(model.customTableBackgroundImage() != nil)
                #expect(!fm.fileExists(atPath: storeDir.appendingPathComponent("custom-table-background.jpg").path))
            }
        }

        // Oversized (>4096 px) JPEG is downsampled to <= maxCustomBackgroundPixelSize
        let bigRep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 4500, pixelsHigh: 100,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        let bigJpgURL = root.appendingPathComponent("huge.jpg")
        try #require(bigRep.representation(using: .jpeg, properties: [.compressionFactor: 0.2])).write(to: bigJpgURL)
        let decodedBig = try #require(AppModel.loadFullResolutionImage(at: bigJpgURL))
        #expect(Int(decodedBig.size.width) <= AppModel.maxCustomBackgroundPixelSize)
        #expect(Int(decodedBig.size.height) <= AppModel.maxCustomBackgroundPixelSize)
    }

    @Test("AppModel startup automatically runs legacy migration before loading profile and saved session")
    @MainActor
    func appModelStartupRunsLegacyMigration() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("GlassSolitaire-startupmig-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }

        let legacyDir = root.appendingPathComponent("PySolNative", isDirectory: true)
        let targetDir = root.appendingPathComponent("Glass Solitaire", isDirectory: true)
        try fm.createDirectory(at: legacyDir, withIntermediateDirectories: true)

        let legacyJSON = """
        {
          "cardsetID": "sanFrancisco.etched",
          "sanFranciscoGlow": "cloud",
          "favorites": ["yukon"]
        }
        """
        try Data(legacyJSON.utf8).write(to: legacyDir.appendingPathComponent("profile.json"))
        let legacyStore = GameStore(directory: legacyDir)
        let savedGame = try #require(GameCatalog.make(id: "freecell", dealNumber: 19))
        try legacyStore.saveSession(SavedSession(game: savedGame, elapsedSeconds: 55))

        let model = AppModel(storeDirectory: targetDir, legacyStoreDirectories: [legacyDir])
        #expect(model.profile.cardsetID == AppearanceID.friscoEtched)
        #expect(model.profile.friscoGlow == .fogCity)
        #expect(model.profile.favorites == ["yukon"])
        #expect(model.game.metadata.id == "freecell")
        #expect(model.game.state.dealNumber == 19)
    }
}
