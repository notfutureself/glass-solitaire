import Testing
@testable import GlassSolitaireEngine

@Test func klondikeLiftsARunThatHasNowhereToGo() {
    var game = TableauGame(variant: .klondike, dealNumber: 1)
    let columns = game.layout.tableau
    for column in columns {
        game.state.piles[column].cards = [Card(id: 1_000 + column, suit: .hearts, rank: .king, faceUp: true)]
    }
    let source = columns[0]
    game.state.piles[source].cards = [
        Card(id: 1, suit: .clubs, rank: .king, faceUp: false),
        Card(id: 2, suit: .hearts, rank: .seven, faceUp: true),
        Card(id: 3, suit: .spades, rank: .six, faceUp: true),
        Card(id: 4, suit: .diamonds, rank: .five, faceUp: true)
    ]
    let waste = game.layout.waste[0]
    game.state.piles[waste].cards = [Card(id: 9, suit: .diamonds, rank: .four, faceUp: true)]

    #expect(game.canPickUp(pile: source, at: 1))
    #expect(game.canPickUp(pile: source, at: 2))
    #expect(game.canPickUp(pile: source, at: 3))
    #expect(!game.canPickUp(pile: source, at: 0))
    #expect(game.destinations(from: source, count: 3).isEmpty)
    #expect(game.destinations(from: source, count: 1).isEmpty)
    #expect(game.canPickUp(pile: waste, at: 0))
    #expect(game.destinations(from: waste, count: 1).isEmpty)

    let talon = game.layout.talon[0]
    let stockTop = game.state.piles[talon].cards.count - 1
    #expect(stockTop >= 0)
    #expect(!game.canPickUp(pile: talon, at: stockTop))

    let wrapped = PlayableGame(game: game)
    #expect(wrapped.canPickUp(pile: source, at: 1))
    #expect(!wrapped.canPickUp(pile: source, at: 0))
    #expect(!wrapped.canPickUp(pile: talon, at: stockTop))
}

@Test func klondikeRefusesABrokenFaceUpRun() {
    var game = TableauGame(variant: .klondike, dealNumber: 1)
    let source = game.layout.tableau[0]
    game.state.piles[source].cards = [
        Card(id: 2, suit: .hearts, rank: .seven, faceUp: true),
        Card(id: 3, suit: .diamonds, rank: .six, faceUp: true),
        Card(id: 4, suit: .spades, rank: .five, faceUp: true)
    ]
    #expect(!game.canPickUp(pile: source, at: 0))
    #expect(game.canPickUp(pile: source, at: 1))
    #expect(game.canPickUp(pile: source, at: 2))
}

@Test func yukonLiftsAnyFaceUpSuffix() {
    var game = TableauGame(variant: .yukon, dealNumber: 1)
    let column = game.layout.tableau[0]
    game.state.piles[column].cards = [
        Card(id: 1, suit: .clubs, rank: .king, faceUp: false),
        Card(id: 2, suit: .spades, rank: .king, faceUp: true),
        Card(id: 3, suit: .hearts, rank: .ace, faceUp: true)
    ]
    #expect(!game.canPickUp(pile: column, at: 0))
    #expect(game.canPickUp(pile: column, at: 1))
    #expect(game.canPickUp(pile: column, at: 2))
}

@Test func spiderLiftsOnlyASameSuitRun() {
    var game = TableauGame(variant: .spider4, dealNumber: 1)
    let column = game.layout.tableau[0]
    game.state.piles[column].cards = [
        Card(id: 1, suit: .spades, rank: .king, faceUp: true),
        Card(id: 2, suit: .hearts, rank: .queen, faceUp: true),
        Card(id: 3, suit: .spades, rank: .five, faceUp: true),
        Card(id: 4, suit: .spades, rank: .four, faceUp: true)
    ]
    #expect(!game.canPickUp(pile: column, at: 0))
    #expect(!game.canPickUp(pile: column, at: 1))
    #expect(game.canPickUp(pile: column, at: 2))
    #expect(game.canPickUp(pile: column, at: 3))
}

@Test func freeCellLiftsASequenceThatExceedsTheSupermove() {
    var game = TableauGame(variant: .freecell, dealNumber: 1)
    for cell in game.layout.freeCells {
        game.state.piles[cell].cards = [Card(id: 800 + cell, suit: .clubs, rank: .ace, faceUp: true)]
    }
    for column in game.layout.tableau {
        game.state.piles[column].cards = [Card(id: 900 + column, suit: .hearts, rank: .king, faceUp: true)]
    }
    let source = game.layout.tableau[0]
    game.state.piles[source].cards = [
        Card(id: 1, suit: .spades, rank: .nine, faceUp: true),
        Card(id: 2, suit: .hearts, rank: .eight, faceUp: true),
        Card(id: 3, suit: .clubs, rank: .seven, faceUp: true)
    ]
    #expect(game.canPickUp(pile: source, at: 0))
    #expect(game.destinations(from: source, count: 3).isEmpty)
}

