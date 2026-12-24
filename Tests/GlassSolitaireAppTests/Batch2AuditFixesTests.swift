import CoreGraphics
import Foundation
import Metal
import simd
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Test func metalRendererReusesCardInstanceBuffersAcrossFrames() throws {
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

    // 104 cards (Spider size): 104 * 112 B = 11,648 B (> 4096 B setVertexBytes cap).
    var cards: [CardInstance] = []
    cards.reserveCapacity(104)
    for i in 0..<104 {
        var inst = CardInstance(
            center: SIMD2(Float(60 + (i % 10) * 32), Float(80 + (i / 10) * 18)),
            size: SIMD2(64, 90),
            elevation: i >= 96 ? 0.5 : 0.0,
            rotationZ: 0,
            scaleX: 1,
            scaleY: 1,
            cornerRadius: 6,
            sliceIndex: UInt32(i % 52),
            overlaySlice: CardInstance.noOverlay,
            ringWidth: 0,
            highlightColor: .zero,
            opacity: 1,
            borderAlpha: 0.25,
            cardScale: 1,
            flags: i >= 96 ? CardInstance.flagMoving : 0
        )
        inst.cardID = Int32(i + 1)
        cards.append(inst)
    }

    var uniforms = FeltUniforms.make(
        theme: .classicGreen,
        tile: nil,
        tileTexture: nil,
        scale: .tile,
        viewportPoints: CGSize(width: 480, height: 320),
        pixelsPerPoint: 1
    )
    uniforms.grainStrength = 0

    for _ in 0..<10 {
        let pixels = renderer.renderOffscreen(
            uniforms: uniforms,
            tile: nil,
            cards: cards,
            cardAtlas: atlas,
            pixelWidth: 480,
            pixelHeight: 320
        )
        #expect(pixels != nil)
    }

    // Ring has 3 slots, so 10 frames must allocate at most 3 MTLBuffers (not 10+).
    #expect(renderer.cardInstanceBufferAllocations >= 1)
    #expect(renderer.cardInstanceBufferAllocations <= 3)
}

@MainActor
@Test func cardAtlasUpdatesOnlyBackSliceWhenOnlyFeltThemeChanges() throws {
    let renderer = try MetalTableRenderer()
    let art = CardArt()

    let green = try #require(renderer.cardAtlas(
        cardsetID: AppearanceID.builtinCardset,
        cardset: nil,
        classicDeckURL: nil,
        art: art,
        theme: .classicGreen,
        backingScale: 2
    ))
    #expect(renderer.fullAtlasBuildCount == 1)
    #expect(renderer.backOnlyAtlasUpdateCount == 0)

    let blue = try #require(renderer.cardAtlas(
        cardsetID: AppearanceID.builtinCardset,
        cardset: nil,
        classicDeckURL: nil,
        art: art,
        theme: .royalBlue,
        backingScale: 2
    ))
    // Reuses the exact same 57-slice MTLTexture, updating only slice 52.
    #expect(green.texture === blue.texture)
    #expect(blue.key.backTheme == .royalBlue)
    #expect(renderer.fullAtlasBuildCount == 1)
    #expect(renderer.backOnlyAtlasUpdateCount == 1)
}

@MainActor
@Test func shaderOpaqueInteriorEarlyOutPreservesCardAndSoftShadow() throws {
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

    var card = CardInstance(
        center: SIMD2(120, 120),
        size: SIMD2(86, 120),
        elevation: 0.5,
        rotationZ: 0,
        scaleX: 1,
        scaleY: 1,
        cornerRadius: 8,
        sliceIndex: CardSliceLayout.faceSlice(suit: .spades, rank: .ace),
        overlaySlice: CardInstance.noOverlay,
        ringWidth: 0,
        highlightColor: .zero,
        opacity: 1,
        borderAlpha: 0.25,
        cardScale: 1,
        flags: 0
    )
    card.cardID = 1

    var uniforms = FeltUniforms.make(
        theme: .classicGreen,
        tile: nil,
        tileTexture: nil,
        scale: .tile,
        viewportPoints: CGSize(width: 240, height: 240),
        pixelsPerPoint: 1
    )
    uniforms.grainStrength = 0

    let pixels = try #require(renderer.renderOffscreen(
        uniforms: uniforms,
        tile: nil,
        cards: [card],
        cardAtlas: atlas,
        pixelWidth: 240,
        pixelHeight: 240
    ))

    func luma(x: Int, y: Int) -> Int {
        let idx = (y * 240 + x) * 4
        return Int(pixels[idx]) + Int(pixels[idx + 1]) + Int(pixels[idx + 2])
    }

    // Center of Ace of Spades has bright white paper near (95, 95).
    let cardPaper = luma(x: 95, y: 95)
    // Shadow drops below the bottom edge (y = 180 + 4 = 184) and must be darker than distant felt (10, 10).
    let distantFelt = luma(x: 10, y: 10)
    let shadowEdge = luma(x: 120, y: 184)
    #expect(cardPaper > distantFelt + 200)
    #expect(shadowEdge < distantFelt)
}

@MainActor
@Test func knownSolvableDealsCachesMergedResultsAndInvalidatesOnUpdate() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solvable-cache-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)

    model.bundledSolvableDeals["klondike"] = SolvableDealList(gameID: "klondike", deals: [10, 2, 7], nextDeal: 11)
    model.localSolvableDeals["klondike"] = SolvableDealList(gameID: "klondike", deals: [5, 7, 1], nextDeal: 12)
    let startMerges = model.solvableDealMergeCount

    for _ in 0..<10 {
        let deals = model.knownSolvableDeals(for: "klondike")
        #expect(deals == [1, 2, 5, 7, 10])
        #expect(model.knownSolvableCount(for: "klondike") == 5)
    }
    #expect(model.solvableDealMergeCount == startMerges + 1)

    // Updating localSolvableDeals must invalidate the cache automatically.
    model.localSolvableDeals["klondike"] = SolvableDealList(gameID: "klondike", deals: [5, 7, 1, 99], nextDeal: 100)
    let updated = model.knownSolvableDeals(for: "klondike")
    #expect(updated == [1, 2, 5, 7, 10, 99])
    #expect(model.solvableDealMergeCount == startMerges + 2)
}

@Test func winnabilitySolverThrottlesProgressAndKeysAreDeterministic() throws {
    let gameA = try #require(GameCatalog.make(id: "freecell", dealNumber: 1))
    let gameB = try #require(GameCatalog.make(id: "freecell", dealNumber: 1))
    #expect(SolverPosition.key(of: gameA) == SolverPosition.key(of: gameB))

    final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func increment() {
            lock.lock()
            count += 1
            lock.unlock()
        }
        var value: Int {
            lock.lock()
            defer { lock.unlock() }
            return count
        }
    }
    let counter = Counter()
    let result = WinnabilitySolver.solve(
        game: gameA,
        budget: SolverBudget(maxNodes: 4_000, maxSeconds: 0.5, maxTableEntries: 10_000),
        control: SolverControl(),
        progress: { _ in counter.increment() }
    )
    #expect(result.nodes > 0)
    // At least node 1 + finish, and far fewer than unthrottled (nodes / 400 + 2 would be ~12 for 4000 nodes;
    // with 80ms throttle, 4000 nodes finishes in milliseconds so callbacks stay tiny).
    #expect(counter.value >= 1)
    #expect(counter.value <= 10)
}
