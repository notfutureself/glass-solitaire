import Testing
@testable import GlassSolitaireEngine

@Test func pyramidDealPairsKingsAndRedeals() {
    let dealt = PyramidGame(dealNumber: 4)
    #expect(dealt.state.allCards.count == 52)
    #expect(dealt.state.piles[PyramidGame.wasteIndex].cards.count == 1)
    #expect(dealt.state.piles[PyramidGame.talonIndex].cards.count == 23)
    #expect(dealt.state.piles[PyramidGame.talonIndex].top?.faceUp == true)
    let down = dealt.state.piles[PyramidGame.talonIndex].cards.dropLast().allSatisfy { !$0.faceUp }
    #expect(down)
    #expect(PyramidGame.position(ofPile: PyramidGame.pyramidStart)?.row == 0)
    #expect(PyramidGame.position(ofPile: PyramidGame.pyramidStart + 21)?.row == 6)

    var game = dealt
    let left = PyramidGame.pyramidStart + 21
    let right = left + 1
    game.state.piles[left].cards = [Card(id: 200, suit: .hearts, rank: .six, faceUp: true)]
    game.state.piles[right].cards = [Card(id: 201, suit: .clubs, rank: .seven, faceUp: true)]
    let paired = game.apply(Move(action: .pairRemove(first: left, second: right), label: "pair"))
    #expect(paired)
    #expect(game.state.piles[left].cards.isEmpty)
    #expect(game.state.piles[right].cards.isEmpty)
    let undone = game.undo()
    #expect(undone)
    #expect(game.state.piles[left].top?.rank == .six)

    game.state.piles[PyramidGame.pyramidStart].cards = [Card(id: 202, suit: .spades, rank: .king, faceUp: true)]
    let buriedKing = game.apply(Move(action: .singleRemove(pile: PyramidGame.pyramidStart), label: "buried"))
    #expect(!buriedKing)

    game.state.piles[left].cards = [Card(id: 203, suit: .diamonds, rank: .king, faceUp: true)]
    let removedKing = game.apply(Move(action: .singleRemove(pile: left), label: "king"))
    #expect(removedKing)
    #expect(game.state.piles[left].cards.isEmpty)

    var passes = PyramidGame(dealNumber: 8)
    let openingStock = passes.state.piles[PyramidGame.talonIndex].cards.count
    for _ in 0..<openingStock {
        let drew = passes.apply(Move(action: .stockDeal, label: "deal"))
        #expect(drew)
    }
    #expect(passes.state.piles[PyramidGame.talonIndex].cards.isEmpty)
    let firstTurn = passes.apply(Move(action: .stockDeal, label: "turn"))
    #expect(firstTurn)
    #expect(passes.state.round == 2)
    while !passes.state.piles[PyramidGame.talonIndex].cards.isEmpty {
        let drew = passes.apply(Move(action: .stockDeal, label: "deal"))
        #expect(drew)
    }
    let secondTurn = passes.apply(Move(action: .stockDeal, label: "turn"))
    #expect(secondTurn)
    #expect(passes.state.round == 3)
    while !passes.state.piles[PyramidGame.talonIndex].cards.isEmpty {
        let drew = passes.apply(Move(action: .stockDeal, label: "deal"))
        #expect(drew)
    }
    #expect(!passes.canDealStock())
}

