import Testing
@testable import GlassSolitaireEngine

@Test func grandfathersClockDealsTheHoursAndBuildsDown() {
    let game = GrandfathersClockGame(dealNumber: 2)
    #expect(game.state.allCards.count == 52)
    #expect(Set(game.state.allCards.map(\.id)).count == 52)
    #expect(game.layout.tableau.count == 8)
    #expect(game.layout.foundations.count == 12)
    #expect(game.layout.tableau.allSatisfy { game.state.piles[$0].cards.count == 5 })
    #expect(game.layout.isConsistent(pileCount: game.state.piles.count))
    let suits: [Suit] = [.spades, .hearts, .clubs, .diamonds]
    for index in 0..<12 {
        let card = game.state.piles[8 + index].cards[0]
        #expect(card.faceUp)
        #expect(card.suit == suits[index % 4])
        #expect(card.rank == Rank(rawValue: index + 2))
    }

    var play = game
    let source = play.layout.tableau[0]
    let destination = play.layout.tableau[1]
    var sourceCards = play.state.piles[source].cards
    let sourceID = sourceCards[sourceCards.count - 1].id
    sourceCards[sourceCards.count - 1] = Card(id: sourceID, suit: .hearts, rank: .king, faceUp: true)
    play.state.piles[source].cards = sourceCards
    var landing = play.state.piles[destination].cards
    let landingID = landing[landing.count - 1].id
    landing[landing.count - 1] = Card(id: landingID, suit: .clubs, rank: .ace, faceUp: true)
    play.state.piles[destination].cards = landing
    let rejected = play.apply(Move(action: .transfer(from: source, to: destination, count: 1), label: "wrap"))
    #expect(!rejected)

    sourceCards[sourceCards.count - 1] = Card(id: sourceID, suit: .hearts, rank: .ace, faceUp: true)
    play.state.piles[source].cards = sourceCards
    landing[landing.count - 1] = Card(id: landingID, suit: .clubs, rank: .two, faceUp: true)
    play.state.piles[destination].cards = landing
    let played = play.apply(Move(action: .transfer(from: source, to: destination, count: 1), label: "down"))
    #expect(played)
    #expect(play.state.piles[destination].top?.rank == .ace)
    let undone = play.undo()
    #expect(undone)
    #expect(play.state.piles[source].top?.rank == .ace)
}

@Test func clockFollowsTheRankAndRelaxedClockTurnsOneCoveredCard() {
    let clock = ClockPatienceGame(kind: .classic, dealNumber: 1)
    #expect(clock.state.allCards.count == 52)
    #expect(clock.state.piles.count == 13)
    #expect(clock.state.piles.allSatisfy { $0.cards.count == 4 })
    #expect(clock.state.piles[12].top?.faceUp == true)
    #expect(clock.state.piles.prefix(12).allSatisfy { $0.top?.faceUp == false })
    #expect(clock.state.sequence == 0)
    #expect(clock.layout.isConsistent(pileCount: clock.state.piles.count))

    var play = clock
    let lead = play.state.piles[12].top!
    let destination = lead.rank.rawValue - 1
    let followed = play.apply(Move(action: .transfer(from: 12, to: destination, count: 1), label: "follow"))
    #expect(followed)
    #expect(play.state.piles[destination].cards.first?.id == lead.id)
    #expect(play.state.piles[destination].top?.faceUp == true)
    #expect(play.state.allCards.count == 52)
    let undone = play.undo()
    #expect(undone)
    #expect(play.state.piles[12].top?.id == lead.id)

    let relaxed = ClockPatienceGame(kind: .relaxed, dealNumber: 4)
    #expect(relaxed.state.sequence == 1)
    var stuck = relaxed
    stuck.state.round = -1
    for pile in 0..<13 {
        for index in stuck.state.piles[pile].cards.indices {
            stuck.state.piles[pile].cards[index].faceUp = true
        }
    }
    let center = stuck.state.piles[12].cards
    let centerTop = center.count - 1
    stuck.state.piles[12].cards[centerTop] = Card(
        id: center[centerTop].id,
        suit: center[centerTop].suit,
        rank: .king,
        faceUp: true
    )
    let hidden = stuck.state.piles[3].cards.count - 1
    let hiddenCard = stuck.state.piles[3].cards[hidden]
    stuck.state.piles[3].cards[hidden].faceUp = false
    let extra = stuck.proposedMoves().first { move in
        if case .transfer(let from, _, _) = move.action { return from == 3 }
        return false
    }
    #expect(extra != nil)
    if let extra {
        let turned = stuck.apply(extra)
        #expect(turned)
        #expect(stuck.state.sequence == 0)
        let home = hiddenCard.rank.rawValue - 1
        #expect(stuck.state.piles[home].cards.first?.id == hiddenCard.id)
        #expect(stuck.state.piles[home].cards.first?.faceUp == true)
    }

    var classic = clock
    classic.state.round = -1
    classic.state.sequence = 0
    #expect(classic.proposedMoves().isEmpty)
}

