import AppKit
import SwiftUI
import simd
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Test func doubleClickFlightStaysSolidWithDryOverlap() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-klondike-overlap-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let model = AppModel(storeDirectory: directory)
    model.selectCardset(AppearanceID.builtinCardset)
    model.installGame(try plantedAceOverKing())
    let area = CGSize(width: 1100, height: 760)
    model.updateTableArea(area)

    let before = model.layout(in: area)
    let ace = try #require(before.cards.first { $0.cardID == 1 })
    _ = try #require(before.cards.first { $0.cardID == 13 })

    // Prime the motion engine on the initial table so the Ace starts at tableau column 1
    // and the Red King rests at column 3.
    let engine = CardMotionEngine()
    var t: CFTimeInterval = 1.0
    _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)

    model.doubleClick(.card(ace))

    let flown = try #require(model.layout(in: area).cards.first { $0.cardID == 1 })
    let held = model.presentationOffset(for: flown)
    #expect(hypot(held.width, held.height) > 20)
    #expect(model.game.state.piles[flown.pile].cards.last?.id == 1)

    // Clear AppModel's one-frame hold offset synchronously so the target scene places
    // the Ace at its foundation destination while CardMotionEngine drives the flight arc.
    model.clearFlight()

    let targetScene = TableCanvas.buildMetalScene(model: model, area: area)
    var bestCards: [CardInstance]?
    var bestAceRect: CGRect = .zero
    var bestOverlapArea: CGFloat = 0

    for _ in 0..<240 {
        t += 1.0 / 120.0
        let animated = engine.step(scene: targetScene, at: t)
        guard let aceInst = animated.first(where: { $0.cardID == 1 }),
              let kingInst = animated.first(where: { $0.cardID == 13 }) else { continue }
        let aceRect = CGRect(
            x: CGFloat(aceInst.center.x - aceInst.size.x / 2),
            y: CGFloat(aceInst.center.y - aceInst.size.y / 2),
            width: CGFloat(aceInst.size.x),
            height: CGFloat(aceInst.size.y)
        )
        let kingRect = CGRect(
            x: CGFloat(kingInst.center.x - kingInst.size.x / 2),
            y: CGFloat(kingInst.center.y - kingInst.size.y / 2),
            width: CGFloat(kingInst.size.x),
            height: CGFloat(kingInst.size.y)
        )
        let overlap = aceRect.intersection(kingRect)
        guard !overlap.isNull && !overlap.isEmpty else { continue }
        let areaOverlap = overlap.width * overlap.height
        let samplePt = CGPoint(x: aceRect.minX + 36, y: aceRect.minY + 28)
        let coversSample = kingRect.contains(samplePt)
        // Prefer frames where the white-paper sample point sits directly over the Red King.
        let score = areaOverlap + (coversSample ? 1_000_000 : 0)
        if score > bestOverlapArea {
            bestOverlapArea = score
            bestCards = animated
            bestAceRect = aceRect
        }
    }

    let overlapCards = try #require(bestCards, "Flying Ace never overlapped the Red King")
    #expect(bestOverlapArea > 0)

    // Render that exact mid-flight overlap frame through the real Metal pipeline offscreen.
    let renderer = try #require(MetalTableSupport.renderer)
    let scale: CGFloat = 2
    let atlas = try #require(renderer.cardAtlas(
        cardsetID: AppearanceID.builtinCardset,
        cardset: nil,
        classicDeckURL: model.classicDeckURL,
        friscoDeckURL: model.friscoDeckURL,
        art: model.art,
        theme: model.theme,
        backingScale: scale
    ))
    let uniforms = FeltUniforms.make(
        theme: model.theme,
        tile: nil,
        tileTexture: nil,
        scale: .tile,
        viewportPoints: area,
        pixelsPerPoint: scale
    )
    let image = try #require(renderer.renderCGImage(
        uniforms: uniforms,
        tile: nil,
        slots: targetScene.slots,
        slotGlyphs: targetScene.slotGlyphs,
        cards: overlapCards,
        pileBadges: targetScene.pileBadges,
        cardAtlas: atlas,
        canvasOrigin: .zero,
        contentClipPixels: nil,
        pixelWidth: Int(area.width * scale),
        pixelHeight: Int(area.height * scale),
        glass: targetScene.glassAppearance
    ))

    let paper = sampleOffscreenPaper(image, cardRect: bestAceRect, dx: 36, dy: 28, scale: scale)
    #expect(paper.red > 0.94)
    #expect(paper.green > 0.94)
    #expect(paper.blue > 0.92)
    #expect(abs(paper.red - paper.green) < 0.05)
}

