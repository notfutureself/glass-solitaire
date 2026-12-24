import Testing
@testable import GlassSolitaireEngine

@Test func spiderFamilyDealsMatchThePySolShapes() {
    let spiderette = TableauGame(variant: .spiderette, dealNumber: 4)
    for (index, pile) in spiderette.layout.tableau.enumerated() {
        let cards = spiderette.state.piles[pile].cards
        #expect(cards.count == index + 1)
        #expect(cards.last?.faceUp == true)
        #expect(cards.dropLast().allSatisfy { !$0.faceUp })
    }
    #expect(spiderette.state.piles[spiderette.layout.talon[0]].cards.count == 24)
    #expect(spiderette.layout.foundations.count == 4)
    #expect(spiderette.presentsStock)
    #expect(!spiderette.presentsWaste)

    let wisp = TableauGame(variant: .willOTheWisp, dealNumber: 4)
    #expect(wisp.layout.tableau.count == 7)
    for pile in wisp.layout.tableau {
        let cards = wisp.state.piles[pile].cards
        #expect(cards.count == 3)
        #expect(cards.dropLast().allSatisfy { !$0.faceUp })
        #expect(cards.last?.faceUp == true)
    }
    #expect(wisp.state.piles[wisp.layout.talon[0]].cards.count == 31)

    let simon = TableauGame(variant: .simpleSimon, dealNumber: 4)
    let simonCounts = simon.layout.tableau.map { simon.state.piles[$0].cards.count }
    #expect(simonCounts == [8, 8, 8, 7, 6, 5, 4, 3, 2, 1])
    let simonUp = simon.layout.tableau.allSatisfy { pile in
        simon.state.piles[pile].cards.allSatisfy { $0.faceUp }
    }
    #expect(simonUp)
    #expect(!simon.presentsStock)
    #expect(simon.state.allCards.count == 52)

    let mop = TableauGame(variant: .mrsMop, dealNumber: 4)
    #expect(mop.layout.tableau.count == 13)
    #expect(mop.layout.foundations.count == 8)
    #expect(mop.layout.tableau.allSatisfy { mop.state.piles[$0].cards.count == 8 })
    let mopUp = mop.layout.tableau.allSatisfy { pile in
        mop.state.piles[pile].cards.allSatisfy { $0.faceUp }
    }
    #expect(mopUp)
    #expect(mop.state.allCards.count == 104)
    #expect(!mop.presentsStock)

    expectScorpionShape(TableauGame(variant: .scorpion, dealNumber: 6))
    expectScorpionShape(TableauGame(variant: .wasp, dealNumber: 6))

    let relaxed = TableauGame(variant: .relaxedSpider, dealNumber: 8)
    #expect(relaxed.state.piles[relaxed.layout.talon[0]].cards.count == 50)
    #expect(relaxed.layout.foundations.count == 8)
    #expect(relaxed.state.allCards.count == 104)
}

private func expectScorpionShape(_ game: TableauGame) {
    #expect(game.layout.tableau.count == 7)
    for (index, pile) in game.layout.tableau.enumerated() {
        let cards = game.state.piles[pile].cards
        #expect(cards.count == 7)
        if index < 4 {
            #expect(cards.prefix(3).allSatisfy { !$0.faceUp })
            #expect(cards.suffix(4).allSatisfy { $0.faceUp })
        } else {
            #expect(cards.allSatisfy { $0.faceUp })
        }
    }
    #expect(game.state.piles[game.layout.talon[0]].cards.count == 3)
}

@Test func spideretteMovesOnlyASameSuitSequence() {
    var game = TableauGame(variant: .spiderette, dealNumber: 2)
    let columns = game.layout.tableau
    let heartSeven = Card(id: 80, suit: .hearts, rank: .seven, faceUp: true)
    let heartSix = Card(id: 81, suit: .hearts, rank: .six, faceUp: true)
    let spadeSix = Card(id: 82, suit: .spades, rank: .six, faceUp: true)
    let heartFive = Card(id: 83, suit: .hearts, rank: .five, faceUp: true)
    game.state.piles[columns[0]].cards = [heartSeven]
    game.state.piles[columns[1]].cards = [spadeSix, heartFive]
    let mixed = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 2), label: "mixed"))
    #expect(!mixed)
    game.state.piles[columns[1]].cards = [heartSix]
    let single = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 1), label: "suit"))
    #expect(single)
    let undone = game.undo()
    #expect(undone)
}

