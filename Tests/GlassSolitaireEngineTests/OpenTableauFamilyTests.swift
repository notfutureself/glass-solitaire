import Testing
@testable import GlassSolitaireEngine

private struct OpenShape {
    var variant: TableauVariant
    var columns: [Int]
    var foundationCards: Int = 0
    var reserves: Int = 0
    var group: TableauSpec.Group
    var empty: TableauSpec.EmptyPolicy
    var stock: TableauSpec.StockPlay = .none
    var rounds: Int = 1
    var leave: Bool = true
    var direction: TableauSpec.RankDirection = .down
    var maxCards: Int = 0
    var bury: Bool = false
    var foundation: TableauSpec.FoundationBuild = .suit
    var allFaceUp: Bool = true
}

private let fanPiles = Array(repeating: 3, count: 17) + [1]

private let openShapes: [OpenShape] = [
    OpenShape(variant: .fan, columns: fanPiles, group: .single, empty: .kings),
    OpenShape(variant: .ceilingFan, columns: fanPiles, group: .single, empty: .kings),
    OpenShape(variant: .scotchPatience, columns: fanPiles, group: .single, empty: .none, foundation: .alternateFromSuit),
    OpenShape(variant: .shamrocks, columns: fanPiles, group: .single, empty: .none, direction: .either, maxCards: 3),
    OpenShape(variant: .shamrocksII, columns: fanPiles, group: .single, empty: .none, direction: .either, maxCards: 3, bury: true),
    OpenShape(variant: .laBelleLucie, columns: fanPiles, group: .single, empty: .none, stock: .fanRedeal, rounds: 3),
    OpenShape(variant: .superFlowerGarden, columns: fanPiles, group: .single, empty: .none, stock: .fanRedeal, rounds: 3),
    OpenShape(variant: .trefoil, columns: Array(repeating: 3, count: 16), foundationCards: 4, group: .single, empty: .none, stock: .fanRedeal, rounds: 3),

    OpenShape(variant: .streetsAndAlleys, columns: [7, 7, 7, 7, 6, 6, 6, 6], group: .freeCell, empty: .any, leave: false),
    OpenShape(variant: .beleagueredCastle, columns: Array(repeating: 6, count: 8), foundationCards: 4, group: .freeCell, empty: .any, leave: false),
    OpenShape(variant: .fortress, columns: [6, 6, 5, 5, 5, 5, 5, 5, 5, 5], group: .single, empty: .any, direction: .either),

    OpenShape(variant: .castlesInSpain, columns: Array(repeating: 4, count: 13), group: .freeCell, empty: .any),
    OpenShape(variant: .goodMeasure, columns: Array(repeating: 5, count: 10), foundationCards: 2, group: .single, empty: .none, bury: true),
    OpenShape(variant: .spanishPatience, columns: Array(repeating: 4, count: 13), group: .single, empty: .none, bury: true, foundation: .alternateFromSuit),
    OpenShape(variant: .portugueseSolitaire, columns: Array(repeating: 4, count: 13), group: .single, empty: .kings),
    OpenShape(variant: .spanishPatienceII, columns: Array(repeating: 4, count: 13), group: .single, empty: .any),
    OpenShape(variant: .vineyard, columns: [6, 6, 5, 5, 5, 5, 5, 5, 5, 5], group: .single, empty: .any),
    OpenShape(variant: .cruel, columns: Array(repeating: 4, count: 12), foundationCards: 4, group: .single, empty: .none, stock: .cruelRedeal, rounds: -1),
    OpenShape(variant: .relaxedCruel, columns: Array(repeating: 4, count: 12), foundationCards: 4, group: .run, empty: .none, stock: .cruelRedeal, rounds: -1),
    OpenShape(variant: .martha, columns: Array(repeating: 4, count: 12), foundationCards: 4, group: .freeCell, empty: .any, allFaceUp: false),
    OpenShape(variant: .stewart, columns: Array(repeating: 4, count: 12), foundationCards: 4, group: .single, empty: .any, allFaceUp: false),
    OpenShape(variant: .bakersDozenTwo, columns: Array(repeating: 4, count: 26), group: .single, empty: .none, bury: true),

    OpenShape(variant: .flowerGarden, columns: Array(repeating: 6, count: 6), reserves: 16, group: .single, empty: .any),
    OpenShape(variant: .kingAlbert, columns: [1, 2, 3, 4, 5, 6, 7, 8, 9], reserves: 7, group: .single, empty: .any),
    OpenShape(variant: .raglan, columns: [1, 2, 3, 4, 5, 6, 7, 7, 7], foundationCards: 4, reserves: 6, group: .single, empty: .any),
    OpenShape(variant: .relaxedRaglan, columns: [1, 2, 3, 4, 5, 6, 7, 7, 7], foundationCards: 4, reserves: 6, group: .run, empty: .any),
    OpenShape(variant: .brigade, columns: Array(repeating: 5, count: 7), foundationCards: 4, reserves: 13, group: .single, empty: .any)
]

