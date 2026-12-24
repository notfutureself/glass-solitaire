import Testing
@testable import GlassSolitaireEngine

@Test func canfieldDealsFollowTheReserveAndTheBase() {
    let storehouse = TableauGame(variant: .storehouse, dealNumber: 4)
    #expect(storehouse.state.baseRank == .two)
    #expect(storehouse.layout.foundations.map { storehouse.state.piles[$0].cards.map(\.rank) } == Array(repeating: [.two], count: 4))
    #expect(storehouse.layout.reserves.map { storehouse.state.piles[$0].cards.count } == [13])
    #expect(storehouse.state.piles[storehouse.layout.reserves[0]].cards.dropLast().allSatisfy { !$0.faceUp })
    #expect(storehouse.state.piles[storehouse.layout.waste[0]].cards.count == 1)
    #expect(storehouse.layout.tableau.allSatisfy { storehouse.state.piles[$0].cards.count == 1 })
    #expect(storehouse.state.allCards.count == 52)

    let superior = TableauGame(variant: .superiorCanfield, dealNumber: 2)
    let reserve = superior.state.piles[superior.layout.reserves[0]].cards
    #expect(reserve.count == 13)
    #expect(reserve.allSatisfy { $0.faceUp })
    #expect(!superior.variant.spec.autoFillReserve)

    let chameleon = TableauGame(variant: .chameleon, dealNumber: 3)
    #expect(chameleon.layout.tableau.count == 3)
    #expect(chameleon.state.piles[chameleon.layout.reserves[0]].cards.count == 12)
    #expect(chameleon.state.maxRounds == 1)

    let toad = TableauGame(variant: .americanToad, dealNumber: 5)
    #expect(toad.state.allCards.count == 104)
    #expect(toad.layout.tableau.count == 8)
    #expect(toad.layout.foundations.count == 8)
    #expect(toad.state.piles[toad.layout.reserves[0]].cards.count == 20)
    #expect(toad.state.piles[toad.layout.reserves[0]].cards.allSatisfy { $0.faceUp })

    let acme = TableauGame(variant: .acme, dealNumber: 6)
    #expect(acme.state.baseRank == .ace)
    #expect(acme.layout.foundations.allSatisfy { acme.state.piles[$0].cards.map(\.rank) == [.ace] })
    #expect(!acme.variant.spec.wrap)
    #expect(acme.variant.spec.group == .single)

    let demon = TableauGame(variant: .demon, dealNumber: 7)
    #expect(demon.state.allCards.count == 104)
    #expect(demon.state.piles[demon.layout.reserves[0]].cards.count == 40)
    #expect(demon.variant.spec.group == .run)
    #expect(demon.state.piles[demon.layout.waste[0]].cards.count == 3)

    let rainfall = TableauGame(variant: .rainfall, dealNumber: 1)
    #expect(rainfall.state.piles[rainfall.layout.waste[0]].cards.count == 1)
    #expect(rainfall.state.maxRounds == 3)

    let doubled = TableauGame(variant: .doubleCanfield, dealNumber: 8)
    #expect(doubled.layout.tableau.count == 5)
    #expect(doubled.state.allCards.count == 104)

    let varied = TableauGame(variant: .variegatedCanfield, dealNumber: 9)
    #expect(varied.layout.foundations.allSatisfy { varied.state.piles[$0].cards.first?.rank == .ace })
    #expect(varied.state.piles[varied.layout.reserves[0]].cards.allSatisfy { $0.faceUp })
    #expect(!varied.variant.spec.wrap)
}

