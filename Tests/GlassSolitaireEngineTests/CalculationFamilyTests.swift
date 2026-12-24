import Testing
@testable import GlassSolitaireEngine

@Test func calculationDealsTheIntervalBasesAndHoldsOneWasteCard() {
    let calculation = HoldingPileGame(kind: .calculation, dealNumber: 3)
    let bases = calculation.layout.foundations.map { calculation.state.piles[$0].cards.first?.rank }
    #expect(bases == [.ace, .two, .three, .four])
    #expect(calculation.state.piles[HoldingPileGame.wasteIndex].cards.count == 1)
    #expect(calculation.layout.tableau.allSatisfy { calculation.state.piles[$0].cards.isEmpty })
    #expect(calculation.state.allCards.count == 52)
    #expect(!calculation.canDealStock())

    var play = calculation
    let waste = HoldingPileGame.wasteIndex
    play.state.piles[waste].cards = [Card(id: 200, suit: .hearts, rank: .two, faceUp: true)]
    let built = play.apply(Move(action: .transfer(from: waste, to: play.layout.foundations[0], count: 1), label: "two"))
    #expect(built)
    #expect(play.state.piles[play.layout.foundations[0]].cards.count == 2)
    let skipped = play.apply(Move(action: .transfer(from: waste, to: play.layout.foundations[0], count: 1), label: "empty"))
    #expect(!skipped)
    #expect(play.canDealStock())
    let dealt = play.apply(Move(action: .stockDeal, label: "deal"))
    #expect(dealt)
    #expect(play.state.piles[waste].cards.count == 1)

    play.state.piles[waste].cards = [Card(id: 201, suit: .clubs, rank: .king, faceUp: true)]
    let held = play.apply(Move(action: .transfer(from: waste, to: play.layout.tableau[0], count: 1), label: "hold"))
    #expect(held)
    #expect(play.state.piles[play.layout.tableau[0]].cards.count == 1)
    let between = play.apply(Move(
        action: .transfer(from: play.layout.tableau[0], to: play.layout.tableau[1], count: 1),
        label: "across"
    ))
    #expect(!between)

    let hopscotch = HoldingPileGame(kind: .hopscotch, dealNumber: 4)
    #expect(hopscotch.layout.foundations.allSatisfy { pile in
        hopscotch.state.piles[pile].cards.first?.suit == .clubs
    })

    let imaginary = HoldingPileGame(kind: .imaginaryThirteen, dealNumber: 5)
    let imaginaryBases = imaginary.layout.foundations.map { imaginary.state.piles[$0].cards.first?.rank }
    #expect(imaginaryBases == [.ace, .two, .three, .four, .five, .six, .seven, .eight])
    #expect(imaginary.state.allCards.count == 104)
    #expect(imaginary.layout.tableau.count == 4)
}

@Test func numericaBuildsAnySuitAndLadyBettyKeepsTheSuit() {
    let numerica = HoldingPileGame(kind: .numerica, dealNumber: 2)
    #expect(numerica.layout.foundations.count == 4)
    #expect(numerica.layout.tableau.count == 4)
    #expect(numerica.layout.foundations.allSatisfy { numerica.state.piles[$0].cards.isEmpty })
    #expect(numerica.state.piles[HoldingPileGame.wasteIndex].cards.count == 1)
    #expect(numerica.state.allCards.count == 52)

    var play = numerica
    let waste = HoldingPileGame.wasteIndex
    play.state.piles[waste].cards = [Card(id: 210, suit: .diamonds, rank: .ace, faceUp: true)]
    let ace = play.apply(Move(action: .transfer(from: waste, to: play.layout.foundations[0], count: 1), label: "ace"))
    #expect(ace)
    play.state.piles[waste].cards = [Card(id: 211, suit: .spades, rank: .three, faceUp: true)]
    let skip = play.apply(Move(action: .transfer(from: waste, to: play.layout.foundations[0], count: 1), label: "three"))
    #expect(!skip)
    play.state.piles[waste].cards = [Card(id: 212, suit: .spades, rank: .two, faceUp: true)]
    let two = play.apply(Move(action: .transfer(from: waste, to: play.layout.foundations[0], count: 1), label: "two"))
    #expect(two)

    let betty = HoldingPileGame(kind: .ladyBetty, dealNumber: 6)
    #expect(betty.layout.tableau.count == 6)
    var suited = betty
    suited.state.piles[waste].cards = [Card(id: 220, suit: .hearts, rank: .ace, faceUp: true)]
    let offSuit = suited.layout.foundations.first { suited.state.piles[$0].suit != .hearts }!
    let rejected = suited.apply(Move(action: .transfer(from: waste, to: offSuit, count: 1), label: "off"))
    #expect(!rejected)
    let hearts = suited.layout.foundations.first { suited.state.piles[$0].suit == .hearts }!
    let accepted = suited.apply(Move(action: .transfer(from: waste, to: hearts, count: 1), label: "hearts"))
    #expect(accepted)

    let doubled = HoldingPileGame(kind: .numericaTwo, dealNumber: 8)
    #expect(doubled.state.allCards.count == 104)
    #expect(doubled.layout.foundations.count == 8)
    #expect(doubled.layout.tableau.count == 6)
}
