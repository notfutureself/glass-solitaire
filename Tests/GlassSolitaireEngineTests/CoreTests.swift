import Testing
@testable import GlassSolitaireEngine

@Test func standardDeckIs52UniqueCards() {
    let deck = Deck.standard()
    #expect(deck.count == 52)
    #expect(Set(deck.map(\.id)).count == 52)
    #expect(Set(deck.map { "\($0.suit.rawValue)-\($0.rank.rawValue)" }).count == 52)
    #expect(deck.allSatisfy { !$0.faceUp && $0.copy == 0 })
    #expect(deck.filter { $0.suit.isRed }.count == 26)
}

@Test func spiderDeckSizes() {
    #expect(Deck.spider(suitCount: 1).count == 104)
    #expect(Deck.spider(suitCount: 1).allSatisfy { $0.suit == .spades })
    let two = Deck.spider(suitCount: 2)
    #expect(two.count == 104)
    #expect(two.filter { $0.suit == .hearts }.count == 52)
    #expect(two.filter { $0.suit == .spades }.count == 52)
    #expect(Deck.spider(suitCount: 4).count == 104)
    #expect(Set(Deck.spider(suitCount: 4).map(\.suit)).count == 4)
}

@Test func seededShuffleIsDeterministicAndAPermutation() {
    var first = SeededRNG(seed: 42)
    var second = SeededRNG(seed: 42)
    var other = SeededRNG(seed: 43)
    var deckA = Deck.standard()
    var deckB = Deck.standard()
    var deckC = Deck.standard()
    first.shuffle(&deckA)
    second.shuffle(&deckB)
    other.shuffle(&deckC)
    #expect(deckA.map(\.id) == deckB.map(\.id))
    #expect(deckA.map(\.id) != deckC.map(\.id))
    #expect(Set(deckA.map(\.id)) == Set(Deck.standard().map(\.id)))
}

@Test func seedZeroDoesNotStick() {
    var rng = SeededRNG(seed: 0)
    let values = (0..<5).map { _ in rng.next() }
    #expect(Set(values).count == 5)
    var again = SeededRNG(seed: 0)
    #expect((0..<5).map { _ in again.next() } == values)
}

@Test func undoRedoStackIsUnlimitedAndDropsRedoOnPush() {
    var stack = UndoRedoStack<Int>()
    #expect(!stack.canUndo)
    for value in 1...50 {
        stack.push(value)
    }
    #expect(stack.undoCount == 50)
    #expect(stack.undo() == 50)
    #expect(stack.undo() == 49)
    #expect(stack.canRedo)
    stack.push(100)
    #expect(!stack.canRedo)
    #expect(stack.undo() == 100)
    #expect(stack.redo() == 100)
    while stack.undo() != nil {}
    #expect(stack.undoCount == 0)
    #expect(stack.redoCount > 0)
}

@Test func rankAndSuitBuildingBlocks() {
    #expect(Rank.ace.successor(wrap: false) == .two)
    #expect(Rank.king.successor(wrap: false) == nil)
    #expect(Rank.king.successor(wrap: true) == .ace)
    #expect(Rank.ace.predecessor(wrap: true) == .king)
    #expect(Rank.ace.predecessor(wrap: false) == nil)
    #expect(RulePrimitives.colorsAlternate(
        Card(id: 1, suit: .hearts, rank: .ace),
        Card(id: 2, suit: .spades, rank: .two)
    ))
    #expect(RulePrimitives.pyramidPairs(.ace, .queen))
    #expect(RulePrimitives.pyramidPairs(.six, .seven))
    #expect(!RulePrimitives.pyramidPairs(.king, .ace))
    #expect(RulePrimitives.ranksAdjacent(.ace, .two, wrap: false))
    #expect(!RulePrimitives.ranksAdjacent(.ace, .king, wrap: false))
    #expect(RulePrimitives.ranksAdjacent(.ace, .king, wrap: true))
    #expect(RulePrimitives.freeCellCapacity(freeCells: 4, emptyColumns: 0) == 5)
    #expect(RulePrimitives.freeCellCapacity(freeCells: 4, emptyColumns: 2) == 20)
    let run = [
        Card(id: 1, suit: .spades, rank: .king, faceUp: true),
        Card(id: 2, suit: .hearts, rank: .queen, faceUp: true),
        Card(id: 3, suit: .clubs, rank: .jack, faceUp: true)
    ]
    #expect(RulePrimitives.isDescendingRun(run, suits: .alternateColor, wrap: false))
    #expect(!RulePrimitives.isSameSuitDescending(run))
}