@Test func openTableauDealsMatchTheUpstreamShapes() {
    let fan = Array(repeating: 3, count: 17) + [1]
    #expect(fan.reduce(0, +) == 52)
    for shape in openShapes {
        let game = TableauGame(variant: shape.variant, dealNumber: 5)
        let spec = shape.variant.spec
        #expect(game.layout.tableau.map { game.state.piles[$0].cards.count } == shape.columns)
        #expect(game.layout.foundations.reduce(0) { $0 + game.state.piles[$1].cards.count } == shape.foundationCards)
        #expect(game.layout.reserves.map { game.state.piles[$0].cards.count } == Array(repeating: 1, count: shape.reserves))
        #expect(game.state.piles[game.layout.talon[0]].cards.isEmpty)
        #expect(game.state.allCards.count == spec.resolvedDecks * 52)
        #expect(Set(game.state.allCards.map(\.id)).count == spec.resolvedDecks * 52)
        let tableauUp = game.layout.tableau.allSatisfy { game.state.piles[$0].cards.allSatisfy { $0.faceUp } }
        #expect(tableauUp == shape.allFaceUp)
        #expect(spec.group == shape.group)
        #expect(spec.empty == shape.empty)
        #expect(spec.stock == shape.stock)
        #expect(spec.maxRounds == shape.rounds)
        #expect(spec.moveOffFoundation == shape.leave)
        #expect(spec.direction == shape.direction)
        #expect(spec.maxCards == shape.maxCards)
        #expect(spec.buryKings == shape.bury)
        #expect(spec.foundationBuild == shape.foundation)
        if shape.bury {
            #expect(game.layout.tableau.allSatisfy { kingsAreBuried(game.state.piles[$0].cards) })
        }
        if shape.foundationCards > 0 && shape.foundation == .suit {
            #expect(game.layout.foundations.allSatisfy { pile in
                game.state.piles[pile].cards.allSatisfy { $0.rank == .ace }
            })
        }
    }

    let martha = TableauGame(variant: .martha, dealNumber: 5)
    #expect(martha.state.piles[martha.layout.tableau[0]].cards.map(\.faceUp) == [false, true, false, true])
    let stewart = TableauGame(variant: .stewart, dealNumber: 5)
    #expect(stewart.state.piles[stewart.layout.tableau[3]].cards.map(\.faceUp) == [false, true, false, true])

    var kingAbove = false
    for number in 1...8 {
        let game = TableauGame(variant: .portugueseSolitaire, dealNumber: number)
        if game.layout.tableau.contains(where: { !kingsAreBuried(game.state.piles[$0].cards) }) {
            kingAbove = true
        }
    }
    #expect(kingAbove)

    let measured = TableauGame(variant: .goodMeasure, dealNumber: 2)
    let aces = measured.layout.foundations.flatMap { measured.state.piles[$0].cards }
    #expect(aces.count == 2)
    #expect(Set(aces.map(\.suit)).count == 2)
    #expect(aces.allSatisfy { $0.rank == .ace })
}

