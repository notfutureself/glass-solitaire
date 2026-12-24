import Testing
@testable import GlassSolitaireEngine

@Test func halfKlondikeAndFixedRowDealsHaveThePySolShape() {
    let half = TableauGame(variant: .halfKlondike, dealNumber: 4)
    #expect(half.layout.tableau.count == 4)
    for (index, pile) in half.layout.tableau.enumerated() {
        let cards = half.state.piles[pile].cards
        #expect(cards.count == index + 1)
        #expect(cards.last?.faceUp == true)
        #expect(cards.dropLast().allSatisfy { !$0.faceUp })
    }
    #expect(half.state.piles[half.layout.waste[0]].cards.count == 1)
    #expect(half.state.piles[half.layout.talon[0]].cards.count == 41)

    let east = TableauGame(variant: .eastcliff, dealNumber: 4)
    expectFixedRows(east, columns: 7, waste: 1, stock: 30)

    let haven = TableauGame(variant: .easthaven, dealNumber: 4)
    expectFixedRows(haven, columns: 7, waste: 0, stock: 31)
    #expect(!haven.presentsWaste)
    #expect(haven.presentsStock)

    let west = TableauGame(variant: .westcliff, dealNumber: 4)
    expectFixedRows(west, columns: 10, waste: 1, stock: 21)
    let westhaven = TableauGame(variant: .westhaven, dealNumber: 4)
    expectFixedRows(westhaven, columns: 10, waste: 0, stock: 22)

    let gypsy = TableauGame(variant: .gypsy, dealNumber: 4)
    expectFixedRows(gypsy, columns: 8, waste: 0, stock: 80)
    #expect(gypsy.layout.foundations.count == 8)
    #expect(gypsy.state.allCards.count == 104)
    let suits = Dictionary(grouping: gypsy.layout.foundations, by: { gypsy.state.piles[$0].suit })
    #expect(suits.count == 4)
    #expect(suits.values.allSatisfy { $0.count == 2 })

    let whitehead = TableauGame(variant: .whitehead, dealNumber: 4)
    for (index, pile) in whitehead.layout.tableau.enumerated() {
        let cards = whitehead.state.piles[pile].cards
        #expect(cards.count == index + 1)
        #expect(cards.allSatisfy { $0.faceUp })
    }
}

private func expectFixedRows(_ game: TableauGame, columns: Int, waste: Int, stock: Int) {
    #expect(game.layout.tableau.count == columns)
    for pile in game.layout.tableau {
        let cards = game.state.piles[pile].cards
        #expect(cards.count == 3)
        #expect(cards.dropLast().allSatisfy { !$0.faceUp })
        #expect(cards.last?.faceUp == true)
    }
    #expect(game.state.piles[game.layout.waste[0]].cards.count == waste)
    #expect(game.state.piles[game.layout.talon[0]].cards.count == stock)
}

@Test func vegasPaysFiveAndCannotTurnTheWaste() {
    var vegas = TableauGame(variant: .vegasKlondike, dealNumber: 2)
    #expect(vegas.state.score == -52)
    #expect(vegas.state.maxRounds == 1)
    while vegas.canDealStock(), !vegas.state.piles[vegas.layout.talon[0]].cards.isEmpty {
        let dealt = vegas.apply(Move(action: .stockDeal, label: "deal"))
        #expect(dealt)
    }
    #expect(vegas.state.piles[vegas.layout.talon[0]].cards.isEmpty)
    #expect(!vegas.canDealStock())

    var casino = TableauGame(variant: .casinoKlondike, dealNumber: 2)
    #expect(casino.state.maxRounds == 3)
    #expect(casino.state.score == -52)
    while !casino.state.piles[casino.layout.talon[0]].cards.isEmpty {
        let dealt = casino.apply(Move(action: .stockDeal, label: "deal"))
        #expect(dealt)
    }
    #expect(casino.canDealStock())
    let turned = casino.apply(Move(action: .stockDeal, label: "turn"))
    #expect(turned)
    #expect(casino.state.round == 2)
    #expect(!casino.state.piles[casino.layout.talon[0]].cards.isEmpty)
}

@Test func chinamanDrawsThreeAndAllowsOneRedeal() {
    var game = TableauGame(variant: .chinaman, dealNumber: 5)
    #expect(game.state.piles[game.layout.waste[0]].cards.count == 3)
    #expect(game.state.piles[game.layout.talon[0]].cards.count == 21)
    #expect(game.state.maxRounds == 2)
    let map = game.layout
    let queen = Card(id: 900, suit: .hearts, rank: .queen, faceUp: true)
    game.state.piles[map.tableau[0]].cards = []
    game.state.piles[map.tableau[1]].cards = [queen]
    let refused = game.apply(Move(action: .transfer(from: map.tableau[1], to: map.tableau[0], count: 1), label: "queen"))
    #expect(!refused)
    let king = Card(id: 901, suit: .clubs, rank: .king, faceUp: true)
    game.state.piles[map.tableau[1]].cards = [king]
    let accepted = game.apply(Move(action: .transfer(from: map.tableau[1], to: map.tableau[0], count: 1), label: "king"))
    #expect(accepted)
}