@Test func completeSuitAndSafeFoundation() {
    var suitRun: [Card] = []
    for rank in Rank.allCases.reversed() {
        suitRun.append(Card(id: rank.rawValue, suit: .hearts, rank: rank, faceUp: true))
    }
    #expect(RulePrimitives.isCompleteSuit(suitRun))

    let foundations = [
        Pile(id: 0, kind: .foundation, cards: [Card(id: 1, suit: .clubs, rank: .ace, faceUp: true)], label: "C", suit: .clubs),
        Pile(id: 1, kind: .foundation, cards: [Card(id: 2, suit: .diamonds, rank: .ace, faceUp: true)], label: "D", suit: .diamonds),
        Pile(id: 2, kind: .foundation, cards: [], label: "H", suit: .hearts),
        Pile(id: 3, kind: .foundation, cards: [Card(id: 3, suit: .spades, rank: .ace, faceUp: true)], label: "S", suit: .spades)
    ]
    let redTwo = Card(id: 9, suit: .hearts, rank: .two, faceUp: true)
    var hearts = foundations[2]
    hearts.cards = [Card(id: 8, suit: .hearts, rank: .ace, faceUp: true)]
    #expect(RulePrimitives.buildsUpFoundation(redTwo, onto: hearts, base: nil, wrap: false))
    #expect(!RulePrimitives.buildsUpFoundation(redTwo, onto: foundations[2], base: nil, wrap: false))
    #expect(RulePrimitives.isSafeFoundationMove(redTwo, foundations: foundations, base: nil, wrap: false))
    let redThree = Card(id: 10, suit: .hearts, rank: .three, faceUp: true)
    #expect(!RulePrimitives.isSafeFoundationMove(redThree, foundations: foundations, base: nil, wrap: false))
}

@Test func checkpointRoundTrip() {
    var state = GameState(
        piles: [Pile(id: 0, kind: .talon, cards: Deck.standard(), label: "Stock")],
        score: 3,
        seed: 9,
        dealNumber: 9,
        round: 2,
        maxRounds: -1,
        baseRank: .ten
    )
    let saved = state.checkpoint
    state.piles[0].cards.removeAll()
    state.moveCount = 4
    state.won = true
    state.restore(saved)
    #expect(state.allCards.count == 52)
    #expect(state.moveCount == 0)
    #expect(state.baseRank == .ten)
    #expect(!state.won)
    #expect(state.seed == 9)
}

@Test func moveActionMetadataAndHintOrder() {
    let transfer = Move(action: .transfer(from: 3, to: 1, count: 2), label: "Move", hintScore: 10)
    #expect(transfer.fromPile == 3)
    #expect(transfer.toPile == 1)
    #expect(transfer.count == 2)
    let low = Move(action: .stockDeal, label: "Deal", hintScore: 40)
    let high = Move(action: .singleRemove(pile: 2), label: "King", hintScore: 1000)
    let hidden = Move(action: .stockDeal, label: "Hidden", hintScore: 0)
    #expect(HintEngine.best([low, high, hidden])?.label == "King")
    #expect(HintEngine.playerHints([low, hidden, high]).map(\.label) == ["King", "Deal"])
    let metadata = GameMetadata(
        id: "klondike",
        name: "Klondike",
        category: "Klondike type",
        difficulty: .medium,
        rulesSummary: "Build down by alternate color.",
        decks: 1
    )
    #expect(metadata.id == "klondike")
    #expect(metadata.difficulty == .medium)
}

@Test func totalCardCountMatchesAllCardsForEveryGame() throws {
    for meta in GameCatalog.allMetadata {
        let game = try #require(GameCatalog.make(id: meta.id, dealNumber: 1))
        #expect(game.state.totalCardCount == game.state.allCards.count)
        #expect(game.state.totalCardCount == game.metadata.decks * 52)
    }
    var empty = try #require(GameCatalog.make(id: "klondike", dealNumber: 1)).state
    for index in empty.piles.indices { empty.piles[index].cards.removeAll() }
    #expect(empty.totalCardCount == 0)
}