@MainActor
@Test func stockDrawFlipsOnTheStockThenSlidesToTheWaste() async throws {
    try await expectStockDrawFliesAndFlipsMidAir(gameID: "klondike", drawCount: 1)
}

@MainActor
@Test func drawThreeStockCardsEachFlipAndSlideToTheWaste() async throws {
    try await expectStockDrawFliesAndFlipsMidAir(gameID: "klondike-draw3", drawCount: 3)
}

/// Regression for Klondike Draw 3: drawn cards leave the stock face-down, fly to the waste right away
/// and flip in 3D mid-air. They never turn face-up (or fan out) while parked on top of the stock.
@MainActor
@Test func klondikeDrawThreeCardsLeaveStockFaceDownAndFlipMidAir() async throws {
    try await expectStockDrawFliesAndFlipsMidAir(gameID: "klondike-draw3", drawCount: 3)
}

@MainActor
private func expectStockDrawFliesAndFlipsMidAir(gameID: String, drawCount: Int) async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }

    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-stock-draw-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let model = AppModel(storeDirectory: directory)
    model.installGame(try #require(GameCatalog.make(id: gameID, dealNumber: 1)))
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)

    let engine = CardMotionEngine()
    engine.setReduceMotionForTesting(false)
    var t: CFTimeInterval = 0
    engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
    model.performNewDeal()
    for _ in 0..<900 {
        t += 1.0 / 120
        engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
        if !engine.hasActiveMotion { break }
    }
    try await Task.sleep(for: .milliseconds(400))
    for _ in 0..<240 {
        t += 1.0 / 120
        engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
    }

    let talon = try #require(model.game.layout.talon.first)
    let waste = try #require(model.game.layout.waste.first)
    let before = model.layout(in: area)
    let stockRect = try #require(before.slots.first { $0.pile == talon }?.rect)
    let wasteRect = try #require(before.slots.first { $0.pile == waste }?.rect)
    let stockCenter = SIMD2<Float>(Float(stockRect.midX), Float(stockRect.midY))
    let wasteCenter = SIMD2<Float>(Float(wasteRect.midX), Float(wasteRect.midY))
    let wasteBefore = model.game.state.piles[waste].cards.count
    let stockTop = try #require(model.game.state.piles[talon].cards.last)
    func stockEdges(_ scene: MetalTableScene) -> Int {
        scene.cards.filter { ($0.flags & CardInstance.flagStackEdge) != 0 && Int($0.stackIndex) == talon }.count
    }
    let settled = TableCanvas.buildMetalScene(model: model, area: area)
    let edgesBefore = stockEdges(settled)

    #expect(model.canDealStock)
    model.dealStock()
    #expect(model.game.state.piles[waste].cards.count == wasteBefore + drawCount)
    #expect(model.stockDealIDs.count == drawCount)
    // Draw order: the old stock top is drawn first.
    let drawnOrder = model.game.state.piles[waste].cards.suffix(drawCount).map { Int32($0.id) }
    #expect(drawnOrder.first == Int32(stockTop.id))
    let drawn = Set(drawnOrder)
    // Each drawn card lands on its own waste fan slot (Draw 3: three distinct positions).
    let landedLayout = model.layout(in: area)
    var landingCenter: [Int32: SIMD2<Float>] = [:]
    for id in drawn {
        let rect = landedLayout.cards.first { Int32($0.cardID) == id }?.rect ?? wasteRect
        landingCenter[id] = SIMD2<Float>(Float(rect.midX), Float(rect.midY))
    }

    // Model level: a drawn card is never face-up while its target is still on the stock.
    var modelFaceUpOnStock = 0
    var departTime: [Int32: CFTimeInterval] = [:]
    var faceVisibleAfterLeaving: [Int32: Bool] = [:]
    var midAirFlip: Set<Int32> = []
    var landedOrder: [Int32] = []
    var wasLanded: Set<Int32> = []
    var initialFaceDownOnStock: Set<Int32> = []
    var faceUpParkedOnStock = 0
    var maxSpreadOnStock: Float = 0
    var minEdges = Int.max
    var frames = 0
    var duplicateFrames = 0
    var last = Date()
    let start = Date()
    while Date().timeIntervalSince(start) < 3.0 {
        try await Task.sleep(for: .milliseconds(6))
        let now = Date()
        t += now.timeIntervalSince(last)
        last = now
        for item in model.stockDeal where item.showingFace && near(item.rect, stockRect) {
            modelFaceUpOnStock += 1
        }
        let scene = TableCanvas.buildMetalScene(model: model, area: area)
        if !model.stockDealIDs.isEmpty { minEdges = min(minEdges, stockEdges(scene)) }
        let shot = engine.step(scene: scene, at: t)
        frames += 1
        let cards = shot.filter { drawn.contains($0.cardID) }
        // Each drawn card is drawn exactly once: no ghost copy revealed on the waste.
        if !model.stockDealIDs.isEmpty, cards.count != drawn.count { duplicateFrames += 1 }
        if frames <= 2 {
            for c in cards where simd_distance(c.center, stockCenter) < 4 && cos(c.flipAngle) < 0 {
                initialFaceDownOnStock.insert(c.cardID)
            }
        }
        // Cards still parked on the stock that show their face, and how far apart they are spread there.
        let parked = cards.filter { simd_distance(c0($0), stockCenter) < 2 }
        for c in parked where cos(c.flipAngle) > 0.2 { faceUpParkedOnStock += 1 }
        if parked.count >= 2 {
            let xs = parked.map { $0.center.x }
            let spread = (xs.max() ?? 0) - (xs.min() ?? 0)
            maxSpreadOnStock = max(maxSpreadOnStock, spread)
        }
        for c in cards {
            let dStock = simd_distance(c.center, stockCenter)
            if departTime[c.cardID] == nil, dStock > 3 {
                departTime[c.cardID] = t
                // Still showing its back when it starts moving.
                faceVisibleAfterLeaving[c.cardID] = cos(c.flipAngle) < 0
            }
            // Mid-air: clearly away from the stock, not yet on the waste, turning (edge or face).
            let target = landingCenter[c.cardID] ?? wasteCenter
            if dStock > 20, simd_distance(c.center, target) > 12, abs(cos(c.flipAngle)) < 0.9 {
                midAirFlip.insert(c.cardID)
            }
            if departTime[c.cardID] != nil, simd_distance(c.center, target) < 2, cos(c.flipAngle) > 0.9,
               !wasLanded.contains(c.cardID) {
                wasLanded.insert(c.cardID)
                landedOrder.append(c.cardID)
            }
        }
        if model.stockDealIDs.isEmpty, frames > 10, wasLanded.count == drawCount { break }
    }

    #expect(modelFaceUpOnStock == 0, "a drawn card was face-up while still targeted on the stock")
    #expect(initialFaceDownOnStock == drawn, "drawn cards must start face-down on the stock")
    #expect(faceUpParkedOnStock == 0, "a drawn card turned face-up while parked on the stock")
    #expect(maxSpreadOnStock < 3, "drawn cards fanned out on top of the stock: \(maxSpreadOnStock)")
    #expect(departTime.count == drawCount)
    for id in drawn {
        #expect(faceVisibleAfterLeaving[id] == true, "card \(id) had already turned before leaving the stock")
    }
    #expect(midAirFlip == drawn, "every drawn card must flip while flying")
    #expect(duplicateFrames == 0, "a drawn card appeared twice in some frames")
    #expect(landedOrder == drawnOrder, "drawn cards land on the waste in draw order")
    if drawCount > 1 {
        let times = drawnOrder.map { departTime[$0] ?? 0 }
        for i in 1..<times.count {
            let gap = times[i] - times[i - 1]
            #expect(gap >= 0.03, "stagger too short: \(gap)")
            #expect(gap <= 0.10, "stagger too long: \(gap)")
        }
    }
    if edgesBefore > 0 {
        #expect(minEdges >= edgesBefore, "stock depth dropped during the draw: before \(edgesBefore) min \(minEdges)")
    }
    #expect(model.stockDeal.isEmpty)
    #expect(model.stockDealIDs.isEmpty)

    let after = model.layout(in: area)
    let wasteCards = after.cards.filter { $0.pile == waste }.sorted { $0.rect.minX < $1.rect.minX }
    #expect(wasteCards.count == drawCount)
    #expect(near(wasteCards[0].rect, wasteRect))
    #expect(wasteCards.map { Int32($0.cardID) } == drawnOrder)
    for i in 1..<wasteCards.count {
        #expect(wasteCards[i].rect.minX - wasteCards[i - 1].rect.minX > after.metrics.width * 0.2)
        #expect(wasteCards[i].z > wasteCards[i - 1].z)
    }
    #expect(model.game.state.piles[waste].cards.last?.faceUp == true)
    #expect(model.game.state.piles[talon].cards.contains { $0.id == stockTop.id } == false)

    model.undo()
    #expect(model.stockDeal.isEmpty)
    #expect(model.stockDealIDs.isEmpty)
    #expect(model.game.state.piles[talon].cards.last?.id == stockTop.id)
    let undone = model.layout(in: area).cards.filter { $0.cardID == stockTop.id }
    #expect(undone.count == 1)
    #expect(undone[0].pile == talon)

    model.redo()
    #expect(model.stockDealIDs.count == drawCount)
    let redoDeadline = Date().addingTimeInterval(4)
    while Date() < redoDeadline, !model.stockDealIDs.isEmpty {
        try await Task.sleep(for: .milliseconds(12))
    }
    #expect(model.stockDeal.isEmpty)
    #expect(model.stockDealIDs.isEmpty)
    let redone = model.layout(in: area).cards.filter { $0.pile == waste }.sorted { $0.rect.minX < $1.rect.minX }
    #expect(redone.count == drawCount)
    #expect(near(redone[0].rect, wasteRect))
}

