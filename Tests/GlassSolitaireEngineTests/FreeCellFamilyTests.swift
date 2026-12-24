import Testing
@testable import GlassSolitaireEngine

@Test func freeCellFamilyDealsMatchThePySolShapes() {
    let relaxed = TableauGame(variant: .relaxedFreeCell, dealNumber: 4)
    #expect(relaxed.layout.tableau.map { relaxed.state.piles[$0].cards.count } == [7, 7, 7, 7, 6, 6, 6, 6])
    #expect(relaxed.layout.freeCells.allSatisfy { relaxed.state.piles[$0].cards.isEmpty })
    #expect(!relaxed.presentsStock)
    #expect(!relaxed.presentsWaste)

    let bakers = TableauGame(variant: .bakersGame, dealNumber: 4)
    #expect(bakers.layout.tableau.map { bakers.state.piles[$0].cards.count } == [7, 7, 7, 7, 6, 6, 6, 6])

    let kingOnly = TableauGame(variant: .kingOnlyBakersGame, dealNumber: 4)
    #expect(kingOnly.layout.freeCells.count == 4)
    #expect(kingOnly.layout.tableau.map { kingOnly.state.piles[$0].cards.count } == [7, 7, 7, 7, 6, 6, 6, 6])

    let fore = TableauGame(variant: .foreCell, dealNumber: 4)
    #expect(fore.layout.tableau.map { fore.state.piles[$0].cards.count } == Array(repeating: 6, count: 8))
    #expect(fore.layout.freeCells.allSatisfy { fore.state.piles[$0].cards.count == 1 })
    let foreFaceUp = (fore.layout.tableau + fore.layout.freeCells).allSatisfy { pile in
        fore.state.piles[pile].cards.allSatisfy { $0.faceUp }
    }
    #expect(foreFaceUp)

    let eight = TableauGame(variant: .eightOff, dealNumber: 4)
    #expect(eight.layout.tableau.count == 8)
    #expect(eight.layout.freeCells.count == 8)
    #expect(eight.layout.tableau.allSatisfy { eight.state.piles[$0].cards.count == 6 })
    for (index, cell) in eight.layout.freeCells.enumerated() {
        let filled = index.isMultiple(of: 2)
        #expect(eight.state.piles[cell].cards.count == (filled ? 1 : 0))
    }

    let sea = TableauGame(variant: .seahavenTowers, dealNumber: 4)
    #expect(sea.layout.tableau.count == 10)
    #expect(sea.layout.tableau.allSatisfy { sea.state.piles[$0].cards.count == 5 })
    for (index, cell) in sea.layout.freeCells.enumerated() {
        let filled = index == 1 || index == 2
        #expect(sea.state.piles[cell].cards.count == (filled ? 1 : 0))
    }
    #expect(sea.state.piles[sea.layout.talon[0]].cards.isEmpty)
}

@Test func relaxedFreeCellMovesASequenceWithNoFreeCells() {
    var game = TableauGame(variant: .relaxedFreeCell, dealNumber: 2)
    let columns = game.layout.tableau
    let heartSeven = Card(id: 1, suit: .hearts, rank: .seven, faceUp: true)
    let spadeSix = Card(id: 2, suit: .spades, rank: .six, faceUp: true)
    let heartFive = Card(id: 3, suit: .hearts, rank: .five, faceUp: true)
    for cell in game.layout.freeCells {
        game.state.piles[cell].cards = [Card(id: 100 + cell, suit: .clubs, rank: .ace, faceUp: true)]
    }
    game.state.piles[columns[0]].cards = [heartSeven]
    game.state.piles[columns[1]].cards = [spadeSix, heartFive]
    let moved = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 2), label: "run"))
    #expect(moved)
    let undone = game.undo()
    #expect(undone)
    #expect(game.state.piles[columns[0]].cards == [heartSeven])
}

@Test func bakersGameBuildsInSuitAndUsesTheSupermove() {
    var game = TableauGame(variant: .bakersGame, dealNumber: 2)
    let columns = game.layout.tableau
    let heartEight = Card(id: 1, suit: .hearts, rank: .eight, faceUp: true)
    let spadeSeven = Card(id: 2, suit: .spades, rank: .seven, faceUp: true)
    game.state.piles[columns[0]].cards = [heartEight]
    game.state.piles[columns[1]].cards = [spadeSeven]
    let wrongSuit = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 1), label: "suit"))
    #expect(!wrongSuit)

    var run: [Card] = []
    for offset in 0..<6 {
        let rank = Rank(rawValue: 7 - offset)!
        run.append(Card(id: 10 + offset, suit: .hearts, rank: rank, faceUp: true))
    }
    game.state.piles[columns[1]].cards = run
    for index in 2..<columns.count {
        game.state.piles[columns[index]].cards = [Card(id: 40 + index, suit: .clubs, rank: .king, faceUp: true)]
    }
    let tooLong = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 6), label: "six"))
    #expect(!tooLong)
    game.state.piles[columns[1]].cards = Array(run.prefix(5))
    let allowed = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 5), label: "five"))
    #expect(allowed)
}

