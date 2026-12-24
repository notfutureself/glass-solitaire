import Testing
@testable import GlassSolitaireEngine

@Test func montanaRemovesTheAcesAndBuildsIntoAGap() {
    let montana = MontanaGame(kind: .montana, dealNumber: 4)
    #expect(montana.state.allCards.count == 52)
    #expect(montana.layout.tableau.count == 52)
    #expect(montana.state.piles[1].cards.count == 4)
    #expect(montana.state.piles[1].cards.allSatisfy { $0.rank == .ace })
    let filled = montana.layout.tableau.filter { !montana.state.piles[$0].cards.isEmpty }
    #expect(filled.count == 48)

    var play = montana
    let cells = play.layout.tableau
    for pile in cells {
        play.state.piles[pile].cards = []
    }
    play.state.piles[cells[0]].cards = [Card(id: 300, suit: .spades, rank: .two, faceUp: true)]
    play.state.piles[cells[13]].cards = [Card(id: 301, suit: .hearts, rank: .three, faceUp: true)]
    play.state.piles[cells[14]].cards = [Card(id: 302, suit: .spades, rank: .three, faceUp: true)]
    let wrongRank = play.apply(Move(action: .transfer(from: cells[13], to: cells[1], count: 1), label: "heart"))
    #expect(!wrongRank)
    let right = play.apply(Move(action: .transfer(from: cells[14], to: cells[1], count: 1), label: "spade"))
    #expect(right)
    #expect(play.state.piles[cells[1]].top?.id == 302)
    let notATwo = play.apply(Move(action: .transfer(from: cells[13], to: cells[26], count: 1), label: "start"))
    #expect(!notATwo)

    let before = play.state.allCards.map(\.id).sorted()
    let redealt = play.apply(Move(action: .stockDeal, label: "redeal"))
    #expect(redealt)
    #expect(play.state.round == 2)
    #expect(play.state.allCards.map(\.id).sorted() == before)
    let undone = play.undo()
    #expect(undone)
    #expect(play.state.round == 1)
    #expect(play.state.piles[cells[1]].top?.id == 302)
}

@Test func moonDealsAndStationKeepsTheLastSpace() {
    let blue = MontanaGame(kind: .blueMoon, dealNumber: 2)
    #expect(blue.layout.tableau.count == 56)
    #expect(blue.state.allCards.count == 52)
    #expect([0, 14, 28, 42].allSatisfy { blue.state.piles[blue.layout.tableau[$0]].top?.rank == .ace })

    let red = MontanaGame(kind: .redMoon, dealNumber: 3)
    #expect([0, 14, 28, 42].allSatisfy { red.state.piles[red.layout.tableau[$0]].top?.rank == .ace })
    #expect([1, 15, 29, 43].allSatisfy { red.state.piles[red.layout.tableau[$0]].cards.isEmpty })
    #expect(red.state.allCards.count == 52)

    var station = MontanaGame(kind: .station, dealNumber: 5)
    let cells = station.layout.tableau
    for pile in cells {
        station.state.piles[pile].cards = []
    }
    station.state.piles[cells[0]].cards = [Card(id: 310, suit: .clubs, rank: .two, faceUp: true)]
    station.state.piles[cells[1]].cards = [Card(id: 311, suit: .clubs, rank: .three, faceUp: true)]
    station.state.piles[cells[12]].cards = [Card(id: 312, suit: .diamonds, rank: .king, faceUp: true)]
    let turned = station.apply(Move(action: .stockDeal, label: "redeal"))
    #expect(turned)
    #expect(station.state.piles[cells[0]].top?.id == 310)
    #expect(station.state.piles[cells[1]].top?.id == 311)
    #expect(station.state.piles[cells[12]].cards.isEmpty)
    #expect(station.state.allCards.count == 7)
    #expect(station.state.piles[1].cards.count == 4)
}