private func c0(_ c: CardInstance) -> SIMD2<Float> { c.center }

private struct PaperSample {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat
}

private func sampleOffscreenPaper(_ image: CGImage, cardRect: CGRect, dx: CGFloat, dy: CGFloat, scale: CGFloat) -> PaperSample {
    let rep = NSBitmapImageRep(cgImage: image)
    let x = Int(((cardRect.minX + dx) * scale).rounded())
    let y = Int(((cardRect.minY + dy) * scale).rounded())
    guard x >= 0, y >= 0, x < rep.pixelsWide, y < rep.pixelsHigh,
          let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
        return PaperSample(red: 0, green: 0, blue: 0)
    }
    return PaperSample(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
}

private func near(_ rect: CGRect, _ other: CGRect) -> Bool {
    abs(rect.midX - other.midX) < 3 && abs(rect.midY - other.midY) < 3
}

private func plantedAceOverKing() throws -> PlayableGame {
    var game = TableauGame(variant: .klondike, dealNumber: 3)
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let columns = game.layout.tableau
    game.state.piles[columns[0]].cards = [
        Card(id: 10, suit: .clubs, rank: .king, faceUp: false),
        Card(id: 11, suit: .hearts, rank: .five, faceUp: true)
    ]
    game.state.piles[columns[1]].cards = [
        Card(id: 12, suit: .diamonds, rank: .king, faceUp: true),
        Card(id: 1, suit: .spades, rank: .ace, faceUp: true)
    ]
    // The ace flies across this red king, so a see-through card would pick up the red.
    game.state.piles[columns[3]].cards = [Card(id: 13, suit: .hearts, rank: .king, faceUp: true)]
    game.state.piles[game.layout.talon[0]].cards = [Card(id: 20, suit: .diamonds, rank: .nine, faceUp: false)]
    game.state.piles[game.layout.waste[0]].cards = [Card(id: 21, suit: .clubs, rank: .eight, faceUp: true)]
    game.state.won = false
    game.state.moveCount = 0
    return PlayableGame(game: game)
}
