import AppKit
import CoreGraphics
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@Test func aHeldCardLeavesWhatWasUnderIt() {
    let ace = Card(id: 1, suit: .hearts, rank: .ace, faceUp: true)
    let two = Card(id: 2, suit: .hearts, rank: .two, faceUp: true)
    let column = Pile(id: 0, kind: .tableau, cards: [ace, two], label: "Column")
    let aceFrame = CardFrame(cardID: 1, pile: 0, index: 0, count: 2, rect: CGRect(x: 0, y: 40, width: 80, height: 110), z: 1)
    let twoFrame = CardFrame(cardID: 2, pile: 0, index: 1, count: 1, rect: CGRect(x: 0, y: 64, width: 80, height: 110), z: 2)
    let home = DragReveal.homeFrames(cards: [aceFrame, twoFrame], piles: [column], held: [2])
    #expect(home.map(\.cardID) == [1])
    #expect(!DragReveal.showsEmptyOutline(column, held: [2]))

    let king = Card(id: 3, suit: .spades, rank: .king, faceUp: true)
    let cell = Pile(id: 1, kind: .freeCell, cards: [king], label: "Free cell")
    let kingFrame = CardFrame(cardID: 3, pile: 0, index: 0, count: 1, rect: CGRect(x: 0, y: 0, width: 80, height: 110), z: 1)
    #expect(DragReveal.showsEmptyOutline(cell, held: [3]))
    #expect(DragReveal.homeFrames(cards: [kingFrame], piles: [cell], held: [3]).isEmpty)
    #expect(!DragReveal.showsEmptyOutline(cell, held: []))

    let under = Card(id: 4, suit: .clubs, rank: .ace, faceUp: true)
    let top = Card(id: 5, suit: .diamonds, rank: .four, faceUp: true)
    let waste = Pile(id: 2, kind: .waste, cards: [under, top], label: "Waste")
    let topFrame = CardFrame(cardID: 5, pile: 0, index: 1, count: 1, rect: CGRect(x: 10, y: 20, width: 80, height: 110), z: 3)
    let revealed = DragReveal.homeFrames(cards: [topFrame], piles: [waste], held: [5])
    #expect(revealed.count == 1)
    #expect(revealed[0].cardID == 4)
    #expect(revealed[0].rect == topFrame.rect)
    #expect(revealed[0].index == 0)

    let foundationAce = Card(id: 6, suit: .clubs, rank: .ace, faceUp: true)
    let foundation = Pile(id: 3, kind: .foundation, cards: [foundationAce], label: "Foundation", suit: .clubs)
    #expect(DragReveal.showsEmptyOutline(foundation, held: [6]))
    #expect(DragReveal.restingCards(foundation, held: [6]).isEmpty)

    let empty = Pile(id: 4, kind: .freeCell, cards: [], label: "Free cell")
    #expect(DragReveal.showsEmptyOutline(empty, held: [5]))
    #expect(DragReveal.showsEmptyOutline(empty, held: []))
}

@Test func scoreLabelsStepAroundATitleAcrossTheMiddle() {
    let bounds = CGRect(x: 0, y: 0, width: 600, height: 28)
    let title = CGRect(x: 250, y: 2, width: 120, height: 20)
    let frames = ScoreSpreadLayout.frames(
        widths: [48, 26, 37, 44],
        heights: [16, 16, 16, 16],
        in: bounds,
        avoiding: [title]
    )
    #expect(frames.count == 4)
    let blocked = title.insetBy(dx: -10, dy: 0)
    for frame in frames {
        let overlap = frame.intersection(blocked)
        #expect(overlap.isNull || overlap.width < 1)
        #expect(frame.minX >= bounds.minX - 0.5)
        #expect(frame.maxX <= bounds.maxX + 0.5)
    }
    for pair in zip(frames, frames.dropFirst()) {
        #expect(pair.1.minX + 0.5 >= pair.0.minX)
    }
    let segments = ScoreSpreadLayout.freeSegments(in: bounds, avoiding: [title], padding: 10)
    #expect(segments.count == 2)
    #expect(segments[0].maxX <= title.minX)
    #expect(segments[1].minX >= title.maxX)
}