@Test func citadelFillsFoundationsWhileItDeals() {
    for variant in [TableauVariant.citadel, .exiledKings] {
        let game = TableauGame(variant: variant, dealNumber: 4)
        #expect(game.state.allCards.count == 52)
        #expect(game.state.piles[game.layout.talon[0]].cards.isEmpty)
        let faceUp = game.layout.tableau.allSatisfy { game.state.piles[$0].cards.allSatisfy { $0.faceUp } }
        #expect(faceUp)
        var housed = 0
        for pile in game.layout.foundations {
            let cards = game.state.piles[pile].cards
            housed += cards.count
            #expect(foundationRunsUp(cards))
        }
        #expect(housed >= 4)
        let tableau = game.layout.tableau.reduce(0) { $0 + game.state.piles[$1].cards.count }
        #expect(tableau + housed == 52)
    }

    let spec = TableauVariant.citadel.spec
    var (piles, map) = spec.makeLayout()
    for foundation in map.foundations {
        let suit = piles[foundation].suit!
        piles[foundation].cards = [Card(id: suit.rawValue + 1, suit: suit, rank: .ace, faceUp: true)]
    }
    var deck = [
        Card(id: 10, suit: .spades, rank: .king, faceUp: false),
        Card(id: 11, suit: .clubs, rank: .two, faceUp: false)
    ]
    TableauDealing.playCitadel(
        deck: &deck,
        piles: &piles,
        tableau: map.tableau,
        foundations: map.foundations,
        base: .ace,
        wrap: false
    )
    let clubs = map.foundations.first { piles[$0].suit == .clubs }!
    #expect(piles[clubs].cards.map(\.rank) == [.ace, .two])
    #expect(piles[map.tableau[0]].cards.isEmpty)
    #expect(piles[map.tableau[1]].cards.map(\.rank) == [.king])
}