@Test func simpleSimonLimitsSuitChangesByEmptyColumns() {
    var game = TableauGame(variant: .simpleSimon, dealNumber: 3)
    let columns = game.layout.tableau
    let heartEight = Card(id: 90, suit: .hearts, rank: .eight, faceUp: true)
    let spadeSeven = Card(id: 91, suit: .spades, rank: .seven, faceUp: true)
    let heartSix = Card(id: 92, suit: .hearts, rank: .six, faceUp: true)
    let heartSeven = Card(id: 93, suit: .hearts, rank: .seven, faceUp: true)
    game.state.piles[columns[0]].cards = [heartEight]
    game.state.piles[columns[1]].cards = [spadeSeven, heartSix]
    let blocked = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 2), label: "two"))
    #expect(!blocked)
    game.state.piles[columns[1]].cards = [heartSeven]
    let pure = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 1), label: "pure"))
    #expect(pure)
    let undone = game.undo()
    #expect(undone)

    game.state.piles[columns[1]].cards = [spadeSeven, heartSix]
    game.state.piles[columns[2]].cards = []
    let ontoFilled = game.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 2), label: "filled"))
    #expect(ontoFilled)
    let restored = game.undo()
    #expect(restored)
    let ontoEmpty = game.apply(Move(action: .transfer(from: columns[1], to: columns[2], count: 2), label: "empty"))
    #expect(!ontoEmpty)
}

@Test func scorpionKeepsAKingOnAnEmptyColumnAndWaspDoesNot() {
    var scorpion = TableauGame(variant: .scorpion, dealNumber: 5)
    let columns = scorpion.layout.tableau
    let heartKing = Card(id: 100, suit: .hearts, rank: .king, faceUp: true)
    let heartQueen = Card(id: 101, suit: .hearts, rank: .queen, faceUp: true)
    let spadeJack = Card(id: 102, suit: .spades, rank: .jack, faceUp: true)
    let clubFive = Card(id: 103, suit: .clubs, rank: .five, faceUp: true)
    scorpion.state.piles[columns[0]].cards = [heartKing]
    scorpion.state.piles[columns[1]].cards = [heartQueen, spadeJack]
    let pile = scorpion.apply(Move(action: .transfer(from: columns[1], to: columns[0], count: 2), label: "pile"))
    #expect(pile)
    let undone = scorpion.undo()
    #expect(undone)
    scorpion.state.piles[columns[2]].cards = []
    scorpion.state.piles[columns[1]].cards = [clubFive]
    let refused = scorpion.apply(Move(action: .transfer(from: columns[1], to: columns[2], count: 1), label: "empty"))
    #expect(!refused)

    var wasp = TableauGame(variant: .wasp, dealNumber: 5)
    wasp.state.piles[wasp.layout.tableau[0]].cards = []
    wasp.state.piles[wasp.layout.tableau[1]].cards = [clubFive]
    let accepted = wasp.apply(Move(action: .transfer(from: wasp.layout.tableau[1], to: wasp.layout.tableau[0], count: 1), label: "any"))
    #expect(accepted)
}

@Test func relaxedSpiderDealsOntoAnEmptyColumn() {
    var game = TableauGame(variant: .relaxedSpider, dealNumber: 9)
    let columns = game.layout.tableau
    let stock = game.state.piles[game.layout.talon[0]].cards.count
    game.state.piles[columns[0]].cards = []
    #expect(game.canDealStock())
    let dealt = game.apply(Move(action: .stockDeal, label: "row"))
    #expect(dealt)
    #expect(game.state.piles[columns[0]].cards.count == 1)
    #expect(game.state.piles[columns[0]].top?.faceUp == true)
    #expect(game.state.piles[game.layout.talon[0]].cards.count == stock - columns.count)
    let undone = game.undo()
    #expect(undone)
    #expect(game.state.piles[columns[0]].cards.isEmpty)
}