@Test func thumbAndPouchAndTrigonBuildByTheirOwnSuitRules() {
    var pouch = TableauGame(variant: .thumbAndPouch, dealNumber: 3)
    let map = pouch.layout
    let heartSix = Card(id: 1, suit: .hearts, rank: .six, faceUp: true)
    let heartFive = Card(id: 2, suit: .hearts, rank: .five, faceUp: true)
    let diamondFive = Card(id: 3, suit: .diamonds, rank: .five, faceUp: true)
    pouch.state.piles[map.tableau[0]].cards = [heartSix]
    pouch.state.piles[map.tableau[1]].cards = [heartFive]
    let sameSuit = pouch.apply(Move(action: .transfer(from: map.tableau[1], to: map.tableau[0], count: 1), label: "same"))
    #expect(!sameSuit)
    pouch.state.piles[map.tableau[1]].cards = [diamondFive]
    let otherSuit = pouch.apply(Move(action: .transfer(from: map.tableau[1], to: map.tableau[0], count: 1), label: "other"))
    #expect(otherSuit)
    let pouchUndone = pouch.undo()
    #expect(pouchUndone)

    var trigon = TableauGame(variant: .trigon, dealNumber: 3)
    let columns = trigon.layout.tableau
    let heartKing = Card(id: 4, suit: .hearts, rank: .king, faceUp: true)
    let heartQueen = Card(id: 5, suit: .hearts, rank: .queen, faceUp: true)
    let spadeQueen = Card(id: 6, suit: .spades, rank: .queen, faceUp: true)
    trigon.state.piles[columns[0]].cards = [heartKing]
    trigon.state.piles[columns[1]].cards = [spadeQueen]
    let wrongSuit = trigon.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 1), label: "suit"))
    #expect(!wrongSuit)
    trigon.state.piles[columns[1]].cards = [heartQueen]
    let matched = trigon.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 1), label: "match"))
    #expect(matched)
    let trigonUndone = trigon.undo()
    #expect(trigonUndone)
    #expect(trigon.state.piles[columns[0]].cards == [heartKing])
}

@Test func whiteheadMovesASameSuitRunOntoTheSameColor() {
    var game = TableauGame(variant: .whitehead, dealNumber: 6)
    let map = game.layout.tableau
    let diamondSeven = Card(id: 1, suit: .diamonds, rank: .seven, faceUp: true)
    let heartSix = Card(id: 2, suit: .hearts, rank: .six, faceUp: true)
    let heartFive = Card(id: 3, suit: .hearts, rank: .five, faceUp: true)
    let spadeSix = Card(id: 4, suit: .spades, rank: .six, faceUp: true)
    let diamondSix = Card(id: 5, suit: .diamonds, rank: .six, faceUp: true)
    game.state.piles[map[0]].cards = [diamondSeven]
    game.state.piles[map[1]].cards = [heartSix, heartFive]
    game.state.piles[map[2]].cards = [spadeSix]
    let mixedFive = Card(id: 7, suit: .hearts, rank: .five, faceUp: true)
    game.state.piles[map[3]].cards = [diamondSix, mixedFive]
    let run = game.apply(Move(action: .transfer(from: map[1], to: map[0], count: 2), label: "run"))
    #expect(run)
    let undone = game.undo()
    #expect(undone)
    let wrongColor = game.apply(Move(action: .transfer(from: map[2], to: map[0], count: 1), label: "color"))
    #expect(!wrongColor)
    let mixed = game.apply(Move(action: .transfer(from: map[3], to: map[0], count: 2), label: "mixed"))
    #expect(!mixed)
    game.state.piles[map[2]].cards = []
    let four = Card(id: 6, suit: .clubs, rank: .four, faceUp: true)
    game.state.piles[map[1]].cards = [four]
    let filled = game.apply(Move(action: .transfer(from: map[1], to: map[2], count: 1), label: "empty"))
    #expect(filled)
}

@Test func easthavenDealsOntoEveryColumnIncludingAnEmptyOne() {
    var game = TableauGame(variant: .easthaven, dealNumber: 8)
    let columns = game.layout.tableau
    let before = columns.map { game.state.piles[$0].cards.count }
    game.state.piles[columns[0]].cards = []
    let stock = game.state.piles[game.layout.talon[0]].cards.count
    let dealt = game.apply(Move(action: .stockDeal, label: "row"))
    #expect(dealt)
    #expect(game.state.piles[columns[0]].cards.count == 1)
    #expect(game.state.piles[columns[0]].top?.faceUp == true)
    for index in 1..<columns.count {
        #expect(game.state.piles[columns[index]].cards.count == before[index] + 1)
    }
    #expect(game.state.piles[game.layout.talon[0]].cards.count == stock - columns.count)
    let undone = game.undo()
    #expect(undone)
    #expect(game.state.piles[columns[0]].cards.isEmpty)
    #expect(game.state.piles[game.layout.talon[0]].cards.count == stock)
}

@Test func westcliffKeepsACardThatReachedAFoundation() {
    var game = TableauGame(variant: .westcliff, dealNumber: 9)
    let column = game.layout.tableau[0]
    let foundation = game.layout.foundations.first { game.state.piles[$0].suit == .spades }!
    let ace = Card(id: 50, suit: .spades, rank: .ace, faceUp: true)
    game.state.piles[column].cards = [ace]
    let housed = game.apply(Move(action: .transfer(from: column, to: foundation, count: 1), label: "ace"))
    #expect(housed)
    let back = game.apply(Move(action: .transfer(from: foundation, to: column, count: 1), label: "back"))
    #expect(!back)
    #expect(game.state.piles[foundation].top?.rank == .ace)
    let undone = game.undo()
    #expect(undone)
    #expect(game.state.piles[foundation].cards.isEmpty)
}
