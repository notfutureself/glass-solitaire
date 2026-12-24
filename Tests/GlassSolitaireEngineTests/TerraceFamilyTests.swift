import Testing
@testable import GlassSolitaireEngine

@Test func terraceSetsTheBaseFromAColumnAndFillsTheGaps() {
    let terrace = TerraceGame(kind: .terrace, dealNumber: 3)
    #expect(terrace.state.allCards.count == 104)
    #expect(terrace.state.piles[TerraceGame.reserveIndex].cards.count == 11)
    #expect(terrace.layout.tableau.prefix(4).allSatisfy { terrace.state.piles[$0].cards.count == 1 })
    #expect(terrace.layout.tableau.dropFirst(4).allSatisfy { terrace.state.piles[$0].cards.isEmpty })
    #expect(terrace.state.baseRank == nil)
    #expect(!terrace.canDealStock())

    var play = terrace
    let source = play.layout.tableau[0]
    let card = Card(id: 400, suit: .hearts, rank: .nine, faceUp: true)
    play.state.piles[source].cards = [card]
    let wrong = play.layout.foundations.first { play.state.piles[$0].suit == .clubs }!
    let rejected = play.apply(Move(action: .transfer(from: source, to: wrong, count: 1), label: "clubs"))
    #expect(!rejected)
    let hearts = play.layout.foundations.first { play.state.piles[$0].suit == .hearts }!
    let opened = play.apply(Move(action: .transfer(from: source, to: hearts, count: 1), label: "base"))
    #expect(opened)
    #expect(play.state.baseRank == .nine)
    #expect(play.state.piles[hearts].top?.id == 400)
    #expect(play.layout.tableau.allSatisfy { !play.state.piles[$0].cards.isEmpty })
    #expect(play.state.piles[TerraceGame.wasteIndex].cards.count == 1)
    #expect(play.canDealStock())

    let queen = TerraceGame(kind: .queenOfItaly, dealNumber: 3)
    var quiet = queen
    let queenSource = quiet.layout.tableau[0]
    let queenCard = quiet.state.piles[queenSource].cards[0]
    let match = quiet.layout.foundations.first { quiet.state.piles[$0].suit == queenCard.suit }!
    let placed = quiet.apply(Move(action: .transfer(from: queenSource, to: match, count: 1), label: "base"))
    #expect(placed)
    #expect(quiet.state.piles[queenSource].cards.isEmpty)
    #expect(quiet.state.piles[TerraceGame.wasteIndex].cards.isEmpty)

    let generals = TerraceGame(kind: .generalsPatience, dealNumber: 4)
    #expect(generals.state.piles[TerraceGame.reserveIndex].cards.count == 13)
    #expect(generals.state.allCards.count == 104)
    let big = TerraceGame(kind: .bigTerrace, dealNumber: 5)
    #expect(big.state.allCards.count == 208)
    #expect(big.layout.tableau.count == 11)
    #expect(big.state.piles[TerraceGame.reserveIndex].cards.count == 19)
    #expect(big.layout.foundations.count == 16)
}