@Test func canfieldSequencesRespectTheWholePileRule() {
    var rainbow = TableauGame(variant: .rainbow, dealNumber: 2)
    let columns = rainbow.layout.tableau
    rainbow.state.piles[columns[0]].cards = [
        Card(id: 1, suit: .spades, rank: .king, faceUp: true),
        Card(id: 2, suit: .hearts, rank: .queen, faceUp: true),
        Card(id: 3, suit: .clubs, rank: .jack, faceUp: true)
    ]
    rainbow.state.piles[columns[1]].cards = [Card(id: 4, suit: .diamonds, rank: .ace, faceUp: true)]
    let partial = rainbow.apply(Move(action: .transfer(from: columns[0], to: columns[1], count: 2), label: "partial"))
    #expect(!partial)
    let whole = rainbow.apply(Move(action: .transfer(from: columns[0], to: columns[1], count: 3), label: "whole"))
    #expect(whole)

    var demon = TableauGame(variant: .demon, dealNumber: 2)
    let demonColumns = demon.layout.tableau
    demon.state.piles[demonColumns[0]].cards = [
        Card(id: 11, suit: .spades, rank: .king, faceUp: true),
        Card(id: 12, suit: .hearts, rank: .queen, faceUp: true),
        Card(id: 13, suit: .clubs, rank: .jack, faceUp: true)
    ]
    demon.state.piles[demonColumns[1]].cards = [Card(id: 14, suit: .clubs, rank: .king, faceUp: true)]
    let sequence = demon.apply(Move(action: .transfer(from: demonColumns[0], to: demonColumns[1], count: 2), label: "pair"))
    #expect(sequence)

    var superior = TableauGame(variant: .superiorCanfield, dealNumber: 2)
    let empty = superior.layout.tableau[0]
    superior.state.piles[empty].cards = []
    let reserve = superior.layout.reserves[0]
    #expect(!superior.state.piles[reserve].cards.isEmpty)
    #expect(superior.state.piles[empty].cards.isEmpty)
    superior.state.piles[superior.layout.tableau[1]].cards = [Card(id: 21, suit: .hearts, rank: .five, faceUp: true)]
    let filled = superior.apply(Move(
        action: .transfer(from: superior.layout.waste[0], to: empty, count: 1),
        label: "empty"
    ))
    #expect(filled)
    #expect(superior.state.piles[empty].cards.count == 1)
}

@Test func pairingDealsAndRemovalsFollowTheSums() {
    let relaxed = PyramidGame(clearance: .pyramidOnly, dealNumber: 3)
    #expect(relaxed.state.allCards.count == 52)
    var won = relaxed
    for pile in won.layout.special {
        won.state.piles[pile].cards = []
    }
    #expect(won.isWonState())
    #expect(won.state.piles[PyramidGame.talonIndex].cards.isEmpty == false || won.state.piles[PyramidGame.wasteIndex].cards.isEmpty == false)

    let giza = GizaGame(dealNumber: 4)
    #expect(giza.layout.special.count == 28)
    #expect(giza.layout.reserves.map { giza.state.piles[$0].cards.count } == Array(repeating: 3, count: 8))
    #expect(giza.state.piles[PyramidGame.talonIndex].cards.isEmpty)
    #expect(!giza.presentsStock)
    #expect(giza.state.allCards.count == 52)

    let apophis = ApophisGame(dealNumber: 5)
    #expect(apophis.layout.reserves.allSatisfy { apophis.state.piles[$0].cards.count == 1 })
    #expect(apophis.state.piles[PyramidGame.talonIndex].cards.count == 21)
    #expect(apophis.state.allCards.count == 52)
    var redealt = apophis
    redealt.state.piles[PyramidGame.talonIndex].cards = []
    let before = redealt.state.allCards.map(\.id).sorted()
    let turned = redealt.apply(Move(action: .stockDeal, label: "Turn the waste"))
    #expect(turned)
    #expect(redealt.state.round == 2)
    #expect(redealt.layout.reserves.allSatisfy { redealt.state.piles[$0].cards.count == 1 })
    #expect(redealt.state.allCards.map(\.id).sorted() == before)

    let elevens = SumReserveGame(kind: .elevens, dealNumber: 2)
    #expect(elevens.layout.tableau.count == 9)
    #expect(elevens.state.piles[0].cards.count == 43)
    var pairing = elevens
    let rows = pairing.layout.tableau
    pairing.state.piles[rows[0]].cards = [Card(id: 1, suit: .hearts, rank: .ace, faceUp: true)]
    pairing.state.piles[rows[1]].cards = [Card(id: 2, suit: .spades, rank: .ten, faceUp: true)]
    let paired = pairing.apply(Move(action: .pairRemove(first: rows[0], second: rows[1]), label: "pair"))
    #expect(paired)
    #expect(pairing.state.piles[rows[0]].cards.count == 1)
    #expect(pairing.state.piles[1].cards.count == 2)

    pairing.state.piles[rows[2]].cards = [Card(id: 3, suit: .clubs, rank: .jack, faceUp: true)]
    pairing.state.piles[rows[3]].cards = [Card(id: 4, suit: .diamonds, rank: .queen, faceUp: true)]
    pairing.state.piles[rows[4]].cards = [Card(id: 5, suit: .hearts, rank: .king, faceUp: true)]
    let jackSlot = pairing.layout.reserves.first { pairing.state.piles[$0].cards.isEmpty }!
    let jack = pairing.apply(Move(action: .transfer(from: rows[2], to: jackSlot, count: 1), label: "jack"))
    let queenSlot = pairing.layout.reserves.first { pairing.state.piles[$0].cards.isEmpty }!
    let queen = pairing.apply(Move(action: .transfer(from: rows[3], to: queenSlot, count: 1), label: "queen"))
    let kingSlot = pairing.layout.reserves.first { pairing.state.piles[$0].cards.isEmpty }!
    let king = pairing.apply(Move(action: .transfer(from: rows[4], to: kingSlot, count: 1), label: "king"))
    #expect(jack)
    #expect(queen)
    #expect(king)
    #expect(pairing.layout.reserves.allSatisfy { pairing.state.piles[$0].cards.isEmpty })

    let tens = SumReserveGame(kind: .tens, dealNumber: 3)
    #expect(tens.layout.tableau.count == 13)
    #expect(tens.layout.reserves.count == 4)
    var tensPlay = tens
    let tensRows = tensPlay.layout.tableau
    tensPlay.state.piles[tensRows[0]].cards = [Card(id: 8, suit: .clubs, rank: .five, faceUp: true)]
    tensPlay.state.piles[tensRows[1]].cards = [Card(id: 9, suit: .hearts, rank: .five, faceUp: true)]
    tensPlay.state.piles[tensPlay.layout.reserves[0]].cards = [Card(id: 30, suit: .spades, rank: .ten, faceUp: true)]
    let summed = tensPlay.apply(Move(action: .pairRemove(first: tensRows[0], second: tensRows[1]), label: "tens"))
    #expect(summed)
    #expect(tensPlay.state.piles[tensRows[0]].cards.isEmpty)

    let fourteen = FourteenGame(dealNumber: 6)
    #expect(fourteen.layout.tableau.map { fourteen.state.piles[$0].cards.count } == [5, 5, 5, 5, 4, 4, 4, 4, 4, 4, 4, 4])
    var fourteenPlay = fourteen
    fourteenPlay.state.piles[1].cards = [Card(id: 40, suit: .spades, rank: .king, faceUp: true)]
    fourteenPlay.state.piles[2].cards = [Card(id: 41, suit: .hearts, rank: .ace, faceUp: true)]
    let kings = fourteenPlay.apply(Move(action: .pairRemove(first: 1, second: 2), label: "fourteen"))
    #expect(kings)
    #expect(fourteenPlay.state.piles[0].cards.count == 2)

    let monte = MonteCarloGame(dealNumber: 4)
    #expect(monte.layout.tableau.allSatisfy { monte.state.piles[$0].cards.count == 2 })
    #expect(monte.state.piles[0].cards.count == 2)
    var montePlay = monte
    montePlay.state.piles[2].cards = [Card(id: 50, suit: .clubs, rank: .seven, faceUp: true)]
    montePlay.state.piles[3].cards = [Card(id: 51, suit: .hearts, rank: .seven, faceUp: true)]
    montePlay.state.piles[8].cards = [Card(id: 52, suit: .spades, rank: .seven, faceUp: true)]
    let touching = montePlay.apply(Move(action: .pairRemove(first: 2, second: 3), label: "touch"))
    #expect(touching)
    montePlay.state.piles[4].cards = [Card(id: 53, suit: .diamonds, rank: .nine, faceUp: true)]
    montePlay.state.piles[11].cards = [Card(id: 54, suit: .clubs, rank: .nine, faceUp: true)]
    let distant = montePlay.apply(Move(action: .pairRemove(first: 4, second: 11), label: "far"))
    #expect(!distant)
}