@Test func golfPlaysOneRankEitherWayAndDetectsAClearTable() {
    var game = GolfGame(dealNumber: 2)
    #expect(game.state.allCards.count == 52)
    let columnCounts = game.layout.tableau.map { game.state.piles[$0].cards.count }
    #expect(columnCounts == Array(repeating: 5, count: 7))
    #expect(game.state.piles[0].cards.count == 16)
    #expect(game.state.piles[1].cards.count == 1)

    let column = game.layout.tableau[0]
    game.state.piles[1].cards = [Card(id: 1, suit: .spades, rank: .ten, faceUp: true)]
    game.state.piles[column].cards = [Card(id: 2, suit: .hearts, rank: .jack, faceUp: true)]
    let played = game.apply(Move(action: .transfer(from: column, to: 1, count: 1), label: "play"))
    #expect(played)
    #expect(game.state.piles[1].top?.rank == .jack)

    game.state.piles[column].cards = [Card(id: 3, suit: .clubs, rank: .jack, faceUp: true)]
    let sameRank = game.apply(Move(action: .transfer(from: column, to: 1, count: 1), label: "same"))
    #expect(!sameRank)

    game.state.piles[1].cards = [Card(id: 4, suit: .hearts, rank: .king, faceUp: true)]
    game.state.piles[column].cards = [Card(id: 5, suit: .clubs, rank: .ace, faceUp: true)]
    let wrap = game.apply(Move(action: .transfer(from: column, to: 1, count: 1), label: "wrap"))
    #expect(!wrap)

    for pile in game.layout.tableau {
        game.state.piles[pile].cards = []
    }
    #expect(game.isWonState())
}

@Test func triPeaksWrapsAndTurnsUncoveredCardsFaceUp() {
    var game = TriPeaksGame(dealNumber: 5)
    #expect(game.state.allCards.count == 52)
    let faceDown = (0..<18).filter { index in
        game.state.piles[TriPeaksGame.peakStart + index].top?.faceUp == false
    }
    #expect(faceDown.count == 18)
    let bottomFree = game.isFree(TriPeaksGame.peakStart + 18)
    #expect(bottomFree)
    #expect(!game.isFree(TriPeaksGame.peakStart))

    let covered = TriPeaksGame.peakStart + 9
    let leftCover = TriPeaksGame.peakStart + 18
    let rightCover = TriPeaksGame.peakStart + 19
    game.state.piles[rightCover].cards = []
    game.state.piles[leftCover].cards = [Card(id: 10, suit: .hearts, rank: .five, faceUp: true)]
    game.state.piles[TriPeaksGame.wasteIndex].cards = [Card(id: 11, suit: .clubs, rank: .four, faceUp: true)]
    game.state.piles[covered].cards = [Card(id: 12, suit: .spades, rank: .nine, faceUp: false)]
    let played = game.apply(Move(action: .transfer(from: leftCover, to: TriPeaksGame.wasteIndex, count: 1), label: "play"))
    #expect(played)
    #expect(game.state.piles[covered].top?.faceUp == true)

    game.state.piles[TriPeaksGame.wasteIndex].cards = [Card(id: 13, suit: .diamonds, rank: .king, faceUp: true)]
    game.state.piles[leftCover].cards = [Card(id: 14, suit: .spades, rank: .ace, faceUp: true)]
    let wrapped = game.apply(Move(action: .transfer(from: leftCover, to: TriPeaksGame.wasteIndex, count: 1), label: "wrap"))
    #expect(wrapped)

    for pile in game.layout.special {
        game.state.piles[pile].cards = []
    }
    #expect(game.isWonState())
}

