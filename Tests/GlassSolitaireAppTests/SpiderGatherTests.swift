import CoreGraphics
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Test func spiderDragStartsSpreadAndFliesDirectlyToFoundation() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-spider-gather-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.suitGatherPace = 0.05
    let planted = try plantedSpiderJoin()
    model.installGame(planted.game)
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)

    let geometry = model.layout(in: area)
    let ace = try #require(geometry.cards.first { $0.cardID == planted.ace })
    let destination = try #require(geometry.slots.first { $0.pile == planted.column })
    model.updateDrag(frame: ace, translation: CGSize(width: 18, height: 10))
    model.endDrag(
        at: CGPoint(x: destination.rect.midX + 16, y: destination.rect.maxY - 8),
        area: area
    )

    let housed = model.game.layout.foundations.reduce(0) { $0 + model.game.state.piles[$1].cards.count }
    #expect(housed == 13)
    #expect(model.game.state.score == 13)
    #expect(model.suitGather.count == 13)

    // All 13 cards start at their actual spread tableau positions (NOT snapped to the King or column top).
    let xs = Set(model.suitGather.map { ($0.rect.minX * 10).rounded() })
    #expect(xs.count == 1)
    #expect(abs((model.suitGather.first?.rect.minX ?? 0) - destination.rect.minX) < 1)
    let distinctYs = Set(model.suitGather.map { Int($0.rect.minY.rounded()) })
    #expect(distinctYs.count == 13)
    let kingFrame = try #require(model.suitGather.min { $0.index < $1.index })
    // There is a Five above the King in plantedSpiderJoin, so the King must NOT snap to the column's top slot.
    #expect(kingFrame.rect.minY > destination.rect.minY + 4)
    let aceFrame = try #require(model.suitGather.max { $0.index < $1.index })
    #expect(aceFrame.cardID == planted.ace)
    #expect(aceFrame.rect.minY == model.suitGather.map(\.rect.minY).max())

    // Cards fly directly to the destination foundation slot (never collapsing to the column top slot).
    let foundation = try #require(model.game.layout.foundations.first)
    let home = try #require(model.layout(in: area).slots.first { $0.pile == foundation })
    var reachedFoundation = false
    for _ in 0..<80 {
        if model.suitGather.isEmpty {
            reachedFoundation = true
            break
        }
        let allAtHome = model.suitGather.allSatisfy { frame in
            abs(frame.rect.minX - home.rect.minX) < 1
                && abs(frame.rect.minY - home.rect.minY) < 1
                && frame.pile == foundation
        }
        if allAtHome {
            reachedFoundation = true
            break
        }
        // Must never collapse into a tight stack at the tableau column's top slot.
        let collapsedAtColumnTop = model.suitGather.allSatisfy { frame in
            abs(frame.rect.minX - destination.rect.minX) < 1
                && abs(frame.rect.minY - destination.rect.minY) < 1
        }
        #expect(!collapsedAtColumnTop)
        try await Task.sleep(for: .milliseconds(10))
    }
    #expect(reachedFoundation)
}

@MainActor
@Test func spiderStockDealStartsSpreadAndFliesDirectlyToFoundation() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-spider-deal-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.suitGatherPace = 0.05
    let planted = try plantedSpiderDeal()
    model.installGame(planted)
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)
    #expect(model.canDealStock)
    model.dealStock()

    let housed = model.game.layout.foundations.reduce(0) { $0 + model.game.state.piles[$1].cards.count }
    #expect(housed == 13)
    #expect(model.suitGather.count == 13)
    let distinctYs = Set(model.suitGather.map { Int($0.rect.minY.rounded()) })
    #expect(distinctYs.count == 13)

    let foundation = try #require(model.game.layout.foundations.first)
    let home = try #require(model.layout(in: area).slots.first { $0.pile == foundation })
    var reachedFoundation = false
    for _ in 0..<80 {
        if model.suitGather.isEmpty {
            reachedFoundation = true
            break
        }
        if model.suitGather.allSatisfy({ abs($0.rect.minX - home.rect.minX) < 1 && abs($0.rect.minY - home.rect.minY) < 1 }) {
            reachedFoundation = true
            break
        }
        try await Task.sleep(for: .milliseconds(10))
    }
    #expect(reachedFoundation)
}