@Test func destinationHighlightAndWinCardStayReadable() {
    #expect(channelDistance(TableHighlight.destination, TableHighlight.selection) > 0.35)
    #expect(channelDistance(TableHighlight.destination, TableHighlight.hint) > 0.35)
    #expect(TableHighlight.destination.red > 0.75)
    #expect(TableHighlight.destination.green < 0.55)
    #expect(TableHighlight.destination.blue < 0.3)
    let white = (red: 1.0, green: 1.0, blue: 1.0)
    #expect(channelDistance(TableHighlight.destination, white) > 0.5)

    #expect(luminance(WinCardChrome.fill) > 0.9)
    #expect(luminance(WinCardChrome.title) < 0.2)
    #expect(luminance(WinCardChrome.detail) < 0.4)
    #expect(luminance(WinCardChrome.fill) - luminance(WinCardChrome.detail) > 0.5)
}

@Test func theClockRunsOnlyWhileTheGameWindowIsActive() {
    #expect(PlayClock.advances(won: false, replaying: false, appActive: true, gameWindowIsKey: true))
    #expect(!PlayClock.advances(won: false, replaying: false, appActive: false, gameWindowIsKey: true))
    #expect(!PlayClock.advances(won: false, replaying: false, appActive: true, gameWindowIsKey: false))
    #expect(!PlayClock.advances(won: true, replaying: false, appActive: true, gameWindowIsKey: true))
    #expect(!PlayClock.advances(won: false, replaying: true, appActive: true, gameWindowIsKey: true))
}

@MainActor
@Test func theClockDoesNotResetWhileTheWindowIsAway() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeReturnModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.elapsed = 40
    model.advanceClock(appActive: false, gameWindowIsKey: true)
    model.advanceClock(appActive: true, gameWindowIsKey: false)
    model.advanceClock(appActive: false, gameWindowIsKey: false)
    #expect(model.elapsed == 40)
    model.advanceClock(appActive: true, gameWindowIsKey: true)
    #expect(model.elapsed == 41)
    model.game.state.won = true
    model.advanceClock(appActive: true, gameWindowIsKey: true)
    #expect(model.elapsed == 41)
    model.game.state.won = false
    model.isReplaying = true
    model.advanceClock(appActive: true, gameWindowIsKey: true)
    #expect(model.elapsed == 41)
}

@MainActor
@Test func draggingTheLastCardRevealsTheEmptyPlace() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeReturnModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)

    let column = try #require(model.game.layout.tableau.first { model.game.state.piles[$0].cards.count >= 2 })
    let buried = model.game.state.piles[column].cards
    let geometry = model.layout(in: area)
    let top = try #require(buried.last)
    let frame = try #require(geometry.cards.first { $0.cardID == top.id })
    model.updateDrag(frame: frame, translation: CGSize(width: 28, height: 18))
    #expect(model.heldCardIDs == Set([top.id]))
    let home = DragReveal.homeFrames(cards: geometry.cards, piles: model.game.state.piles, held: model.heldCardIDs)
    #expect(home.contains { $0.cardID == buried[buried.count - 2].id })
    #expect(!home.contains { $0.cardID == top.id })
    #expect(!DragReveal.showsEmptyOutline(model.game.state.piles[column], held: model.heldCardIDs))
    model.endDrag(at: CGPoint(x: -1_000, y: -1_000), area: area)

    model.dealStock()
    model.dealStock()
    let wasteIndex = try #require(model.game.layout.waste.first)
    let wasteCards = model.game.state.piles[wasteIndex].cards
    #expect(wasteCards.count >= 2)
    let wasteTop = try #require(wasteCards.last)
    let wasteGeometry = model.layout(in: area)
    #expect(wasteGeometry.cards.filter { $0.pile == wasteIndex }.count == 1)
    let wasteFrame = try #require(wasteGeometry.cards.first { $0.cardID == wasteTop.id })
    model.updateDrag(frame: wasteFrame, translation: CGSize(width: 16, height: 8))
    let wasteHome = DragReveal.homeFrames(cards: wasteGeometry.cards, piles: model.game.state.piles, held: model.heldCardIDs)
    #expect(wasteHome.contains { $0.cardID == wasteCards[wasteCards.count - 2].id })
    model.endDrag(at: CGPoint(x: -1_000, y: -1_000), area: area)

    model.selectGame("freecell")
    var state = model.game.state
    let free = try #require(model.game.layout.freeCells.first)
    let source = try #require(model.game.layout.tableau.first { state.piles[$0].cards.count >= 2 })
    let moved = state.piles[source].cards.removeLast()
    state.piles[free].cards = [moved]
    let foundation = try #require(model.game.layout.foundations.first)
    let foundationCard = state.piles[source].cards.removeLast()
    state.piles[foundation].cards = [foundationCard]
    model.game.state = state

    let freecellGeometry = model.layout(in: area)
    let freeFrame = try #require(freecellGeometry.cards.first { $0.cardID == moved.id })
    model.updateDrag(frame: freeFrame, translation: CGSize(width: 20, height: 12))
    let freeSlot = try #require(freecellGeometry.slots.first { $0.pile == free })
    #expect(model.placeholder(for: freeSlot) == "·")
    #expect(DragReveal.showsEmptyOutline(model.game.state.piles[free], held: model.heldCardIDs))
    let otherFree = model.game.layout.freeCells.filter { $0 != free }
    for index in otherFree {
        #expect(DragReveal.showsEmptyOutline(model.game.state.piles[index], held: model.heldCardIDs))
    }
    model.endDrag(at: CGPoint(x: -1_000, y: -1_000), area: area)

    let foundationGeometry = model.layout(in: area)
    let foundationFrame = try #require(foundationGeometry.cards.first { $0.cardID == foundationCard.id })
    model.updateDrag(frame: foundationFrame, translation: CGSize(width: 12, height: 10))
    let foundationSlot = try #require(foundationGeometry.slots.first { $0.pile == foundation })
    let pile = model.game.state.piles[foundation]
    let expected = model.game.state.baseRank?.symbol ?? pile.suit?.symbol ?? "A"
    #expect(model.placeholder(for: foundationSlot) == expected)
    #expect(!expected.isEmpty)
}