@Test func acesUpDiscardsLowerCardsAndKeepsAces() {
    var game = AcesUpGame(dealNumber: 3)
    #expect(game.state.piles[0].cards.count == 48)
    #expect(game.layout.tableau.allSatisfy { game.state.piles[$0].cards.count == 1 })
    let columns = game.layout.tableau
    game.state.piles[columns[0]].cards = [Card(id: 1, suit: .hearts, rank: .ace, faceUp: true)]
    game.state.piles[columns[1]].cards = [Card(id: 2, suit: .hearts, rank: .five, faceUp: true)]
    game.state.piles[columns[2]].cards = [Card(id: 3, suit: .spades, rank: .king, faceUp: true)]
    game.state.piles[columns[3]].cards = [Card(id: 4, suit: .clubs, rank: .nine, faceUp: true)]
    let discarded = game.apply(Move(action: .singleRemove(pile: columns[1]), label: "discard"))
    #expect(discarded)
    #expect(game.state.piles[1].cards.count == 1)
    let aceStays = game.apply(Move(action: .singleRemove(pile: columns[0]), label: "ace"))
    #expect(!aceStays)
    let moved = game.apply(Move(action: .transfer(from: columns[3], to: columns[1], count: 1), label: "fill"))
    #expect(moved)
    #expect(game.state.piles[columns[1]].top?.rank == .nine)

    for pile in game.state.piles.indices {
        game.state.piles[pile].cards = []
    }
    var id = 0
    for suit in Suit.allCases {
        for rank in Rank.allCases where rank != .ace {
            game.state.piles[1].cards.append(Card(id: id, suit: suit, rank: rank, faceUp: true))
            id += 1
        }
        game.state.piles[columns[suit.rawValue]].cards = [Card(id: id, suit: suit, rank: .ace, faceUp: true)]
        id += 1
    }
    #expect(game.isWonState())
}

@Test func accordionCompactsTheRowAndRestoresItOnUndo() {
    var game = AccordionGame(dealNumber: 9)
    #expect(game.state.piles[AccordionGame.rowIndex].cards.count == 3)
    #expect(game.state.piles[AccordionGame.talonIndex].cards.count == 49)
    let row = [
        Card(id: 1, suit: .spades, rank: .ace, faceUp: true),
        Card(id: 2, suit: .hearts, rank: .two, faceUp: true),
        Card(id: 3, suit: .diamonds, rank: .three, faceUp: true),
        Card(id: 4, suit: .clubs, rank: .ace, faceUp: true)
    ]
    game.state.piles[AccordionGame.rowIndex].cards = row
    let tooClose = game.apply(Move(action: .accordion(fromIndex: 2, toIndex: 0), label: "two"))
    #expect(!tooClose)
    let moved = game.apply(Move(action: .accordion(fromIndex: 3, toIndex: 0), label: "three"))
    #expect(moved)
    #expect(game.state.piles[AccordionGame.rowIndex].cards.map(\.id) == [4, 2, 3])
    #expect(game.state.piles[AccordionGame.foundationIndex].cards.map(\.id) == [1])
    let undone = game.undo()
    #expect(undone)
    #expect(game.state.piles[AccordionGame.rowIndex].cards.map(\.id) == [1, 2, 3, 4])
    let redone = game.redo()
    #expect(redone)
    #expect(game.state.piles[AccordionGame.rowIndex].cards.map(\.id) == [4, 2, 3])

    game.state.piles[AccordionGame.rowIndex].cards = [Card(id: 9, suit: .hearts, rank: .king, faceUp: true)]
    game.state.piles[AccordionGame.talonIndex].cards = []
    #expect(game.isWonState())
}

@Test func specialtyHintsAreLegalAndUndoThroughTheCatalog() {
    let ids = GameCatalog.specialtyMetadata.map(\.id)
    for id in ids {
        var game = GameCatalog.make(id: id, dealNumber: 6)
        if game?.hints().isEmpty != false {
            game = (1...12).lazy.compactMap { GameCatalog.make(id: id, dealNumber: $0) }.first { !$0.hints().isEmpty }
        }
        #expect(game != nil)
        guard var game else { continue }
        let start = game.state.checkpoint
        let hints = game.hints()
        #expect(!hints.isEmpty, "\(id) has a move")
        let cardCount = game.metadata.decks * 52
        var steps = 0
        for _ in 0..<12 {
            if game.state.won { break }
            let moves = game.legalMoves()
            if moves.isEmpty { break }
            let move = moves[steps % moves.count]
            let played = game.apply(move)
            #expect(played)
            steps += 1
            #expect(game.state.allCards.count == cardCount)
        }
        while game.undo() {}
        #expect(game.state.checkpoint == start)
        var redone = 0
        while game.redo() { redone += 1 }
        #expect(redone == steps)
    }
}