@Test func foundationsLeaveOnlyWhenTheRulesAllowIt() {
    var klondike = TableauGame(variant: .klondike, dealNumber: 1)
    let open = klondike.layout.foundations[0]
    klondike.state.piles[open].cards = [Card(id: 50, suit: .spades, rank: .ace, faceUp: true)]
    #expect(klondike.canPickUp(pile: open, at: 0))

    var westcliff = TableauGame(variant: .westcliff, dealNumber: 1)
    let locked = westcliff.layout.foundations[0]
    westcliff.state.piles[locked].cards = [Card(id: 51, suit: .spades, rank: .ace, faceUp: true)]
    #expect(!westcliff.canPickUp(pile: locked, at: 0))
}

@Test func pyramidAndRelativesLiftOnlyFreeCards() {
    var pyramid = PyramidGame(dealNumber: 1)
    #expect(!pyramid.canPickUp(pile: PyramidGame.pyramidStart, at: 0))
    #expect(pyramid.canPickUp(pile: PyramidGame.pyramidStart + 21, at: 0))
    let stockTop = pyramid.state.piles[PyramidGame.talonIndex].cards.count - 1
    #expect(pyramid.canPickUp(pile: PyramidGame.talonIndex, at: stockTop))
    pyramid.state.piles[PyramidGame.foundationIndex].cards = [Card(id: 70, suit: .clubs, rank: .king, faceUp: true)]
    #expect(!pyramid.canPickUp(pile: PyramidGame.foundationIndex, at: 0))

    let giza = GizaGame(dealNumber: 3)
    #expect(!giza.canPickUp(pile: PyramidGame.pyramidStart, at: 0))
    #expect(giza.canPickUp(pile: PyramidGame.pyramidStart + 21, at: 0))
    let reserve = giza.layout.reserves[0]
    let reserveTop = giza.state.piles[reserve].cards.count - 1
    #expect(reserveTop > 0)
    #expect(giza.canPickUp(pile: reserve, at: reserveTop))
    #expect(!giza.canPickUp(pile: reserve, at: 0))

    let apophis = ApophisGame(dealNumber: 1)
    let apophisStock = apophis.state.piles[PyramidGame.talonIndex].cards.count - 1
    #expect(!apophis.canPickUp(pile: PyramidGame.talonIndex, at: apophisStock))
    #expect(apophis.canPickUp(pile: PyramidGame.pyramidStart + 21, at: 0))
}

@Test func triPeaksLiftsOnlyAnExposedCard() {
    let peaks = TriPeaksGame(open: true, dealNumber: 2)
    for pile in peaks.layout.special {
        let index = peaks.state.piles[pile].cards.count - 1
        #expect(peaks.canPickUp(pile: pile, at: index) == peaks.isFree(pile))
    }
    #expect(!peaks.canPickUp(pile: TriPeaksGame.wasteIndex, at: 0))
    let stockTop = peaks.state.piles[TriPeaksGame.talonIndex].cards.count - 1
    #expect(!peaks.canPickUp(pile: TriPeaksGame.talonIndex, at: stockTop))
}

@Test func accordionLiftsAnyRowCardButNotTheStock() {
    let game = AccordionGame(dealNumber: 1)
    let row = game.state.piles[AccordionGame.rowIndex].cards
    #expect(row.count >= 3)
    #expect(game.canPickUp(pile: AccordionGame.rowIndex, at: 0))
    #expect(game.canPickUp(pile: AccordionGame.rowIndex, at: row.count - 1))
    let stockTop = game.state.piles[AccordionGame.talonIndex].cards.count - 1
    #expect(!game.canPickUp(pile: AccordionGame.talonIndex, at: stockTop))
}

@Test func golfLiftsColumnTopsOnly() {
    let golf = GolfGame(dealNumber: 1)
    #expect(!golf.canPickUp(pile: 1, at: 0))
    let column = golf.layout.tableau[0]
    let top = golf.state.piles[column].cards.count - 1
    #expect(top > 0)
    #expect(golf.canPickUp(pile: column, at: top))
    #expect(!golf.canPickUp(pile: column, at: 0))
}

@Test func queenOfItalyLiftsAFoundationCardAndTerraceDoesNot() {
    var italy = TerraceGame(kind: .queenOfItaly, dealNumber: 1)
    let foundation = italy.layout.foundations[0]
    let suit = italy.state.piles[foundation].suit ?? .spades
    italy.state.piles[foundation].cards = [Card(id: 77, suit: suit, rank: .ace, faceUp: true)]
    #expect(italy.canPickUp(pile: foundation, at: 0))
    let reserveTop = italy.state.piles[TerraceGame.reserveIndex].cards.count - 1
    #expect(italy.canPickUp(pile: TerraceGame.reserveIndex, at: reserveTop))
    #expect(!italy.canPickUp(pile: TerraceGame.reserveIndex, at: 0))
    #expect(!italy.canPickUp(pile: TerraceGame.talonIndex, at: italy.state.piles[TerraceGame.talonIndex].cards.count - 1))

    var terrace = TerraceGame(kind: .terrace, dealNumber: 1)
    let locked = terrace.layout.foundations[0]
    let lockedSuit = terrace.state.piles[locked].suit ?? .hearts
    terrace.state.piles[locked].cards = [Card(id: 78, suit: lockedSuit, rank: .ace, faceUp: true)]
    #expect(!terrace.canPickUp(pile: locked, at: 0))
}