@MainActor
@Test func aSwitchedGameCanBeRestoredWithItsDeal() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeReturnModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = GameStore(directory: directory)

    let opening = model.game.state.piles
    model.dealStock()
    let played = model.game.state.piles
    let moves = model.game.state.moveCount
    #expect(moves > 0)
    model.elapsed = 42
    model.setLanguage(.en)
    model.selectGame("freecell")
    #expect(model.game.metadata.id == "freecell")
    #expect(model.canReturnToPreviousGame)
    #expect(model.profile.stats(for: "klondike").played == 0)
    #expect(model.backHelp() == "Back to Klondike")
    let parked = try #require(try store.loadPreviousSession())
    #expect(parked.gameID == "klondike")
    #expect(parked.elapsedSeconds == 42)
    #expect(parked.state.moveCount == moves)

    model.setLanguage(.ptBR)
    #expect(model.backHelp() == "Voltar para Paciência Klondike")
    model.returnToPreviousGame()
    #expect(model.game.metadata.id == "klondike")
    #expect(model.game.state.piles == played)
    #expect(model.game.state.moveCount == moves)
    #expect(model.canUndo)
    #expect(model.elapsed == 42)
    #expect(!model.canReturnToPreviousGame)
    #expect(try store.loadPreviousSession() == nil)
    #expect(model.profile.stats(for: "freecell").played == 0)
    #expect(model.profile.stats(for: "klondike").played == 0)
    model.undo()
    #expect(model.game.state.piles == opening)
    model.redo()
    #expect(model.game.state.piles == played)

    model.selectGame("golf")
    #expect(model.profile.stats(for: "klondike").played == 0)
    model.dealStock()
    #expect(model.game.state.moveCount > 0)
    model.returnToPreviousGame()
    // Golf is mid-deal, so going back asks before ending it.
    #expect(model.confirmDealAction)
    #expect(model.pendingDealConfirmation == .returnToPrevious)
    #expect(model.game.metadata.id == "golf")
    model.confirmPendingDealAction()
    #expect(model.game.metadata.id == "klondike")
    #expect(model.elapsed == 42)
    #expect(model.game.state.piles == played)
    #expect(model.profile.stats(for: "golf").played == 1)
    #expect(model.profile.stats(for: "golf").won == 0)

    model.elapsed = 7
    model.selectGame("freecell")
    model.selectGame("klondike")
    #expect(model.game.metadata.id == "klondike")
    #expect(model.game.state.moveCount == moves)
    #expect(model.elapsed == 7)
    #expect(!model.canReturnToPreviousGame)
    #expect(model.profile.stats(for: "freecell").played == 0)

    model.elapsed = 3
    model.selectGame("spider-1")
    model.newDeal()
    #expect(model.game.metadata.id == "spider-1")
    #expect(model.game.state.moveCount == 0)
    #expect(model.canReturnToPreviousGame)
    #expect(model.parkedSession?.gameID == "klondike")
    #expect(model.parkedSession?.elapsedSeconds == 3)
    model.returnToPreviousGame()
    #expect(model.game.metadata.id == "klondike")
    #expect(model.elapsed == 3)
    #expect(model.profile.stats(for: "spider-1").played == 0)
}

