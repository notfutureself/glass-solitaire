import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
private func batch3Model() throws -> (AppModel, URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("glass-solitaire-batch3-\(UUID().uuidString)", isDirectory: true)
    let model = AppModel(storeDirectory: directory)
    model.cancelSolverSearch()
    model.updateTableArea(CGSize(width: 1100, height: 800))
    return (model, directory)
}

/// A Klondike position with known moves:
/// column 0: King of diamonds on top; column 1: six of spades; column 2: five of hearts.
@MainActor
private func batch3Klondike() -> PlayableGame {
    var game = TableauGame(variant: .klondike, dealNumber: 3)
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    var nextID = 1
    func card(_ suit: Suit, _ rank: Rank) -> Card {
        defer { nextID += 1 }
        return Card(id: nextID, suit: suit, rank: rank, faceUp: true)
    }
    let columns = game.layout.tableau
    game.state.piles[columns[0]].cards = [card(.diamonds, .king)]
    game.state.piles[columns[1]].cards = [card(.spades, .six)]
    game.state.piles[columns[2]].cards = [card(.hearts, .five)]
    return PlayableGame(game: game)
}

@MainActor
private func frame(of cardID: Int, in model: AppModel) throws -> CardFrame {
    let geometry = model.layout(in: CGSize(width: 1100, height: 800))
    return try #require(geometry.cards.first { $0.cardID == cardID })
}

private func batch3SourcesDirectory() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Sources", isDirectory: true)
}

@Test func batch3SourcesHaveNoDeprecatedMacOS27Calls() throws {
    let root = batch3SourcesDirectory()
    let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
    var checked = 0
    for case let url as URL in files where url.pathExtension == "swift" {
        let text = try String(contentsOf: url, encoding: .utf8)
        checked += 1
        #expect(!text.contains("activate(ignoringOtherApps:"), "\(url.lastPathComponent)")
        #expect(!text.contains(".foregroundColor("), "\(url.lastPathComponent)")
    }
    #expect(checked > 10)
}

@Test func victorySuitRainStopsForReduceMotion() {
    #expect(TableAccessibilityCopy.animatesVictoryRain(reduceMotion: false))
    #expect(!TableAccessibilityCopy.animatesVictoryRain(reduceMotion: true))
}

@Test func accessibilityActionNamesAndMessagesAreLocalized() {
    #expect(StringCatalog.text("a11y.action.autoMove", .en) == "Auto-move")
    #expect(StringCatalog.text("a11y.action.autoMove", .ptBR) == "Mover automaticamente")
    #expect(StringCatalog.text("a11y.action.select", .en) == "Select")
    #expect(StringCatalog.text("a11y.action.select", .ptBR) == "Selecionar")
    #expect(StringCatalog.text("a11y.action.dropHere", .en) == "Drop here")
    #expect(StringCatalog.text("a11y.action.dropHere", .ptBR) == "Soltar aqui")
    #expect(StringCatalog.text("menu.dealFromStock", .ptBR) == "Comprar do monte")
    for key in ["a11y.blocked", "a11y.noSelection", "a11y.empty", "a11y.selected", "a11y.dropTarget"] {
        #expect(StringCatalog.text(key, .en) != key)
        #expect(StringCatalog.text(key, .ptBR) != key)
        #expect(StringCatalog.text(key, .en) != StringCatalog.text(key, .ptBR))
    }
}

@MainActor
@Test func accessibilityLabelsCarryPileContext() throws {
    let (model, directory) = try batch3Model()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(batch3Klondike())
    let piles = model.game.state.piles
    let columns = model.game.layout.tableau
    let six = try #require(piles[columns[1]].top)
    let label = TableAccessibilityCopy.cardLabel(card: six, pile: piles[columns[1]], index: 0, selected: false, language: .ptBR)
    #expect(label.contains(six.named(.ptBR)))
    #expect(label.contains(PileTitle.localized(piles[columns[1]].label, language: .ptBR)))
    let selected = TableAccessibilityCopy.cardLabel(card: six, pile: piles[columns[1]], index: 0, selected: true, language: .en)
    #expect(selected.hasSuffix("Selected"))

    let foundation = try #require(model.game.layout.foundations.first)
    let slot = TableAccessibilityCopy.slotLabel(pile: piles[foundation], language: .ptBR)
    #expect(slot.contains("vazia"))
    #expect(slot.contains(PileTitle.localized(piles[foundation].label, language: .ptBR)))
}

