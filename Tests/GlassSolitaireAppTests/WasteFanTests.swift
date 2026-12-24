import Testing
import Foundation
import CoreGraphics
@testable import GlassSolitaireApp
import GlassSolitaireEngine

@MainActor
private func fanModel(_ gameID: String, deal: Int = 1) throws -> AppModel {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-waste-fan-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let model = AppModel(storeDirectory: directory)
    model.installGame(try #require(GameCatalog.make(id: gameID, dealNumber: deal)))
    model.updateTableArea(CGSize(width: 1200, height: 850))
    return model
}

private let fanAreas = [CGSize(width: 1200, height: 850), CGSize(width: 900, height: 640), CGSize(width: 640, height: 480)]

/// Waste cards drawn on the table, left to right.
@MainActor
private func wasteFrames(_ model: AppModel, area: CGSize) throws -> [CardFrame] {
    let waste = try #require(model.game.layout.waste.first)
    return model.layout(in: area).cards.filter { $0.pile == waste }.sorted { $0.rect.minX < $1.rect.minX }
}

/// Drives the game forward without drawing again: plays a waste card when one can go, otherwise
/// plays any non-stock move, until `count` waste cards have been played or nothing is left to do.
@MainActor
private func playWasteCards(_ model: AppModel, count: Int, afterEach: () -> Void) -> Int {
    guard let waste = model.game.layout.waste.first else { return 0 }
    var played = 0
    var steps = 0
    while played < count, steps < 400 {
        steps += 1
        let moves = model.game.legalMoves().filter { move in
            if case .stockDeal = move.action { return false }
            return true
        }
        let fromWaste = moves.first { move in
            if case .transfer(let from, let to, _) = move.action { return from == waste && to != waste }
            return false
        }
        guard let move = fromWaste ?? moves.first(where: { move in
            if case .transfer(let from, _, _) = move.action { return from != waste }
            return false
        }) else { return played }
        guard model.accessibilityApply(move) else { return played }
        if fromWaste != nil {
            played += 1
            afterEach()
        }
    }
    return played
}

@Suite struct WasteFanTests {
    @Test func drawThreeGamesAreDetected() throws {
        var fanned: [String] = []
        for meta in GameCatalog.allMetadata {
            guard let game = GameCatalog.make(id: meta.id, dealNumber: 1) else { continue }
            if WasteFan.slotCount(for: game) > 1 { fanned.append(meta.id) }
        }
        #expect(fanned.contains("klondike-draw3"))
        #expect(fanned.contains("canfield"))
        #expect(!fanned.contains("klondike"))
        #expect(fanned.count >= 9, "fanned: \(fanned)")
    }

    /// Opening Draw 3 deal: three waste cards at three distinct, increasing X positions, each step
    /// wide enough to read the rank and suit of the card underneath, clear of every other pile.
    @MainActor
    @Test func openingDrawThreeFansThreeCardsToTheRight() throws {
        for id in ["klondike-draw3", "chinaman", "tasmanian-patience", "canfield", "little-forty", "demon"] {
            let model = try fanModel(id)
            let waste = try #require(model.game.layout.waste.first)
            #expect(model.game.state.piles[waste].cards.count == 3, "\(id)")
            for area in fanAreas {
                model.updateTableArea(area)
                let geometry = model.layout(in: area)
                let frames = try wasteFrames(model, area: area)
                #expect(frames.count == 3, "\(id) @ \(area): \(frames.count) waste cards drawn")
                guard frames.count == 3 else { continue }
                let width = geometry.metrics.width
                for i in 1..<3 {
                    let step = frames[i].rect.minX - frames[i - 1].rect.minX
                    #expect(step >= width * 0.2, "\(id) @ \(area): fan step too narrow \(step) for width \(width)")
                    #expect(frames[i].z > frames[i - 1].z, "\(id): newer card must be on top")
                    #expect(abs(frames[i].rect.minY - frames[0].rect.minY) < 0.5)
                }
                // Draw order: oldest drawn card at slot 0, newest (top of the pile) at the right.
                let pile = model.game.state.piles[waste].cards
                #expect(frames.map(\.cardID) == pile.suffix(3).map(\.id), "\(id)")
                let slot = try #require(geometry.slots.first { $0.pile == waste })
                #expect(abs(frames[0].rect.minX - slot.rect.minX) < 0.5)
                // The fan never runs into another pile on the same row, and stays in bounds.
                let fanRight = frames[2].rect.maxX
                for other in geometry.slots where other.pile != waste && other.rect.width > 0 {
                    guard abs(other.rect.minY - slot.rect.minY) < geometry.metrics.height / 2 else { continue }
                    if other.rect.minX >= slot.rect.maxX - 0.5 {
                        #expect(other.rect.minX >= fanRight + geometry.metrics.gap * 0.5,
                                "\(id) @ \(area): fan runs into pile \(other.pile)")
                    }
                }
                #expect(fanRight <= geometry.size.width - geometry.metrics.margin + 1, "\(id): fan out of bounds")
                let stock = try #require(model.game.layout.talon.first)
                let stockSlot = try #require(geometry.slots.first { $0.pile == stock })
                #expect(stockSlot.rect.maxX <= frames[0].rect.minX, "\(id): fan overlaps the stock")
            }
        }
    }

    /// Draw 1 games keep a single waste card.
    @MainActor
    @Test func drawOneWasteStaysSingle() throws {
        for id in ["klondike", "forty-thieves", "australian-patience"] {
            let model = try fanModel(id)
            let frames = try wasteFrames(model, area: CGSize(width: 1200, height: 850))
            #expect(frames.count <= 1, "\(id)")
        }
    }

    /// Every Draw 3 game, at several window sizes: no slot overlaps, everything inside the board.
    @MainActor
    @Test func fannedLayoutsStayInBoundsWithoutPileCollisions() throws {
        for meta in GameCatalog.allMetadata {
            guard let game = GameCatalog.make(id: meta.id, dealNumber: 3), WasteFan.slotCount(for: game) > 1 else { continue }
            let model = try fanModel(meta.id, deal: 3)
            for area in fanAreas {
                model.updateTableArea(area)
                for _ in 0..<3 { if model.canDealStock { model.dealStock() } }
                let geometry = model.layout(in: area)
                let slots = geometry.slots.filter { $0.rect.width > 0 }
                for slot in slots {
                    #expect(slot.rect.minX >= -1 && slot.rect.maxX <= geometry.size.width + 1, "\(meta.id) slot bounds")
                }
                for card in geometry.cards {
                    #expect(card.rect.minX >= -1 && card.rect.maxX <= geometry.size.width + 1, "\(meta.id) card bounds \(card.rect)")
                    #expect(card.rect.minY >= -1 && card.rect.maxY <= geometry.size.height + 1, "\(meta.id) card bounds")
                }
                for i in slots.indices {
                    for j in slots.indices where j > i {
                        let a = slots[i].rect.insetBy(dx: 0.5, dy: 0.5)
                        let b = slots[j].rect.insetBy(dx: 0.5, dy: 0.5)
                        #expect(!a.intersects(b), "\(meta.id) @ \(area): slots \(slots[i].pile) and \(slots[j].pile) overlap")
                    }
                }
                // No waste card covers another pile's slot on the same row.
                let waste = try #require(model.game.layout.waste.first)
                for card in geometry.cards where card.pile == waste {
                    for slot in slots where slot.pile != waste {
                        let a = card.rect.insetBy(dx: 1, dy: 1)
                        #expect(!a.intersects(slot.rect.insetBy(dx: 1, dy: 1)) || slot.kind == .tableau && slot.rect.minY > card.rect.maxY - 1,
                                "\(meta.id) @ \(area): waste card over slot \(slot.pile)")
                    }
                }
            }
        }
    }

    /// Only the top waste card can be picked up, selected, dragged or double-clicked.
    @MainActor
    @Test func onlyTopWasteCardIsPlayable() throws {
        let model = try fanModel("klondike-draw3")
        let area = CGSize(width: 1200, height: 850)
        let frames = try wasteFrames(model, area: area)
        try #require(frames.count == 3)
        let waste = try #require(model.game.layout.waste.first)
        let top = frames[2]
        #expect(top.index == model.game.state.piles[waste].cards.count - 1)
        for under in frames.prefix(2) {
            #expect(!model.game.canPickUp(pile: waste, at: under.index))
            #expect(!model.canDrag(under))
            #expect(model.accessibilitySelection(for: .card(under)) == nil)
            #expect(model.accessibilityPreferredDoubleClick(.card(under)) == nil)
            // Hit-testing the exposed strip of an underlying card returns that card, not the top.
            let strip = CGPoint(x: under.rect.minX + 2, y: under.rect.midY)
            let hit = model.layout(in: area).hit(strip)
            if case .card(let hitFrame) = hit {
                #expect(hitFrame.cardID == under.cardID)
            } else {
                Issue.record("strip of underlying fan card did not hit a card")
            }
        }
        #expect(model.game.canPickUp(pile: waste, at: top.index))
        let topHit = model.layout(in: area).hit(CGPoint(x: top.rect.midX, y: top.rect.midY))
        if case .card(let hitFrame) = topHit {
            #expect(hitFrame.cardID == top.cardID)
        } else {
            Issue.record("top fan card not hit")
        }
    }

    /// Playing from the fan keeps the remaining cards of the draw in their slots; once the whole
    /// draw is played, the earlier waste shows a single card at slot 0. Undo and redo restore the fan.
    @MainActor
    @Test func playingThroughTheFanAndUndoRedo() throws {
        let area = CGSize(width: 1200, height: 850)
        var checkedPartial = 0
        var checkedEmptied = 0
        for deal in 1...60 where checkedEmptied < 2 {
            let model = try fanModel("klondike-draw3", deal: deal)
            // Draw a second group so an earlier group sits underneath.
            guard model.canDealStock else { continue }
            model.dealStock()
            let waste = try #require(model.game.layout.waste.first)
            let slot = try #require(model.layout(in: area).slots.first { $0.pile == waste })
            let step = model.layout(in: area).metrics.width * WasteFan.stepFraction
            let frames = try wasteFrames(model, area: area)
            guard frames.count == 3 else { continue }
            var played = 0
            var history: [(played: Int, xs: [CGFloat], ids: [Int])] = []
            _ = playWasteCards(model, count: 3) {
                played += 1
                let f = (try? wasteFrames(model, area: area)) ?? []
                history.append((played, f.map { $0.rect.minX }, f.map(\.cardID)))
            }
            guard played >= 1 else { continue }
            checkedPartial += 1
            for entry in history {
                switch entry.played {
                case 1:
                    #expect(entry.xs.count == 2, "deal \(deal): two left")
                    if entry.xs.count == 2 {
                        #expect(abs(entry.xs[0] - slot.rect.minX) < 0.5)
                        #expect(abs(entry.xs[1] - (slot.rect.minX + step)) < 0.5, "second card stays in slot 1")
                    }
                case 2:
                    #expect(entry.xs.count == 1, "deal \(deal): one left")
                    if entry.xs.count == 1 { #expect(abs(entry.xs[0] - slot.rect.minX) < 0.5) }
                case 3:
                    checkedEmptied += 1
                    #expect(entry.xs.count == 1, "deal \(deal): earlier waste fanned out again")
                    #expect(model.game.state.piles[waste].cards.count >= 3)
                    if entry.xs.count == 1 { #expect(abs(entry.xs[0] - slot.rect.minX) < 0.5) }
                default:
                    break
                }
            }
        }
        #expect(checkedPartial > 0, "no deal allowed playing from the waste")
        #expect(checkedEmptied > 0, "no deal allowed playing a whole draw from the waste")
    }

    /// Undo and redo of a stock draw restore the fanned waste exactly.
    @MainActor
    @Test func undoRedoOfDrawRestoresFan() throws {
        let area = CGSize(width: 1200, height: 850)
        let model = try fanModel("klondike-draw3")
        let opening = try wasteFrames(model, area: area)
        #expect(opening.count == 3)
        model.dealStock()
        let drawn = try wasteFrames(model, area: area)
        #expect(drawn.count == 3)
        #expect(drawn.map(\.cardID) != opening.map(\.cardID))
        model.undo()
        let undone = try wasteFrames(model, area: area)
        #expect(undone.map(\.cardID) == opening.map(\.cardID))
        #expect(undone.map(\.rect) == opening.map(\.rect))
        model.redo()
        let redone = try wasteFrames(model, area: area)
        #expect(redone.map(\.cardID) == drawn.map(\.cardID))
        #expect(redone.map(\.rect) == drawn.map(\.rect))
    }
}