@MainActor
@Test func aSecondSwitchRecordsTheDealThatCanNoLongerBeRestored() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeReturnModel()
    defer { try? FileManager.default.removeItem(at: directory) }

    model.dealStock()
    let klondikeMoves = model.game.state.moveCount
    model.elapsed = 15
    model.selectGame("freecell")
    #expect(model.profile.stats(for: "klondike").played == 0)
    model.selectGame("spider-1")
    #expect(model.profile.stats(for: "klondike").played == 1)
    #expect(model.profile.stats(for: "klondike").won == 0)
    #expect(model.profile.stats(for: "freecell").played == 0)
    #expect(model.parkedSession?.gameID == "freecell")
    #expect(model.parkedSession?.state.moveCount == 0)
    model.returnToPreviousGame()
    #expect(model.game.metadata.id == "freecell")
    #expect(model.game.state.moveCount == 0)
    #expect(model.profile.stats(for: "freecell").played == 0)
    #expect(model.profile.stats(for: "spider-1").played == 0)
    #expect(klondikeMoves > 0)

    model.selectGame("golf")
    model.game.state.won = true
    model.game.state.moveCount = 4
    model.selectGame("spider-1")
    #expect(model.profile.stats(for: "golf").won == 1)
    #expect(model.profile.stats(for: "golf").played == 1)
    #expect(model.profile.stats(for: "freecell").played == 0)
    model.selectGame("klondike")
    #expect(model.profile.stats(for: "golf").won == 1)
    #expect(model.profile.stats(for: "golf").played == 1)
    #expect(model.profile.stats(for: "spider-1").played == 0)
}

@MainActor
@Test func surpriseMeAndARelaunchKeepThePreviousDeal() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeReturnModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = GameStore(directory: directory)

    model.dealStock()
    let moves = model.game.state.moveCount
    model.elapsed = 11
    model.surpriseMe()
    let surprise = model.game.metadata.id
    #expect(surprise != "klondike")
    #expect(model.canReturnToPreviousGame)
    #expect(model.parkedSession?.gameID == "klondike")
    #expect(model.profile.stats(for: "klondike").played == 0)
    #expect(try store.loadPreviousSession()?.elapsedSeconds == 11)

    let restored = AppModel(storeDirectory: directory)
    #expect(restored.game.metadata.id == surprise)
    #expect(restored.canReturnToPreviousGame)
    #expect(restored.parkedSession?.gameID == "klondike")
    restored.returnToPreviousGame()
    #expect(restored.game.metadata.id == "klondike")
    #expect(restored.game.state.moveCount == moves)
    #expect(restored.elapsed == 11)
    #expect(restored.profile.stats(for: surprise).played == 0)

    let same = try #require(try store.loadSession())
    try store.savePreviousSession(same)
    let dropped = AppModel(storeDirectory: directory)
    #expect(dropped.parkedSession == nil)
    #expect(try store.loadPreviousSession() == nil)

    var unknown = same
    unknown.gameID = "not-a-real-game"
    try store.savePreviousSession(unknown)
    let ignored = AppModel(storeDirectory: directory)
    #expect(ignored.parkedSession == nil)
    #expect(try store.loadPreviousSession() == nil)
}

private func channelDistance(
    _ lhs: (red: Double, green: Double, blue: Double),
    _ rhs: (red: Double, green: Double, blue: Double)
) -> Double {
    let dr = lhs.red - rhs.red
    let dg = lhs.green - rhs.green
    let db = lhs.blue - rhs.blue
    return (dr * dr + dg * dg + db * db).squareRoot()
}

private func luminance(_ rgb: (red: Double, green: Double, blue: Double)) -> Double {
    0.2126 * rgb.red + 0.7152 * rgb.green + 0.0722 * rgb.blue
}

@MainActor
private func makeReturnModel() throws -> (AppModel, URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-interface-\(UUID().uuidString)", isDirectory: true)
    return (AppModel(storeDirectory: directory), directory)
}
