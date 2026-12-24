import Testing
@testable import GlassSolitaireEngine

private let tableauVariants = TableauVariant.allCases

@Test(arguments: tableauVariants)
func dealConservesAUniqueDeck(_ variant: TableauVariant) {
    let game = TableauGame(variant: variant, dealNumber: 7)
    let cards = game.state.allCards
    #expect(cards.count == variant.cardCount)
    #expect(Set(cards.map(\.id)).count == variant.cardCount)
    #expect(!game.isWonState())
    #expect(game.state.moveCount == 0)
    #expect(game.state.dealNumber == 7)
    #expect(game.state.seed == 7)
}

@Test func numberedDealsRepeatAndDiffer() {
    let first = TableauGame(variant: .klondike, dealNumber: 4).state.allCards.map(\.id)
    let repeatDeal = TableauGame(variant: .klondike, dealNumber: 4).state.allCards.map(\.id)
    let other = TableauGame(variant: .klondike, dealNumber: 5).state.allCards.map(\.id)
    #expect(first == repeatDeal)
    #expect(first != other)
}

@Test func klondikeDealShape() {
    let draw1 = TableauGame(variant: .klondike, dealNumber: 2)
    expectKlondikeShape(draw1, waste: 1, stock: 23)
    let draw3 = TableauGame(variant: .klondikeDraw3, dealNumber: 2)
    expectKlondikeShape(draw3, waste: 3, stock: 21)
}

private func expectKlondikeShape(_ game: TableauGame, waste: Int, stock: Int) {
    let map = game.layout
    #expect(game.state.piles[map.waste[0]].cards.count == waste)
    let wasteUp = game.state.piles[map.waste[0]].cards.allSatisfy { $0.faceUp }
    #expect(wasteUp)
    #expect(game.state.piles[map.talon[0]].cards.count == stock)
    #expect(game.state.piles[map.talon[0]].cards.allSatisfy { !$0.faceUp })
    for (index, pile) in map.tableau.enumerated() {
        let cards = game.state.piles[pile].cards
        #expect(cards.count == index + 1)
        #expect(cards.last?.faceUp == true)
        #expect(cards.dropLast().allSatisfy { !$0.faceUp })
    }
}

@Test func freeCellDealIsAllFaceUp() {
    let game = TableauGame(variant: .freecell, dealNumber: 3)
    let counts = game.layout.tableau.map { game.state.piles[$0].cards.count }
    #expect(counts == [7, 7, 7, 7, 6, 6, 6, 6])
    let columnsFaceUp = game.layout.tableau.allSatisfy { pile in
        game.state.piles[pile].cards.allSatisfy { $0.faceUp }
    }
    #expect(columnsFaceUp)
    #expect(game.layout.freeCells.allSatisfy { game.state.piles[$0].cards.isEmpty })
    #expect(!game.canDealStock())
}

@Test func spiderDealShapeAndBlockedRedeal() {
    for variant in [TableauVariant.spider1, .spider2, .spider4] {
        let game = TableauGame(variant: variant, dealNumber: 8)
        #expect(game.state.piles[game.layout.talon[0]].cards.count == 50)
        for (index, pile) in game.layout.tableau.enumerated() {
            let cards = game.state.piles[pile].cards
            let tall = [0, 3, 6, 9].contains(index)
            #expect(cards.count == (tall ? 6 : 5))
            #expect(cards.last?.faceUp == true)
            #expect(cards.dropLast().allSatisfy { !$0.faceUp })
        }
        if variant == .spider1 {
            #expect(game.state.allCards.allSatisfy { $0.suit == .spades })
        }
    }
}