@Test func sultanPlacesTheKingsAndRefusesTheCenter() {
    let sultan = SultanGame(kind: .sultan, dealNumber: 2)
    #expect(sultan.state.allCards.count == 104)
    #expect(Set(sultan.state.allCards.map(\.id)).count == 104)
    #expect(sultan.layout.foundations.count == 9)
    #expect(sultan.layout.reserves.count == 6)
    #expect(sultan.layout.isConsistent(pileCount: sultan.state.piles.count))
    #expect(sultan.state.piles[2].top?.rank == .king && sultan.state.piles[2].top?.suit == .clubs)
    #expect(sultan.state.piles[3].top?.rank == .king && sultan.state.piles[3].top?.suit == .clubs)
    #expect(sultan.state.piles[2].top?.copy != sultan.state.piles[3].top?.copy)
    #expect(sultan.state.piles[6].top?.rank == .king && sultan.state.piles[6].top?.suit == .hearts)
    #expect(sultan.state.piles[7].top?.rank == .king && sultan.state.piles[7].top?.suit == .hearts)
    #expect(sultan.state.piles[10].top?.rank == .ace)
    #expect(sultan.state.piles[10].top?.suit == .hearts)
    #expect(sultan.state.piles[10].top?.copy == 0)
    let plus = SultanGame(kind: .plus, dealNumber: 2)
    #expect(plus.layout.reserves.count == 8)
    #expect(plus.state.allCards.count == 104)

    var play = sultan
    let reserve = play.layout.reserves[0]
    let parked = play.state.piles[reserve].cards[0]
    play.state.piles[reserve].cards = [Card(id: parked.id, suit: .hearts, rank: .ace, copy: parked.copy, faceUp: true)]
    let blocked = play.apply(Move(action: .transfer(from: reserve, to: 6, count: 1), label: "sultan"))
    #expect(!blocked)
    let built = play.apply(Move(action: .transfer(from: reserve, to: 7, count: 1), label: "ace"))
    #expect(built)
    #expect(play.state.piles[7].cards.count == 2)
    #expect(play.state.piles[7].top?.rank == .ace)
}

@Test func osmosisCopiesRanksFromThePreviousFoundation() {
    let osmium = OsmosisGame(kind: .osmium, dealNumber: 5)
    #expect(osmium.state.allCards.count == 52)
    #expect(osmium.layout.foundations.filter { !osmium.state.piles[$0].cards.isEmpty }.count == 1)
    #expect(osmium.state.piles[1].cards.count == 1)
    #expect(osmium.layout.isConsistent(pileCount: osmium.state.piles.count))
    for row in osmium.layout.tableau {
        let cards = osmium.state.piles[row].cards
        #expect(cards.count == 4)
        #expect(cards.prefix(3).allSatisfy { !$0.faceUp })
        #expect(cards.last?.faceUp == true)
    }
    let open = OsmosisGame(kind: .osmiumII, dealNumber: 5)
    #expect(open.layout.tableau.allSatisfy { pile in
        open.state.piles[pile].cards.allSatisfy { $0.faceUp }
    })

    let osmosis = OsmosisGame(kind: .osmosis, dealNumber: 5)
    #expect(osmosis.state.piles[1].cards.count == 3)
    #expect(osmosis.state.piles[2].cards.count == 1)
    #expect(osmosis.layout.foundations.dropFirst().allSatisfy { osmosis.state.piles[$0].cards.isEmpty })
    for row in osmosis.layout.tableau {
        #expect(osmosis.state.piles[row].cards.prefix(3).allSatisfy { !$0.faceUp })
    }
    let peek = OsmosisGame(kind: .peek, dealNumber: 5)
    #expect(peek.state.piles[1].cards.count == 3)
    #expect(peek.layout.tableau.allSatisfy { pile in
        peek.state.piles[pile].cards.allSatisfy { $0.faceUp }
    })

    var depth = OsmosisGame(kind: .osmium, dealNumber: 1)
    depth.state.piles[2].cards = [Card(id: 1, suit: .clubs, rank: .ace, faceUp: true)]
    depth.state.piles[3].cards = []
    depth.state.piles[4].cards = []
    depth.state.piles[5].cards = []
    depth.state.piles[1].cards = [Card(id: 2, suit: .diamonds, rank: .two, faceUp: true)]
    let skipped = depth.apply(Move(action: .transfer(from: 1, to: 3, count: 1), label: "skip"))
    #expect(!skipped)
    depth.state.piles[1].cards = [Card(id: 2, suit: .diamonds, rank: .ace, faceUp: true)]
    let matched = depth.apply(Move(action: .transfer(from: 1, to: 3, count: 1), label: "match"))
    #expect(matched)
    #expect(depth.state.piles[3].top?.rank == .ace)
}

@Test func carpetStartsTheAcesAndBuildsTheNextRank() {
    let carpet = CarpetGame(dealNumber: 7)
    #expect(carpet.state.allCards.count == 52)
    #expect(Set(carpet.state.allCards.map(\.id)).count == 52)
    #expect(carpet.layout.tableau.count == 20)
    #expect(carpet.layout.tableau.allSatisfy { carpet.state.piles[$0].cards.count == 1 })
    #expect(carpet.state.piles[1].cards.count == 1)
    #expect(carpet.state.piles[0].cards.count == 27)
    #expect(carpet.canDealStock())
    #expect(carpet.layout.isConsistent(pileCount: carpet.state.piles.count))
    for (index, suit) in Suit.allCases.enumerated() {
        let top = carpet.state.piles[2 + index].top
        #expect(top?.rank == .ace)
        #expect(top?.suit == suit)
    }

    var play = carpet
    let cell = play.layout.tableau[0]
    let existing = play.state.piles[cell].cards[0]
    let hearts = 2 + Suit.hearts.rawValue
    play.state.piles[cell].cards = [Card(id: existing.id, suit: .hearts, rank: .two, faceUp: true)]
    let built = play.apply(Move(action: .transfer(from: cell, to: hearts, count: 1), label: "two"))
    #expect(built)
    #expect(play.state.piles[hearts].cards.count == 2)
    play.state.piles[cell].cards = [Card(id: existing.id, suit: .hearts, rank: .four, faceUp: true)]
    let skipped = play.apply(Move(action: .transfer(from: cell, to: hearts, count: 1), label: "skip"))
    #expect(!skipped)
    let undone = play.undo()
    #expect(undone)
    #expect(play.state.piles[hearts].cards.count == 1)
}