@Test func kingOnlyAndForeCellLimitSequencesToEmptyCells() {
    var kingOnly = TableauGame(variant: .kingOnlyBakersGame, dealNumber: 3)
    let columns = kingOnly.layout.tableau
    let queen = Card(id: 1, suit: .hearts, rank: .queen, faceUp: true)
    let king = Card(id: 2, suit: .spades, rank: .king, faceUp: true)
    kingOnly.state.piles[columns[0]].cards = []
    kingOnly.state.piles[columns[1]].cards = [queen]
    let refused = kingOnly.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 1), label: "queen"))
    #expect(!refused)
    kingOnly.state.piles[columns[1]].cards = [king]
    let accepted = kingOnly.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 1), label: "king"))
    #expect(accepted)

    var fore = TableauGame(variant: .foreCell, dealNumber: 3)
    let foreColumns = fore.layout.tableau
    let heartSix = Card(id: 8, suit: .hearts, rank: .six, faceUp: true)
    let spadeFive = Card(id: 9, suit: .spades, rank: .five, faceUp: true)
    let heartFour = Card(id: 10, suit: .hearts, rank: .four, faceUp: true)
    fore.state.piles[foreColumns[0]].cards = [heartSix]
    fore.state.piles[foreColumns[1]].cards = [spadeFive, heartFour]
    let blocked = fore.apply(Move(action: .transfer(from: foreColumns[1], to: foreColumns[0], count: 2), label: "two"))
    #expect(!blocked)
    fore.state.piles[fore.layout.freeCells[0]].cards = []
    let opened = fore.apply(Move(action: .transfer(from: foreColumns[1], to: foreColumns[0], count: 2), label: "two"))
    #expect(opened)
}

@Test func penguinOpensThreeFoundationsAndWrapsBySuit() {
    var game = TableauGame(variant: .penguin, dealNumber: 11)
    #expect(game.layout.tableau.count == 7)
    #expect(game.layout.freeCells.count == 7)
    #expect(game.layout.tableau.allSatisfy { game.state.piles[$0].cards.count == 7 })
    #expect(game.layout.freeCells.allSatisfy { game.state.piles[$0].cards.isEmpty })
    let base = game.state.baseRank
    #expect(base != nil)
    let started = game.layout.foundations.filter { !game.state.piles[$0].cards.isEmpty }
    #expect(started.count == 3)
    #expect(started.allSatisfy { game.state.piles[$0].top?.rank == base })
    let loose = game.layout.tableau.reduce(0) { count, pile in
        count + game.state.piles[pile].cards.filter { $0.rank == base }.count
    }
    #expect(loose == 1)

    let foundation = started[0]
    let back = game.apply(Move(action: .transfer(from: foundation, to: game.layout.tableau[0], count: 1), label: "back"))
    #expect(!back)

    let columns = game.layout.tableau
    let king = Card(id: 70, suit: .clubs, rank: .king, faceUp: true)
    let ace = Card(id: 71, suit: .clubs, rank: .ace, faceUp: true)
    game.state.piles[columns[0]].cards = [ace]
    game.state.piles[columns[1]].cards = [king]
    let wrapped = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 1), label: "wrap"))
    #expect(wrapped)
    let undone = game.undo()
    #expect(undone)

    guard let needed = base?.predecessor(wrap: true) else {
        Issue.record("Penguin has no base rank")
        return
    }
    let filler = Card(id: 72, suit: .diamonds, rank: needed, faceUp: true)
    let other = Card(id: 73, suit: .diamonds, rank: needed == .ace ? .two : .ace, faceUp: true)
    game.state.piles[columns[0]].cards = []
    game.state.piles[columns[1]].cards = [other]
    let wrongEmpty = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 1), label: "empty"))
    #expect(!wrongEmpty)
    game.state.piles[columns[1]].cards = [filler]
    let rightEmpty = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 1), label: "base"))
    #expect(rightEmpty)
}