@Test func yukonAndBakersAndFortyAndCanfieldShapes() {
    let yukon = TableauGame(variant: .yukon, dealNumber: 6)
    #expect(yukon.state.piles[yukon.layout.tableau[0]].cards.count == 1)
    for column in 1..<7 {
        let cards = yukon.state.piles[yukon.layout.tableau[column]].cards
        #expect(cards.count == column + 5)
        #expect(cards.prefix(column).allSatisfy { !$0.faceUp })
        let faceUpTail = cards.suffix(5).allSatisfy { $0.faceUp }
        #expect(faceUpTail)
    }

    let bakers = TableauGame(variant: .bakersDozen, dealNumber: 6)
    for pile in bakers.layout.tableau {
        let cards = bakers.state.piles[pile].cards
        #expect(cards.count == 4)
        let allUp = cards.allSatisfy { $0.faceUp }
        #expect(allUp)
        let firstPlain = cards.firstIndex { $0.rank != .king } ?? cards.count
        #expect(cards[firstPlain...].allSatisfy { $0.rank != .king })
    }

    let forty = TableauGame(variant: .fortyThieves, dealNumber: 6)
    #expect(forty.layout.foundations.count == 8)
    #expect(forty.layout.tableau.allSatisfy { forty.state.piles[$0].cards.count == 4 })
    #expect(forty.state.piles[forty.layout.waste[0]].cards.count == 1)
    #expect(forty.state.piles[forty.layout.talon[0]].cards.count == 63)
    #expect(forty.state.maxRounds == 1)

    let canfield = TableauGame(variant: .canfield, dealNumber: 6)
    #expect(canfield.state.baseRank != nil)
    #expect(canfield.state.piles[canfield.layout.reserves[0]].cards.count == 13)
    #expect(canfield.state.piles[canfield.layout.reserves[0]].top?.faceUp == true)
    #expect(canfield.state.piles[canfield.layout.reserves[0]].cards.dropLast().allSatisfy { !$0.faceUp })
    #expect(canfield.layout.tableau.allSatisfy { canfield.state.piles[$0].cards.count == 1 })
    #expect(canfield.state.piles[canfield.layout.waste[0]].cards.count == 3)
    let housed = canfield.layout.foundations.reduce(0) { $0 + canfield.state.piles[$1].cards.count }
    #expect(housed == 1)
    #expect(canfield.state.piles[canfield.layout.talon[0]].cards.count == 31)
}

@Test func klondikeRejectsANonKingOnAnEmptyColumn() {
    var game = TableauGame(variant: .klondike, dealNumber: 1)
    let map = game.layout
    let queen = Card(id: 100, suit: .hearts, rank: .queen, faceUp: true)
    game.state.piles[map.tableau[0]].cards = []
    game.state.piles[map.tableau[1]].cards = [queen]
    let illegal = Move(action: .transfer(from: map.tableau[1], to: map.tableau[0], count: 1), label: "bad")
    let before = game.state
    let rejected = game.apply(illegal)
    #expect(!rejected)
    #expect(game.state == before)

    let king = Card(id: 101, suit: .spades, rank: .king, faceUp: true)
    game.state.piles[map.tableau[1]].cards = [king]
    let legal = Move(action: .transfer(from: map.tableau[1], to: map.tableau[0], count: 1), label: "king")
    let movedKing = game.apply(legal)
    #expect(movedKing)
    #expect(game.state.piles[map.tableau[0]].top?.rank == .king)
    let undone = game.undo()
    #expect(undone)
    #expect(game.state.piles[map.tableau[0]].cards.isEmpty)
    let redone = game.redo()
    #expect(redone)
    #expect(game.state.piles[map.tableau[0]].top?.rank == .king)
}

@Test func klondikeBuildsAlternateColorAndFlipsTheCardUnderneath() {
    var game = TableauGame(variant: .klondike, dealNumber: 1)
    let map = game.layout
    let covered = Card(id: 1, suit: .diamonds, rank: .five, faceUp: false)
    let blackKing = Card(id: 2, suit: .spades, rank: .king, faceUp: true)
    let redQueen = Card(id: 3, suit: .hearts, rank: .queen, faceUp: true)
    game.state.piles[map.tableau[0]].cards = [covered, redQueen]
    game.state.piles[map.tableau[1]].cards = [blackKing]
    let built = game.apply(Move(action: .transfer(from: map.tableau[0], to: map.tableau[1], count: 1), label: "build"))
    #expect(built)
    #expect(game.state.piles[map.tableau[1]].cards.map(\.rank) == [.king, .queen])
    #expect(game.state.piles[map.tableau[0]].cards == [Card(id: 1, suit: .diamonds, rank: .five, faceUp: true)])
    let sameColor = Card(id: 4, suit: .diamonds, rank: .jack, faceUp: true)
    game.state.piles[map.tableau[2]].cards = [sameColor]
    let before = game.state
    let sameColorMove = game.apply(Move(action: .transfer(from: map.tableau[2], to: map.tableau[0], count: 1), label: "color"))
    #expect(!sameColorMove)
    #expect(game.state == before)
}

@Test func stockRedealsUntilTheRoundLimit() {
    var klondike = TableauGame(variant: .klondike, dealNumber: 11)
    let stock = klondike.state.piles[klondike.layout.talon[0]].cards.count
    for _ in 0..<stock {
        let dealt = klondike.apply(Move(action: .stockDeal, label: "deal"))
        #expect(dealt)
    }
    #expect(klondike.state.piles[klondike.layout.talon[0]].cards.isEmpty)
    #expect(klondike.canDealStock())
    let turned = klondike.apply(Move(action: .stockDeal, label: "turn"))
    #expect(turned)
    #expect(klondike.state.round == 2)
    #expect(klondike.state.piles[klondike.layout.waste[0]].cards.isEmpty)
    #expect(!klondike.state.piles[klondike.layout.talon[0]].cards.isEmpty)

    var forty = TableauGame(variant: .fortyThieves, dealNumber: 11)
    let left = forty.state.piles[forty.layout.talon[0]].cards.count
    for _ in 0..<left {
        let dealt = forty.apply(Move(action: .stockDeal, label: "deal"))
        #expect(dealt)
    }
    #expect(!forty.canDealStock())
    let refused = forty.apply(Move(action: .stockDeal, label: "nope"))
    #expect(!refused)
}