@MainActor
@Test func voiceOverSelectThenDropMovesTheCard() throws {
    let (model, directory) = try batch3Model()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(batch3Klondike())
    let columns = model.game.layout.tableau
    let five = try #require(model.game.state.piles[columns[2]].top)
    let fiveFrame = try frame(of: five.id, in: model)

    #expect(model.accessibilityCanSelect(fiveFrame))
    #expect(model.accessibilitySelect(card: fiveFrame) == .selected)
    #expect(model.selection?.pile == columns[2])

    let six = try #require(model.game.state.piles[columns[1]].top)
    let sixFrame = try frame(of: six.id, in: model)
    #expect(model.accessibilityCanDrop(on: .card(sixFrame)))
    #expect(model.accessibilityActivate(card: sixFrame) == .dropped)
    #expect(model.selection == nil)
    #expect(model.game.state.piles[columns[1]].cards.map(\.id) == [six.id, five.id])
    #expect(model.game.state.piles[columns[2]].cards.isEmpty)
}

@MainActor
@Test func voiceOverDropOnEmptyColumnAndBlockedDropAnnounces() throws {
    let (model, directory) = try batch3Model()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(batch3Klondike())
    let columns = model.game.layout.tableau
    let geometry = model.layout(in: CGSize(width: 1100, height: 800))
    let king = try #require(model.game.state.piles[columns[0]].top)
    let kingFrame = try frame(of: king.id, in: model)
    #expect(model.accessibilitySelect(card: kingFrame) == .selected)

    // Dropping onto a pile that does not accept the selection is refused and announced.
    let six = try #require(model.game.state.piles[columns[1]].top)
    let sixFrame = try frame(of: six.id, in: model)
    model.lastAccessibilityAnnouncement = nil
    #expect(model.accessibilityDrop(on: .card(sixFrame)) == .blocked)
    #expect(model.lastAccessibilityAnnouncement == model.text("a11y.blocked"))
    #expect(model.selection != nil)

    // An empty column accepts the King.
    let emptyColumn = columns[3]
    let slot = try #require(geometry.slots.first { $0.pile == emptyColumn })
    #expect(model.game.state.piles[emptyColumn].cards.isEmpty)
    #expect(model.accessibilityActivate(slot: slot) == .dropped)
    #expect(model.game.state.piles[emptyColumn].top?.id == king.id)
}

@MainActor
@Test func voiceOverDefaultActionAutoMovesAndStockDeals() throws {
    let (model, directory) = try batch3Model()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.selectGame("klondike")
    model.updateTableArea(CGSize(width: 1100, height: 800))

    // Stock: the default action deals.
    #expect(model.canDealStock)
    let talon = try #require(model.game.layout.talon.first)
    let before = model.game.state.piles[talon].cards.count
    let geometry = model.layout(in: CGSize(width: 1100, height: 800))
    let outcome: TableAccessibilityOutcome
    if let stockCard = geometry.cards.last(where: { $0.pile == talon }) {
        outcome = model.accessibilityActivate(card: stockCard)
    } else {
        let slot = try #require(geometry.slots.first { $0.pile == talon })
        outcome = model.accessibilityActivate(slot: slot)
    }
    #expect(outcome == .dealtStock)
    #expect(model.game.state.piles[talon].cards.count < before)

    // Auto-move: an Ace on the tableau goes to a foundation through the named action.
    model.installGame(batch3Klondike())
    let columns = model.game.layout.tableau
    var game = TableauGame(variant: .klondike, dealNumber: 3)
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let ace = Card(id: 40, suit: .hearts, rank: .ace, faceUp: true)
    game.state.piles[columns[0]].cards = [ace]
    model.installGame(PlayableGame(game: game))
    let aceFrame = try frame(of: ace.id, in: model)
    #expect(model.accessibilityCanAutoMove(aceFrame))
    #expect(model.accessibilityActivate(card: aceFrame) == .autoMoved)
    let foundations = model.game.layout.foundations
    #expect(foundations.contains { model.game.state.piles[$0].top?.id == ace.id })
}

@MainActor
@Test func hintsAreAnnouncedToVoiceOver() throws {
    let (model, directory) = try batch3Model()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.selectGame("klondike")
    model.lastAccessibilityAnnouncement = nil
    model.showHint()
    let note = try #require(model.statusNote)
    #expect(model.lastAccessibilityAnnouncement == note)
}