@Test func golfBlackHoleAndAccordionVariantsFollowTheirBuilds() {
    var relaxed = GolfGame(kind: .relaxed, dealNumber: 2)
    let column = relaxed.layout.tableau[0]
    relaxed.state.piles[1].cards = [Card(id: 1, suit: .hearts, rank: .king, faceUp: true)]
    relaxed.state.piles[column].cards = [Card(id: 2, suit: .clubs, rank: .ace, faceUp: true)]
    let wrapped = relaxed.apply(Move(action: .transfer(from: column, to: 1, count: 1), label: "wrap"))
    #expect(wrapped)

    var dead = GolfGame(kind: .deadKing, dealNumber: 2)
    dead.state.piles[1].cards = [Card(id: 3, suit: .spades, rank: .queen, faceUp: true)]
    dead.state.piles[dead.layout.tableau[0]].cards = [Card(id: 4, suit: .hearts, rank: .king, faceUp: true)]
    let king = dead.apply(Move(action: .transfer(from: dead.layout.tableau[0], to: 1, count: 1), label: "king"))
    #expect(!king)

    let doubled = GolfGame(kind: .double, dealNumber: 3)
    #expect(doubled.layout.tableau.count == 9)
    #expect(doubled.layout.tableau.allSatisfy { doubled.state.piles[$0].cards.count == 7 })
    #expect(doubled.state.allCards.count == 104)

    let open = TriPeaksGame(open: true, dealNumber: 4)
    #expect(open.layout.special.allSatisfy { open.state.piles[$0].top?.faceUp == true })

    let hole = RankLineGame(kind: .blackHole, dealNumber: 5)
    #expect(hole.state.piles[0].cards.map(\.rank) == [.ace])
    #expect(hole.state.piles[0].cards.map(\.suit) == [.diamonds])
    #expect(hole.layout.tableau.allSatisfy { hole.state.piles[$0].cards.count == 3 })
    var holePlay = hole
    holePlay.state.piles[1].cards = [Card(id: 70, suit: .clubs, rank: .three, faceUp: true)]
    let skip = holePlay.apply(Move(action: .transfer(from: 1, to: 0, count: 1), label: "skip"))
    #expect(!skip)
    holePlay.state.piles[1].cards = [Card(id: 71, suit: .clubs, rank: .king, faceUp: true)]
    let around = holePlay.apply(Move(action: .transfer(from: 1, to: 0, count: 1), label: "around"))
    #expect(around)

    let row = RankLineGame(kind: .allInARow, dealNumber: 6)
    #expect(row.state.piles[0].cards.isEmpty)
    #expect(row.layout.tableau.allSatisfy { row.state.piles[$0].cards.count == 4 })
    var rowPlay = row
    rowPlay.state.piles[1].cards = [Card(id: 80, suit: .hearts, rank: .nine, faceUp: true)]
    let any = rowPlay.apply(Move(action: .transfer(from: 1, to: 0, count: 1), label: "any"))
    #expect(any)

    let marriage = RoyalMarriageGame(dealNumber: 8)
    #expect(marriage.state.piles[2].top?.suit == .hearts)
    #expect(marriage.state.piles[2].top?.rank == .queen)
    #expect(marriage.state.piles[0].cards.first?.rank == .king)
    #expect(marriage.state.piles[0].cards.first?.suit == .hearts)
    var marriagePlay = marriage
    for pile in marriagePlay.layout.tableau {
        marriagePlay.state.piles[pile].cards = []
    }
    marriagePlay.state.piles[2].cards = [Card(id: 90, suit: .spades, rank: .ace, faceUp: true)]
    marriagePlay.state.piles[3].cards = [Card(id: 91, suit: .hearts, rank: .five, faceUp: true)]
    marriagePlay.state.piles[4].cards = [Card(id: 92, suit: .clubs, rank: .ace, faceUp: true)]
    let caught = marriagePlay.apply(Move(action: .singleRemove(pile: 3), label: "caught"))
    #expect(caught)
    #expect(marriagePlay.state.piles[3].top?.id == 92)
    #expect(marriagePlay.state.piles[4].cards.isEmpty)

    var accordion = AccordionGame(style: .relaxed, dealNumber: 1)
    accordion.state.piles[AccordionGame.rowIndex].cards = [
        Card(id: 1, suit: .spades, rank: .ace, faceUp: true),
        Card(id: 2, suit: .hearts, rank: .two, faceUp: true),
        Card(id: 3, suit: .diamonds, rank: .three, faceUp: true),
        Card(id: 4, suit: .clubs, rank: .ace, faceUp: true)
    ]
    let rightward = accordion.apply(Move(action: .accordion(fromIndex: 0, toIndex: 3), label: "right"))
    #expect(rightward)
    #expect(accordion.state.piles[AccordionGame.rowIndex].cards.map(\.id) == [2, 3, 1])

    var skidoo = AccordionGame(style: .skidoo, dealNumber: 1)
    skidoo.state.piles[AccordionGame.rowIndex].cards = [
        Card(id: 1, suit: .spades, rank: .ace, faceUp: true),
        Card(id: 2, suit: .hearts, rank: .two, faceUp: true),
        Card(id: 3, suit: .diamonds, rank: .ace, faceUp: true),
        Card(id: 4, suit: .clubs, rank: .ace, faceUp: true)
    ]
    let tooShort = skidoo.apply(Move(action: .accordion(fromIndex: 3, toIndex: 2), label: "one"))
    #expect(!tooShort)
    let twoAway = skidoo.apply(Move(action: .accordion(fromIndex: 2, toIndex: 0), label: "two"))
    #expect(twoAway)

    let twin = AccordionGame(style: .twoDecks, dealNumber: 2)
    #expect(twin.state.allCards.count == 104)
    #expect(twin.state.piles[AccordionGame.rowIndex].cards.count == 3)
    #expect(twin.state.piles[AccordionGame.talonIndex].cards.count == 101)
}