@Test func freeCellSupermoveRespectsEmptyColumns() {
    var game = TableauGame(variant: .freecell, dealNumber: 1)
    let map = game.layout
    for pile in map.tableau + map.freeCells + map.foundations {
        game.state.piles[pile].cards = []
    }
    let run = [
        Card(id: 1, suit: .spades, rank: .king, faceUp: true),
        Card(id: 2, suit: .hearts, rank: .queen, faceUp: true),
        Card(id: 3, suit: .clubs, rank: .jack, faceUp: true)
    ]
    game.state.piles[map.tableau[0]].cards = run
    game.state.piles[map.tableau[1]].cards = [Card(id: 4, suit: .diamonds, rank: .ace, faceUp: true)]
    // Four free cells and six empty columns, but the destination is one of them.
    #expect(game.destinations(from: map.tableau[0], count: 3).contains(map.tableau[2]))
    for cell in map.freeCells {
        game.state.piles[cell].cards = [Card(id: 10 + cell, suit: .hearts, rank: .two, faceUp: true)]
    }
    for column in 2..<8 {
        game.state.piles[map.tableau[column]].cards = [Card(id: 40 + column, suit: .spades, rank: .five, faceUp: true)]
    }
    // No free cell and no empty column: only one card may move, and not onto an occupied mismatch.
    #expect(game.destinations(from: map.tableau[0], count: 3).isEmpty)
    #expect(game.destinations(from: map.tableau[0], count: 1).isEmpty)
}

@Test func yukonMovesThePileAboveTheGrabbedCard() {
    var game = TableauGame(variant: .yukon, dealNumber: 1)
    let map = game.layout
    game.state.piles[map.tableau[0]].cards = [Card(id: 1, suit: .hearts, rank: .ten, faceUp: true)]
    game.state.piles[map.tableau[1]].cards = [
        Card(id: 2, suit: .clubs, rank: .ace, faceUp: false),
        Card(id: 3, suit: .clubs, rank: .nine, faceUp: true),
        Card(id: 4, suit: .diamonds, rank: .three, faceUp: true)
    ]
    let yukonMove = game.apply(Move(action: .transfer(from: map.tableau[1], to: map.tableau[0], count: 2), label: "yukon"))
    #expect(yukonMove)
    #expect(game.state.piles[map.tableau[0]].cards.map(\.id) == [1, 3, 4])
    #expect(game.state.piles[map.tableau[1]].top?.faceUp == true)
    #expect(game.state.piles[map.tableau[1]].top?.rank == .ace)
}

@Test func spiderRemovesACompletedSuitAndRefusesAnEmptyColumnDeal() {
    var game = TableauGame(variant: .spider1, dealNumber: 1)
    let map = game.layout
    var run: [Card] = []
    for rank in Rank.allCases.reversed() {
        run.append(Card(id: rank.rawValue, suit: .spades, rank: rank, faceUp: true))
    }
    game.state.piles[map.tableau[0]].cards = [Card(id: 90, suit: .spades, rank: .five, faceUp: true)] + run
    game.state.piles[map.tableau[1]].cards = [Card(id: 91, suit: .spades, rank: .seven, faceUp: true)]
    game.state.piles[map.tableau[2]].cards = [Card(id: 92, suit: .spades, rank: .six, faceUp: true)]
    let joined = game.apply(Move(action: .transfer(from: map.tableau[2], to: map.tableau[1], count: 1), label: "join"))
    #expect(joined)
    #expect(game.state.piles[map.tableau[0]].cards.map(\.id) == [90])
    let housed = map.foundations.reduce(0) { $0 + game.state.piles[$1].cards.count }
    #expect(housed == 13)

    game.state.piles[map.tableau[3]].cards = []
    #expect(!game.canDealStock())
}