@Test func fanBuildsAndShamrocksCapThePiles() {
    var fan = TableauGame(variant: .fan, dealNumber: 1)
    let fanMap = fan.layout
    fan.state.piles[fanMap.tableau[0]].cards = []
    fan.state.piles[fanMap.tableau[1]].cards = [openCard(1, .hearts, .queen)]
    let queen = fan.apply(openMove(from: fanMap.tableau[1], to: fanMap.tableau[0], count: 1))
    #expect(!queen)
    fan.state.piles[fanMap.tableau[1]].cards = [openCard(2, .spades, .king)]
    let king = fan.apply(openMove(from: fanMap.tableau[1], to: fanMap.tableau[0], count: 1))
    #expect(king)
    fan.state.piles[fanMap.tableau[2]].cards = [openCard(3, .spades, .ten)]
    fan.state.piles[fanMap.tableau[3]].cards = [openCard(4, .spades, .nine)]
    let suited = fan.apply(openMove(from: fanMap.tableau[3], to: fanMap.tableau[2], count: 1))
    #expect(suited)
    fan.state.piles[fanMap.tableau[4]].cards = [openCard(5, .hearts, .nine)]
    let offSuit = fan.apply(openMove(from: fanMap.tableau[4], to: fanMap.tableau[2], count: 1))
    #expect(!offSuit)
    fan.state.piles[fanMap.tableau[5]].cards = [openCard(6, .clubs, .eight), openCard(7, .clubs, .seven)]
    fan.state.piles[fanMap.tableau[6]].cards = [openCard(8, .clubs, .nine)]
    let pair = fan.apply(openMove(from: fanMap.tableau[5], to: fanMap.tableau[6], count: 2))
    #expect(!pair)

    var ceiling = TableauGame(variant: .ceilingFan, dealNumber: 1)
    ceiling.state.piles[ceiling.layout.tableau[0]].cards = [openCard(9, .spades, .ten)]
    ceiling.state.piles[ceiling.layout.tableau[1]].cards = [openCard(10, .hearts, .nine)]
    let alternate = ceiling.apply(openMove(from: ceiling.layout.tableau[1], to: ceiling.layout.tableau[0], count: 1))
    #expect(alternate)

    var scotch = TableauGame(variant: .scotchPatience, dealNumber: 1)
    scotch.state.piles[scotch.layout.tableau[0]].cards = []
    scotch.state.piles[scotch.layout.tableau[1]].cards = [openCard(11, .hearts, .king)]
    let blocked = scotch.apply(openMove(from: scotch.layout.tableau[1], to: scotch.layout.tableau[0], count: 1))
    #expect(!blocked)
    let hearts = scotch.layout.foundations.first { scotch.state.piles[$0].suit == .hearts }!
    scotch.state.piles[hearts].cards = [openCard(12, .hearts, .ace)]
    scotch.state.piles[scotch.layout.tableau[2]].cards = [openCard(14, .diamonds, .two)]
    let sameColor = scotch.apply(openMove(from: scotch.layout.tableau[2], to: hearts, count: 1))
    #expect(!sameColor)
    scotch.state.piles[scotch.layout.tableau[3]].cards = [openCard(13, .clubs, .two)]
    let opposite = scotch.apply(openMove(from: scotch.layout.tableau[3], to: hearts, count: 1))
    #expect(opposite)

    var shamrocks = TableauGame(variant: .shamrocks, dealNumber: 1)
    let shamMap = shamrocks.layout
    shamrocks.state.piles[shamMap.tableau[0]].cards = [openCard(20, .hearts, .four), openCard(21, .clubs, .five), openCard(22, .diamonds, .six)]
    shamrocks.state.piles[shamMap.tableau[1]].cards = [openCard(23, .spades, .seven)]
    let capped = shamrocks.apply(openMove(from: shamMap.tableau[1], to: shamMap.tableau[0], count: 1))
    #expect(!capped)
    shamrocks.state.piles[shamMap.tableau[0]].cards = [openCard(20, .hearts, .four), openCard(21, .clubs, .six)]
    let builtUp = shamrocks.apply(openMove(from: shamMap.tableau[1], to: shamMap.tableau[0], count: 1))
    #expect(builtUp)
    shamrocks.state.piles[shamMap.tableau[0]].cards = [openCard(20, .hearts, .six)]
    shamrocks.state.piles[shamMap.tableau[2]].cards = [openCard(24, .hearts, .five)]
    let builtDown = shamrocks.apply(openMove(from: shamMap.tableau[2], to: shamMap.tableau[0], count: 1))
    #expect(builtDown)
    shamrocks.state.piles[shamMap.tableau[3]].cards = []
    shamrocks.state.piles[shamMap.tableau[4]].cards = [openCard(25, .clubs, .ace)]
    let refill = shamrocks.apply(openMove(from: shamMap.tableau[4], to: shamMap.tableau[3], count: 1))
    #expect(!refill)
    shamrocks.state.piles[shamMap.tableau[5]].cards = [openCard(26, .spades, .king)]
    shamrocks.state.piles[shamMap.tableau[6]].cards = [openCard(27, .hearts, .ace)]
    let wrapped = shamrocks.apply(openMove(from: shamMap.tableau[6], to: shamMap.tableau[5], count: 1))
    #expect(!wrapped)
}