@MainActor
@Test func spiderFoundationPlaceholderPersistsDuringGatherAndAfterUndo() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-spider-placeholder-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.suitGatherPace = 1
    let planted = try plantedSpiderJoin()
    model.installGame(planted.game)
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)

    let foundation = try #require(model.game.layout.foundations.first)
    let beforeGeometry = model.layout(in: area)
    let foundationSlot = try #require(beforeGeometry.slots.first { $0.pile == foundation })
    let ace = try #require(beforeGeometry.cards.first { $0.cardID == planted.ace })
    let destination = try #require(beforeGeometry.slots.first { $0.pile == planted.column })

    #expect(model.placeholder(for: foundationSlot) == "A")

    // Complete the K->A run.
    model.updateDrag(frame: ace, translation: CGSize(width: 18, height: 10))
    model.endDrag(
        at: CGPoint(x: destination.rect.midX + 16, y: destination.rect.maxY - 8),
        area: area
    )
    #expect(model.suitGather.count == 13)

    // While the 13 cards are still gathering/flying, the destination foundation MUST keep its "A" placeholder.
    #expect(model.placeholder(for: foundationSlot) == "A")
    let sceneDuringGather = TableCanvas.buildMetalScene(model: model, area: area)
    let foundationGlyphsDuring = sceneDuringGather.slotGlyphs.filter { $0.text == "A" }
    #expect(foundationGlyphsDuring.count == model.game.layout.foundations.count)
    let hasFoundationSlotDuring = sceneDuringGather.slots.contains { slot in
        abs(slot.center.x - Float(foundationSlot.rect.midX)) < 1
            && abs(slot.center.y - Float(foundationSlot.rect.minY + beforeGeometry.metrics.height / 2)) < 1
    }
    #expect(hasFoundationSlotDuring)

    // Undo immediately: foundation is empty again and MUST still show its "A" slot and glyph.
    model.undo()
    #expect(model.game.state.piles[foundation].cards.isEmpty)
    #expect(model.placeholder(for: foundationSlot) == "A")
    let sceneAfterUndo = TableCanvas.buildMetalScene(model: model, area: area)
    let foundationGlyphsAfterUndo = sceneAfterUndo.slotGlyphs.filter { $0.text == "A" }
    #expect(foundationGlyphsAfterUndo.count == model.game.layout.foundations.count)
    let hasFoundationSlotAfterUndo = sceneAfterUndo.slots.contains { slot in
        abs(slot.center.x - Float(foundationSlot.rect.midX)) < 1
            && abs(slot.center.y - Float(foundationSlot.rect.minY + beforeGeometry.metrics.height / 2)) < 1
    }
    #expect(hasFoundationSlotAfterUndo)
}

private struct SpiderJoin {
    var game: PlayableGame
    var column: Int
    var ace: Int
}

private func plantedSpiderJoin() throws -> SpiderJoin {
    var game = try #require(GameCatalog.make(id: "spider-1", dealNumber: 2))
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let tableau = game.layout.tableau
    var run: [Card] = []
    var nextID = 1
    for rank in Rank.allCases.reversed() where rank != .ace {
        run.append(Card(id: nextID, suit: .spades, rank: rank, faceUp: true))
        nextID += 1
    }
    game.state.piles[tableau[0]].cards = [Card(id: 90, suit: .spades, rank: .five, faceUp: true)] + run
    let ace = Card(id: 13, suit: .spades, rank: .ace, faceUp: true)
    game.state.piles[tableau[1]].cards = [ace]
    for column in tableau.dropFirst(2) {
        game.state.piles[column].cards = [Card(id: 100 + column, suit: .spades, rank: .nine, faceUp: true)]
    }
    game.state.won = false
    game.state.score = 0
    game.state.moveCount = 0
    return SpiderJoin(game: game, column: tableau[0], ace: ace.id)
}

private func plantedSpiderDeal() throws -> PlayableGame {
    var game = try #require(GameCatalog.make(id: "spider-1", dealNumber: 2))
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let tableau = game.layout.tableau
    var nextID = 1
    var run: [Card] = []
    for rank in Rank.allCases.reversed() where rank != .ace {
        run.append(Card(id: nextID, suit: .spades, rank: rank, faceUp: true))
        nextID += 1
    }
    game.state.piles[tableau[0]].cards = run
    for column in tableau.dropFirst() {
        game.state.piles[column].cards = [Card(id: 100 + column, suit: .spades, rank: .eight, faceUp: true)]
    }
    let talon = try #require(game.layout.talon.first)
    var stock: [Card] = []
    for column in tableau.dropFirst().reversed() {
        stock.append(Card(id: 200 + column, suit: .spades, rank: .seven, faceUp: false))
    }
    stock.append(Card(id: 13, suit: .spades, rank: .ace, faceUp: false))
    game.state.piles[talon].cards = stock
    game.state.won = false
    game.state.score = 0
    return game
}
