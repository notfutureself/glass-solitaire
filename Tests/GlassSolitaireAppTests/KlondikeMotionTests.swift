import AppKit
import SwiftUI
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
    try await expectStockDraw(gameID: "klondike", drawCount: 1)
}

@MainActor
@Test func drawThreeStockCardsEachFlipAndSlideToTheWaste() async throws {
    try await expectStockDraw(gameID: "klondike-draw3", drawCount: 3)
}

@MainActor
private func expectStockDraw(gameID: String, drawCount: Int) async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }

    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-stock-draw-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let model = AppModel(storeDirectory: directory)
    model.stockFlightPace = 0.45
    model.installGame(try #require(GameCatalog.make(id: gameID, dealNumber: 1)))
    model.updateTableArea(CGSize(width: 1100, height: 800))

    let talon = try #require(model.game.layout.talon.first)
    let waste = try #require(model.game.layout.waste.first)
    let before = model.layout(in: model.tableArea)
    let stockRect = try #require(before.slots.first { $0.pile == talon }?.rect)
    let wasteRect = try #require(before.slots.first { $0.pile == waste }?.rect)
    let wasteBefore = model.game.state.piles[waste].cards.count
    let stockTop = try #require(model.game.state.piles[talon].cards.last)

    model.dealStock()
    #expect(model.game.state.piles[waste].cards.count == wasteBefore + drawCount)
    #expect(model.stockDealIDs.count == drawCount)

    var seenFlipOnStock = 0
    var seenSlide = 0
    var lastStarted = Set<Int>()
    let deadline = Date().addingTimeInterval(4)
    while Date() < deadline, !model.stockDealIDs.isEmpty || model.stockDeal.isEmpty && seenFlipOnStock == 0 {
        if let current = model.stockDeal.last {
            if !lastStarted.contains(current.cardID) {
                #expect(current.showingFace == false)
                #expect(near(current.rect, stockRect))
                lastStarted.insert(current.cardID)
            }
            if current.showingFace, near(current.rect, stockRect) {
                seenFlipOnStock += 1
            }
            let towardWaste = abs(current.rect.midX - wasteRect.midX) + 8 < abs(stockRect.midX - wasteRect.midX)
            if current.showingFace, towardWaste {
                seenSlide += 1
            }
        }
        if seenFlipOnStock >= drawCount, seenSlide >= drawCount, model.stockDealIDs.isEmpty {
            break
        }
        try await Task.sleep(for: .milliseconds(12))
        if model.stockDealIDs.isEmpty, seenFlipOnStock > 0 {
            break
        }
    }

    #expect(seenFlipOnStock >= 1)
    #expect(seenSlide >= 1)
    #expect(lastStarted.count == drawCount)
    #expect(model.stockDeal.isEmpty)
    #expect(model.stockDealIDs.isEmpty)

    let after = model.layout(in: model.tableArea)
    let wasteCards = after.cards.filter { $0.pile == waste }
    #expect(wasteCards.count == 1)
    #expect(near(wasteCards[0].rect, wasteRect))
    #expect(model.game.state.piles[waste].cards.last?.faceUp == true)
    #expect(model.game.state.piles[talon].cards.contains { $0.id == stockTop.id } == false)

    model.undo()
    #expect(model.stockDeal.isEmpty)
    #expect(model.stockDealIDs.isEmpty)
    #expect(model.game.state.piles[talon].cards.last?.id == stockTop.id)
    let undone = model.layout(in: model.tableArea).cards.filter { $0.cardID == stockTop.id }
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
    let redone = model.layout(in: model.tableArea).cards.filter { $0.pile == waste }
    #expect(redone.count == 1)
    #expect(near(redone[0].rect, wasteRect))
}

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