@Test func castleSequencesAndRaglanReservesFollowTheRules() {
    var streets = TableauGame(variant: .streetsAndAlleys, dealNumber: 2)
    let streetMap = streets.layout
    streets.state.piles[streetMap.tableau[0]].cards = []
    streets.state.piles[streetMap.tableau[1]].cards = [openCard(1, .hearts, .ten), openCard(2, .clubs, .nine)]
    streets.state.piles[streetMap.tableau[2]].cards = [openCard(3, .spades, .jack)]
    let supermove = streets.apply(openMove(from: streetMap.tableau[1], to: streetMap.tableau[2], count: 2))
    #expect(supermove)
    streets.state.piles[streetMap.tableau[0]].cards = [openCard(4, .diamonds, .king)]
    streets.state.piles[streetMap.tableau[1]].cards = [openCard(1, .hearts, .ten), openCard(2, .clubs, .nine)]
    streets.state.piles[streetMap.tableau[2]].cards = [openCard(3, .spades, .jack)]
    let noRoom = streets.apply(openMove(from: streetMap.tableau[1], to: streetMap.tableau[2], count: 2))
    #expect(!noRoom)

    var spain = TableauGame(variant: .castlesInSpain, dealNumber: 2)
    spain.state.piles[spain.layout.tableau[0]].cards = []
    spain.state.piles[spain.layout.tableau[1]].cards = [openCard(5, .hearts, .queen), openCard(6, .clubs, .jack)]
    spain.state.piles[spain.layout.tableau[2]].cards = [openCard(7, .spades, .king)]
    let colorRun = spain.apply(openMove(from: spain.layout.tableau[1], to: spain.layout.tableau[2], count: 2))
    #expect(colorRun)
    spain.state.piles[spain.layout.tableau[0]].cards = []
    spain.state.piles[spain.layout.tableau[2]].cards = [openCard(7, .spades, .king)]
    spain.state.piles[spain.layout.tableau[3]].cards = [openCard(8, .diamonds, .queen), openCard(9, .hearts, .jack)]
    let sameColor = spain.apply(openMove(from: spain.layout.tableau[3], to: spain.layout.tableau[2], count: 2))
    #expect(!sameColor)

    var castle = TableauGame(variant: .beleagueredCastle, dealNumber: 2)
    let housed = castle.layout.foundations[0]
    castle.state.piles[castle.layout.tableau[0]].cards = []
    let locked = castle.apply(openMove(from: housed, to: castle.layout.tableau[0], count: 1))
    #expect(!locked)

    var fort = TableauGame(variant: .fortress, dealNumber: 2)
    let fortMap = fort.layout
    fort.state.piles[fortMap.tableau[0]].cards = [openCard(10, .spades, .five)]
    fort.state.piles[fortMap.tableau[1]].cards = [openCard(11, .spades, .six)]
    let upward = fort.apply(openMove(from: fortMap.tableau[1], to: fortMap.tableau[0], count: 1))
    #expect(upward)
    fort.state.piles[fortMap.tableau[0]].cards = [openCard(10, .spades, .five)]
    fort.state.piles[fortMap.tableau[2]].cards = [openCard(12, .spades, .four)]
    let downward = fort.apply(openMove(from: fortMap.tableau[2], to: fortMap.tableau[0], count: 1))
    #expect(downward)
    fort.state.piles[fortMap.tableau[3]].cards = [openCard(13, .hearts, .four)]
    let otherSuit = fort.apply(openMove(from: fortMap.tableau[3], to: fortMap.tableau[0], count: 1))
    #expect(!otherSuit)
    fort.state.piles[fortMap.tableau[4]].cards = [openCard(14, .clubs, .king)]
    fort.state.piles[fortMap.tableau[5]].cards = [openCard(15, .clubs, .ace)]
    let noWrap = fort.apply(openMove(from: fortMap.tableau[5], to: fortMap.tableau[4], count: 1))
    #expect(!noWrap)

    var martha = TableauGame(variant: .martha, dealNumber: 2)
    let marthaMap = martha.layout
    martha.state.piles[marthaMap.tableau[0]].cards = []
    martha.state.piles[marthaMap.tableau[1]].cards = []
    martha.state.piles[marthaMap.tableau[2]].cards = [openCard(16, .hearts, .queen), openCard(17, .spades, .jack)]
    martha.state.piles[marthaMap.tableau[3]].cards = [openCard(18, .clubs, .king)]
    let ontoKing = martha.apply(openMove(from: marthaMap.tableau[2], to: marthaMap.tableau[3], count: 2))
    #expect(ontoKing)
    martha.state.piles[marthaMap.tableau[2]].cards = [openCard(16, .hearts, .queen), openCard(17, .spades, .jack)]
    let ontoEmpty = martha.apply(openMove(from: marthaMap.tableau[2], to: marthaMap.tableau[0], count: 2))
    #expect(!ontoEmpty)
    martha.state.piles[marthaMap.tableau[4]].cards = [openCard(19, .diamonds, .king)]
    let oneKing = martha.apply(openMove(from: marthaMap.tableau[4], to: marthaMap.tableau[1], count: 1))
    #expect(oneKing)

    var exiled = TableauGame(variant: .exiledKings, dealNumber: 2)
    exiled.state.piles[exiled.layout.tableau[0]].cards = []
    exiled.state.piles[exiled.layout.tableau[1]].cards = [openCard(30, .hearts, .queen)]
    let queen = exiled.apply(openMove(from: exiled.layout.tableau[1], to: exiled.layout.tableau[0], count: 1))
    #expect(!queen)
    exiled.state.piles[exiled.layout.tableau[1]].cards = [openCard(31, .clubs, .nine), openCard(32, .hearts, .eight), openCard(33, .spades, .seven)]
    exiled.state.piles[exiled.layout.tableau[2]].cards = [openCard(34, .diamonds, .ten)]
    let rankRun = exiled.apply(openMove(from: exiled.layout.tableau[1], to: exiled.layout.tableau[2], count: 3))
    #expect(rankRun)

    var garden = TableauGame(variant: .flowerGarden, dealNumber: 2)
    garden.state.piles[garden.layout.reserves[0]].cards = [openCard(40, .hearts, .nine)]
    garden.state.piles[garden.layout.tableau[0]].cards = [openCard(41, .clubs, .ten)]
    let fromReserve = garden.apply(openMove(from: garden.layout.reserves[0], to: garden.layout.tableau[0], count: 1))
    #expect(fromReserve)
    garden.state.piles[garden.layout.tableau[1]].cards = [openCard(42, .spades, .eight)]
    let ontoReserve = garden.apply(openMove(from: garden.layout.tableau[1], to: garden.layout.reserves[1], count: 1))
    #expect(!ontoReserve)

    var raglan = TableauGame(variant: .raglan, dealNumber: 3)
    #expect(raglan.layout.foundations.allSatisfy { raglan.state.piles[$0].top?.rank == .ace })
    #expect(raglan.layout.reserves.count == 6)
    raglan.state.piles[raglan.layout.reserves[0]].cards = [openCard(50, .diamonds, .four)]
    raglan.state.piles[raglan.layout.tableau[0]].cards = [openCard(51, .spades, .five)]
    let reservePlay = raglan.apply(openMove(from: raglan.layout.reserves[0], to: raglan.layout.tableau[0], count: 1))
    #expect(reservePlay)

    var cruel = TableauGame(variant: .cruel, dealNumber: 2)
    cruel.state.piles[cruel.layout.tableau[0]].cards = [openCard(60, .hearts, .ten)]
    cruel.state.piles[cruel.layout.tableau[1]].cards = [openCard(61, .hearts, .nine), openCard(62, .hearts, .eight)]
    let oneOnly = cruel.apply(openMove(from: cruel.layout.tableau[1], to: cruel.layout.tableau[0], count: 2))
    #expect(!oneOnly)
    var relaxed = TableauGame(variant: .relaxedCruel, dealNumber: 2)
    relaxed.state.piles[relaxed.layout.tableau[0]].cards = [openCard(60, .hearts, .ten)]
    relaxed.state.piles[relaxed.layout.tableau[1]].cards = [openCard(61, .hearts, .nine), openCard(62, .hearts, .eight)]
    let suitedRun = relaxed.apply(openMove(from: relaxed.layout.tableau[1], to: relaxed.layout.tableau[0], count: 2))
    #expect(suitedRun)
}