@Test func canfieldMovesOneCardOrTheWholeColumn() {
    var game = TableauGame(variant: .canfield, dealNumber: 1)
    let map = game.layout
    game.state.baseRank = .ace
    game.state.piles[map.reserves[0]].cards = []
    let column = [
        Card(id: 1, suit: .hearts, rank: .king, faceUp: true),
        Card(id: 2, suit: .spades, rank: .queen, faceUp: true),
        Card(id: 3, suit: .diamonds, rank: .jack, faceUp: true)
    ]
    game.state.piles[map.tableau[0]].cards = column
    game.state.piles[map.tableau[1]].cards = []
    #expect(game.destinations(from: map.tableau[0], count: 2).isEmpty)
    #expect(game.destinations(from: map.tableau[0], count: 3).contains(map.tableau[1]))
    #expect(game.destinations(from: map.tableau[0], count: 1).contains(map.tableau[1]))

    game.state.piles[map.foundations[Suit.hearts.rawValue]].cards = [Card(id: 8, suit: .hearts, rank: .ace, faceUp: true)]
    game.state.piles[map.waste[0]].cards = [Card(id: 9, suit: .hearts, rank: .two, faceUp: true)]
    #expect(game.destinations(from: map.waste[0], count: 1).contains(map.foundations[Suit.hearts.rawValue]))
}

@Test func safeAutoCompleteHousesATwo() {
    var game = TableauGame(variant: .klondike, dealNumber: 1)
    let map = game.layout
    for pile in map.tableau + map.waste + map.talon + map.foundations {
        game.state.piles[pile].cards = []
    }
    for suit in Suit.allCases where suit != .hearts {
        var cards: [Card] = []
        for rank in Rank.allCases {
            cards.append(Card(id: suit.rawValue * 20 + rank.rawValue, suit: suit, rank: rank, faceUp: true))
        }
        game.state.piles[map.foundations[suit.rawValue]].cards = cards
    }
    game.state.piles[map.foundations[Suit.hearts.rawValue]].cards = [
        Card(id: 40, suit: .hearts, rank: .ace, faceUp: true)
    ]
    var heartsColumn: [Card] = []
    for rank in Rank.allCases.reversed() where rank != .ace && rank != .two {
        heartsColumn.append(Card(id: 60 + rank.rawValue, suit: .hearts, rank: rank, faceUp: true))
    }
    game.state.piles[map.tableau[0]].cards = heartsColumn
    game.state.piles[map.waste[0]].cards = [Card(id: 50, suit: .hearts, rank: .two, faceUp: true)]
    game.state.won = false
    let done = game.autoComplete()
    #expect(done.count == 12)
    #expect(game.isWonState())
    #expect(game.state.won)
}

@Test func hintsAreLegalAndUndoRedoIsSymmetric() {
    for variant in tableauVariants {
        var game = TableauGame(variant: variant, dealNumber: 3)
        let hints = game.hints()
        #expect(!hints.isEmpty)
        for hint in hints.prefix(4) {
            #expect(hint.hintScore > 0)
            var copy = game
            let playedHint = copy.apply(hint)
            #expect(playedHint)
        }
        let start = game.state.checkpoint
        var steps = 0
        for _ in 0..<16 {
            if game.state.won { break }
            let moves = game.legalMoves()
            if moves.isEmpty { break }
            let move = moves[(variant.cardCount + steps) % moves.count]
            let played = game.apply(move)
            #expect(played)
            steps += 1
            #expect(game.state.allCards.count == variant.cardCount)
            #expect(Set(game.state.allCards.map(\.id)).count == variant.cardCount)
        }
        while game.undo() {}
        #expect(game.state.checkpoint == start)
        var redone = 0
        while game.redo() { redone += 1 }
        #expect(redone == steps)
    }
}

@Test func catalogBuildsEveryTableauGame() {
    #expect(GameCatalog.specialtyMetadata.count == 47)
    #expect(GameCatalog.allMetadata.count == TableauVariant.allCases.count + GameCatalog.specialtyMetadata.count)
    for metadata in GameCatalog.allMetadata {
        let game = GameCatalog.make(id: metadata.id, dealNumber: 2)
        #expect(game?.metadata == metadata)
        #expect(game?.state.allCards.count == metadata.decks * 52)
    }
    #expect(GameCatalog.make(id: "missing") == nil)
}

@Test func winningPositionIsDetected() {
    var game = TableauGame(variant: .freecell, dealNumber: 1)
    var pool = game.state.allCards.map { card in
        var up = card
        up.faceUp = true
        return up
    }
    for pile in game.state.piles.indices {
        game.state.piles[pile].cards = []
    }
    for foundation in game.layout.foundations {
        let suit = game.state.piles[foundation].suit!
        var built: [Card] = []
        for rank in Rank.allCases {
            let index = pool.firstIndex { $0.suit == suit && $0.rank == rank }!
            built.append(pool.remove(at: index))
        }
        game.state.piles[foundation].cards = built
    }
    #expect(pool.isEmpty)
    #expect(game.isWonState())
}