@Test func fanAndCruelRedealsKeepTheDeckAndUndo() {
    var lucy = TableauGame(variant: .laBelleLucie, dealNumber: 4)
    let lucyCards = lucy.state.allCards.map(\.id).sorted()
    let before = lucy.state.checkpoint
    let first = lucy.apply(Move(action: .stockDeal, label: "redeal"))
    #expect(first)
    #expect(lucy.state.round == 2)
    #expect(lucy.layout.tableau.prefix(17).allSatisfy { lucy.state.piles[$0].cards.count == 3 })
    #expect(lucy.state.piles[lucy.layout.tableau[17]].cards.count == 1)
    let lucyFaceUp = lucy.layout.tableau.allSatisfy { lucy.state.piles[$0].cards.allSatisfy { $0.faceUp } }
    #expect(lucyFaceUp)
    #expect(lucy.state.allCards.map(\.id).sorted() == lucyCards)
    var twin = TableauGame(variant: .laBelleLucie, dealNumber: 4)
    _ = twin.apply(Move(action: .stockDeal, label: "redeal"))
    #expect(twin.state.checkpoint == lucy.state.checkpoint)
    let second = lucy.apply(Move(action: .stockDeal, label: "redeal"))
    #expect(second)
    #expect(lucy.state.round == 3)
    #expect(!lucy.canDealStock())
    let undone = lucy.undo()
    #expect(undone)
    let undoneAgain = lucy.undo()
    #expect(undoneAgain)
    #expect(lucy.state.checkpoint == before)

    var trefoil = TableauGame(variant: .trefoil, dealNumber: 4)
    let trefoilAces = trefoil.layout.foundations.flatMap { trefoil.state.piles[$0].cards.map(\.id) }
    let redealt = trefoil.apply(Move(action: .stockDeal, label: "redeal"))
    #expect(redealt)
    #expect(trefoil.layout.tableau.allSatisfy { trefoil.state.piles[$0].cards.count == 3 })
    #expect(trefoil.layout.foundations.flatMap { trefoil.state.piles[$0].cards.map(\.id) } == trefoilAces)

    var cruel = TableauGame(variant: .cruel, dealNumber: 6)
    let foundationIDs = cruel.layout.foundations.flatMap { cruel.state.piles[$0].cards.map(\.id) }
    let cruelBefore = cruel.state.checkpoint
    var pool: [Card] = []
    for column in cruel.layout.tableau {
        pool.append(contentsOf: cruel.state.piles[column].cards)
        cruel.state.piles[column].cards = []
    }
    let sample = Array(pool.prefix(6))
    cruel.state.piles[cruel.layout.tableau[0]].cards = [sample[0], sample[1]]
    cruel.state.piles[cruel.layout.tableau[1]].cards = [sample[2], sample[3], sample[4], sample[5]]
    let packed = cruel.apply(Move(action: .stockDeal, label: "redeal"))
    #expect(packed)
    #expect(cruel.state.piles[cruel.layout.tableau[0]].cards.map(\.id) == [sample[4].id, sample[5].id, sample[0].id, sample[1].id])
    #expect(cruel.state.piles[cruel.layout.tableau[1]].cards.map(\.id) == [sample[2].id, sample[3].id])
    #expect(cruel.layout.foundations.flatMap { cruel.state.piles[$0].cards.map(\.id) } == foundationIDs)
    let restored = cruel.undo()
    #expect(restored)
    #expect(cruel.state.piles[cruel.layout.tableau[0]].cards.map(\.id) == [sample[0].id, sample[1].id])

    var fresh = TableauGame(variant: .cruel, dealNumber: 6)
    #expect(fresh.state.checkpoint == cruelBefore)
    for _ in 0..<4 {
        #expect(fresh.canDealStock())
        let dealtAgain = fresh.apply(Move(action: .stockDeal, label: "redeal"))
        #expect(dealtAgain)
    }
    #expect(fresh.state.round == 5)
    #expect(fresh.canDealStock())
    #expect(fresh.state.allCards.count == 52)
}

private func kingsAreBuried(_ cards: [Card]) -> Bool {
    var passedKing = false
    for card in cards {
        if card.rank == .king {
            if passedKing { return false }
        } else {
            passedKing = true
        }
    }
    return true
}

private func foundationRunsUp(_ cards: [Card]) -> Bool {
    guard let first = cards.first, first.rank == .ace else { return false }
    var previous = first
    for card in cards.dropFirst() {
        guard card.suit == previous.suit, previous.rank.successor(wrap: false) == card.rank else { return false }
        previous = card
    }
    return true
}

private func openCard(_ id: Int, _ suit: Suit, _ rank: Rank) -> Card {
    Card(id: id, suit: suit, rank: rank, faceUp: true)
}

private func openMove(from: Int, to: Int, count: Int) -> Move {
    Move(action: .transfer(from: from, to: to, count: count), label: "move")
}
