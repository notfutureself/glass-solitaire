import Testing
@testable import GlassSolitaireEngine

private struct ColumnFace: Equatable {
    var down: Int
    var up: Int
}

private struct YukonShape {
    var variant: TableauVariant
    var columns: [ColumnFace]
    var stock: Int = 0
    var waste: Int = 0
    var reserve: Int = 0
    var freeCells: Int = 0
}

private func yukonSeven(up extra: Int = 5) -> [ColumnFace] {
    (0..<7).map { column in
        ColumnFace(down: column == 0 ? 0 : column, up: column == 0 ? 1 : extra)
    }
}

private func fan(columns: Int, downAt column: (Int) -> Int, up: Int) -> [ColumnFace] {
    (0..<columns).map { ColumnFace(down: column($0), up: up) }
}

private let yukonShapes: [YukonShape] = [
    YukonShape(variant: .russianSolitaire, columns: yukonSeven()),
    YukonShape(variant: .moosehide, columns: yukonSeven()),
    YukonShape(variant: .alaska, columns: yukonSeven()),
    YukonShape(variant: .roslin, columns: yukonSeven()),
    YukonShape(variant: .yukonCells, columns: yukonSeven(), freeCells: 2),
    YukonShape(variant: .russianCell, columns: yukonSeven(), freeCells: 2),
    YukonShape(variant: .russianSpider, columns: yukonSeven()),
    YukonShape(variant: .yukonKings, columns: yukonSeven()),
    YukonShape(
        variant: .odessa,
        columns: (0..<7).map { column in
            ColumnFace(down: 3, up: (1...5).contains(column) ? 5 : 3)
        }
    ),
    YukonShape(variant: .australianPatience, columns: Array(repeating: ColumnFace(down: 0, up: 4), count: 7), stock: 23, waste: 1),
    YukonShape(variant: .outbackPatience, columns: Array(repeating: ColumnFace(down: 0, up: 7), count: 8), stock: 47, waste: 1),
    YukonShape(variant: .tasmanianPatience, columns: Array(repeating: ColumnFace(down: 0, up: 4), count: 7), stock: 21, waste: 3),
    YukonShape(variant: .canberra, columns: Array(repeating: ColumnFace(down: 0, up: 4), count: 7), stock: 23, waste: 1),
    YukonShape(variant: .rawPrawn, columns: Array(repeating: ColumnFace(down: 0, up: 4), count: 7), stock: 23, waste: 1),
    YukonShape(variant: .bimBom, columns: Array(repeating: ColumnFace(down: 0, up: 5), count: 8), stock: 63, waste: 1),
    YukonShape(
        variant: .geoffrey,
        columns: (0..<8).map { column in
            column < 4 ? ColumnFace(down: 0, up: 7) : ColumnFace(down: 4, up: 2)
        }
    ),
    YukonShape(
        variant: .queensland,
        columns: (0..<7).map { column in
            ColumnFace(down: column, up: column < 3 ? 5 : 4)
        }
    ),
    YukonShape(
        variant: .brisbane,
        columns: (0..<7).map { column in
            ColumnFace(down: column, up: column < 3 ? 5 : 4)
        }
    ),
    YukonShape(variant: .doubleYukon, columns: fan(columns: 10, downAt: { min(max($0, 0), 8) == 0 && $0 == 0 ? 0 : min($0, 8) }, up: 6)),
    YukonShape(variant: .doubleRussianSolitaire, columns: fan(columns: 10, downAt: { $0 == 0 ? 0 : min($0, 8) }, up: 6)),
    YukonShape(variant: .doubleRussianSpider, columns: fan(columns: 10, downAt: { $0 == 0 ? 0 : min($0, 8) }, up: 6)),
    YukonShape(variant: .tripleYukon, columns: fan(columns: 13, downAt: { $0 }, up: 6)),
    YukonShape(variant: .tripleRussianSolitaire, columns: fan(columns: 13, downAt: { $0 }, up: 6)),
    YukonShape(
        variant: .quadrupleYukon,
        columns: (0..<16).map { column in
            if column == 0 { return ColumnFace(down: 0, up: 1) }
            if column <= 12 { return ColumnFace(down: column, up: 6) }
            return ColumnFace(down: column, up: 5)
        }
    ),
    YukonShape(
        variant: .chineseDiscipline,
        columns: [
            ColumnFace(down: 0, up: 7), ColumnFace(down: 0, up: 7), ColumnFace(down: 0, up: 7),
            ColumnFace(down: 3, up: 4), ColumnFace(down: 4, up: 3),
            ColumnFace(down: 5, up: 2), ColumnFace(down: 6, up: 1)
        ],
        stock: 3
    ),
    YukonShape(
        variant: .chineseSolitaire,
        columns: [
            ColumnFace(down: 0, up: 7), ColumnFace(down: 0, up: 7), ColumnFace(down: 0, up: 7),
            ColumnFace(down: 3, up: 4), ColumnFace(down: 4, up: 3),
            ColumnFace(down: 5, up: 2), ColumnFace(down: 6, up: 1)
        ],
        stock: 3
    ),
    YukonShape(variant: .queenie, columns: (0..<7).map { ColumnFace(down: 0, up: $0 + 1) }, stock: 24),
    YukonShape(variant: .rushdike, columns: (0..<7).map { ColumnFace(down: $0, up: 1) }, stock: 24),
    YukonShape(
        variant: .russianPoint,
        columns: [0, 2, 4, 6, 4, 2, 0].map { ColumnFace(down: $0, up: 1) },
        stock: 27
    ),
    YukonShape(variant: .kiev, columns: Array(repeating: ColumnFace(down: 3, up: 1), count: 7), stock: 24),
    YukonShape(variant: .dnieper, columns: Array(repeating: ColumnFace(down: 3, up: 1), count: 7), stock: 24),
    YukonShape(
        variant: .sevastopol,
        columns: [2, 3, 2, 3, 2, 3, 2].map { ColumnFace(down: $0, up: 1) },
        stock: 28
    ),
    YukonShape(variant: .hawaiian, columns: Array(repeating: ColumnFace(down: 0, up: 5), count: 10), reserve: 54),
    YukonShape(
        variant: .yukonicPlague,
        columns: zip([0, 2, 2, 2, 2, 2, 2], [1, 2, 3, 4, 5, 6, 6]).map { ColumnFace(down: $0.0, up: $0.1) },
        reserve: 13
    )
]

@Test func everyYukonDealMatchesItsPublishedShape() {
    #expect(yukonShapes.count == 34)
    for shape in yukonShapes {
        let game = TableauGame(variant: shape.variant, dealNumber: 11)
        let map = game.layout
        #expect(map.isConsistent(pileCount: game.state.piles.count))
        #expect(map.tableau.count == shape.columns.count)
        #expect(map.freeCells.count == shape.freeCells)
        #expect(game.layout.foundations.count == (shape.variant == .yukonKings ? 0 : game.metadata.decks * 4))
        for (index, face) in shape.columns.enumerated() {
            let cards = game.state.piles[map.tableau[index]].cards
            #expect(cards.count == face.down + face.up)
            #expect(cards.prefix(face.down).allSatisfy { !$0.faceUp })
            #expect(cards.suffix(face.up).allSatisfy { $0.faceUp })
        }
        let stock = map.talon.first.map { game.state.piles[$0].cards.count } ?? 0
        let waste = map.waste.first.map { game.state.piles[$0].cards.count } ?? 0
        #expect(stock == shape.stock)
        #expect(waste == shape.waste)
        if shape.reserve > 0 {
            #expect(game.state.piles[map.reserves[0]].cards.count == shape.reserve)
            #expect(game.state.piles[map.reserves[0]].top?.faceUp == true)
        }
        #expect(game.presentsStock == shape.variant.spec.hasStock)
        if !game.presentsStock {
            #expect(stock == 0)
        }
        if !game.presentsWaste {
            #expect(waste == 0)
        }
        let dealt = game.state.allCards.count
        #expect(dealt == game.metadata.decks * 52)
        #expect(!game.isWonState())
    }
}

@Test func russianBuildsBySuitAndKeepsFoundationCards() {
    var game = TableauGame(variant: .russianSolitaire, dealNumber: 1)
    let map = game.layout
    let ten = Card(id: 1, suit: .hearts, rank: .ten, faceUp: true)
    let nine = Card(id: 2, suit: .hearts, rank: .nine, faceUp: true)
    let junk = Card(id: 3, suit: .clubs, rank: .four, faceUp: true)
    let blackNine = Card(id: 4, suit: .spades, rank: .nine, faceUp: true)
    game.state.piles[map.tableau[0]].cards = [ten]
    game.state.piles[map.tableau[1]].cards = [nine, junk]
    let moved = game.apply(Move(action: .transfer(from: map.tableau[1], to: map.tableau[0], count: 2), label: "yukon"))
    #expect(moved)
    #expect(game.state.piles[map.tableau[0]].cards.map(\.id) == [1, 2, 3])
    let undone = game.undo()
    #expect(undone)
    #expect(game.state.piles[map.tableau[0]].cards.map(\.id) == [1])
    let redone = game.redo()
    #expect(redone)
    #expect(game.state.piles[map.tableau[0]].cards.map(\.id) == [1, 2, 3])

    game.state.piles[map.tableau[2]].cards = [blackNine]
    let rejected = game.apply(Move(action: .transfer(from: map.tableau[2], to: map.tableau[0], count: 1), label: "color"))
    #expect(!rejected)

    game.state.piles[map.tableau[3]].cards = []
    let queen = Card(id: 5, suit: .diamonds, rank: .queen, faceUp: true)
    game.state.piles[map.tableau[4]].cards = [queen]
    let emptyRejected = game.apply(Move(action: .transfer(from: map.tableau[4], to: map.tableau[3], count: 1), label: "empty"))
    #expect(!emptyRejected)

    game.state.piles[map.foundations[0]].cards = [Card(id: 6, suit: .clubs, rank: .ace, faceUp: true)]
    #expect(game.destinations(from: map.foundations[0], count: 1).isEmpty)
}

@Test func alaskaBuildsEitherWayAndMoosehideRefusesTheSameSuit() {
    var alaska = TableauGame(variant: .alaska, dealNumber: 2)
    let map = alaska.layout
    alaska.state.piles[map.tableau[0]].cards = [Card(id: 1, suit: .spades, rank: .ace, faceUp: true)]
    alaska.state.piles[map.tableau[1]].cards = [Card(id: 2, suit: .spades, rank: .two, faceUp: true)]
    let builtUp = alaska.apply(Move(action: .transfer(from: map.tableau[1], to: map.tableau[0], count: 1), label: "up"))
    #expect(builtUp)
    alaska.state.piles[map.tableau[2]].cards = [Card(id: 3, suit: .spades, rank: .king, faceUp: true)]
    let wrapped = alaska.apply(Move(action: .transfer(from: map.tableau[2], to: map.tableau[0], count: 1), label: "wrap"))
    #expect(!wrapped)
    alaska.state.piles[map.tableau[3]].cards = [Card(id: 4, suit: .hearts, rank: .king, faceUp: true)]
    alaska.state.piles[map.tableau[4]].cards = [Card(id: 5, suit: .hearts, rank: .queen, faceUp: true)]
    let builtDown = alaska.apply(Move(action: .transfer(from: map.tableau[4], to: map.tableau[3], count: 1), label: "down"))
    #expect(builtDown)
    alaska.state.piles[map.tableau[5]].cards = [Card(id: 6, suit: .clubs, rank: .queen, faceUp: true)]
    let wrongSuit = alaska.apply(Move(action: .transfer(from: map.tableau[5], to: map.tableau[3], count: 1), label: "suit"))
    #expect(!wrongSuit)

    var moose = TableauGame(variant: .moosehide, dealNumber: 2)
    let piles = moose.layout
    moose.state.piles[piles.tableau[0]].cards = [Card(id: 10, suit: .hearts, rank: .ten, faceUp: true)]
    moose.state.piles[piles.tableau[1]].cards = [Card(id: 11, suit: .hearts, rank: .nine, faceUp: true)]
    let sameSuit = moose.apply(Move(action: .transfer(from: piles.tableau[1], to: piles.tableau[0], count: 1), label: "same"))
    #expect(!sameSuit)
    moose.state.piles[piles.tableau[2]].cards = [Card(id: 12, suit: .clubs, rank: .nine, faceUp: true)]
    let otherSuit = moose.apply(Move(action: .transfer(from: piles.tableau[2], to: piles.tableau[0], count: 1), label: "other"))
    #expect(otherSuit)
}

@Test func russianCellHoldsOneCardAndDnieperWraps() {
    var cell = TableauGame(variant: .russianCell, dealNumber: 4)
    let map = cell.layout
    cell.state.piles[map.tableau[0]].cards = [
        Card(id: 1, suit: .diamonds, rank: .five, faceUp: true),
        Card(id: 2, suit: .clubs, rank: .ace, faceUp: true)
    ]
    let parked = cell.apply(Move(action: .transfer(from: map.tableau[0], to: map.freeCells[0], count: 1), label: "park"))
    #expect(parked)
    #expect(cell.state.piles[map.freeCells[0]].cards.map(\.id) == [2])
    let full = cell.apply(Move(action: .transfer(from: map.tableau[0], to: map.freeCells[0], count: 1), label: "full"))
    #expect(!full)
    #expect(cell.destinations(from: map.tableau[0], count: 2).isEmpty)

    var river = TableauGame(variant: .dnieper, dealNumber: 4)
    let columns = river.layout
    river.state.piles[columns.tableau[0]].cards = [Card(id: 3, suit: .hearts, rank: .ace, faceUp: true)]
    river.state.piles[columns.tableau[1]].cards = [Card(id: 4, suit: .hearts, rank: .king, faceUp: true)]
    let wrappedKing = river.apply(Move(action: .transfer(from: columns.tableau[1], to: columns.tableau[0], count: 1), label: "wrap"))
    #expect(wrappedKing)
    river.state.piles[columns.tableau[2]].cards = [Card(id: 5, suit: .hearts, rank: .queen, faceUp: true)]
    river.state.piles[columns.tableau[3]].cards = [Card(id: 6, suit: .hearts, rank: .king, faceUp: true)]
    let builtUp = river.apply(Move(action: .transfer(from: columns.tableau[3], to: columns.tableau[2], count: 1), label: "up"))
    #expect(!builtUp)
}

@Test func russianSpiderRemovesASuitAndYukonKingsWinBySequences() {
    var spider = TableauGame(variant: .russianSpider, dealNumber: 5)
    let map = spider.layout
    var run: [Card] = []
    for rank in Rank.allCases.reversed() where rank != .ace {
        run.append(Card(id: rank.rawValue, suit: .clubs, rank: rank, faceUp: true))
    }
    spider.state.piles[map.tableau[0]].cards = run
    spider.state.piles[map.tableau[1]].cards = [Card(id: 40, suit: .clubs, rank: .ace, faceUp: true)]
    let dropped = spider.apply(Move(action: .transfer(from: map.tableau[1], to: map.tableau[0], count: 1), label: "ace"))
    #expect(dropped)
    let housed = map.foundations.reduce(0) { $0 + spider.state.piles[$1].cards.count }
    #expect(housed == 13)
    #expect(spider.state.piles[map.tableau[0]].cards.isEmpty)

    var kings = TableauGame(variant: .yukonKings, dealNumber: 5)
    let columns = kings.layout
    for pile in kings.state.piles.indices {
        kings.state.piles[pile].cards = []
    }
    let suits = Suit.allCases
    for (offset, suit) in suits.enumerated() {
        var sequence: [Card] = []
        var previousRed = suit.isRed
        for rank in Rank.allCases.reversed() {
            let cardSuit = previousRed ? Suit.spades : Suit.hearts
            sequence.append(Card(id: offset * 20 + rank.rawValue, suit: cardSuit, rank: rank, faceUp: true))
            previousRed = cardSuit.isRed
        }
        sequence[0] = Card(id: offset * 20 + Rank.king.rawValue, suit: suit, rank: .king, faceUp: true)
        kings.state.piles[columns.tableau[offset]].cards = sequence
    }
    #expect(!kings.isWonState())
    for offset in 0..<4 {
        var sequence: [Card] = []
        var expectRed = !suits[offset].isRed
        sequence.append(Card(id: 100 + offset * 20 + Rank.king.rawValue, suit: suits[offset], rank: .king, faceUp: true))
        for rank in Rank.allCases.dropLast().reversed() {
            let suit: Suit = expectRed ? .hearts : .clubs
            sequence.append(Card(id: 100 + offset * 20 + rank.rawValue, suit: suit, rank: rank, faceUp: true))
            expectRed.toggle()
        }
        kings.state.piles[columns.tableau[offset]].cards = sequence
    }
    #expect(kings.isWonState())
}

@Test func wasteRoundsAndRowDealsFollowTheVariant() {
    var australia = TableauGame(variant: .australianPatience, dealNumber: 8)
    while australia.canDealStock() {
        let dealt = australia.apply(Move(action: .stockDeal, label: "deal"))
        #expect(dealt)
    }
    #expect(!australia.canDealStock())

    var capital = TableauGame(variant: .canberra, dealNumber: 8)
    while !capital.state.piles[capital.layout.talon[0]].cards.isEmpty {
        let dealt = capital.apply(Move(action: .stockDeal, label: "deal"))
        #expect(dealt)
    }
    #expect(capital.canDealStock())
    let turned = capital.apply(Move(action: .stockDeal, label: "turn"))
    #expect(turned)
    #expect(capital.state.round == 2)
    while capital.canDealStock() {
        let dealt = capital.apply(Move(action: .stockDeal, label: "second"))
        #expect(dealt)
    }
    #expect(!capital.canDealStock())

    var rush = TableauGame(variant: .rushdike, dealNumber: 8)
    let before = rush.state.piles[rush.layout.talon[0]].cards.count
    let dealtRow = rush.apply(Move(action: .stockDeal, label: "row"))
    #expect(dealtRow)
    #expect(rush.state.piles[rush.layout.talon[0]].cards.count == before - 7)
    #expect(rush.layout.tableau.allSatisfy { rush.state.piles[$0].top?.faceUp == true })

    var prawn = TableauGame(variant: .rawPrawn, dealNumber: 8)
    prawn.state.piles[prawn.layout.tableau[0]].cards = []
    prawn.state.piles[prawn.layout.tableau[1]].cards = [Card(id: 70, suit: .diamonds, rank: .five, faceUp: true)]
    let filled = prawn.apply(Move(action: .transfer(from: prawn.layout.tableau[1], to: prawn.layout.tableau[0], count: 1), label: "any"))
    #expect(filled)
}

@Test func surprisePicksAnotherRegisteredGame() {
    var generator = SystemRandomNumberGenerator()
    let ids = Set(GameCatalog.allMetadata.map(\.id))
    for _ in 0..<40 {
        let pick = GameCatalog.surpriseID(excluding: "yukon", using: &generator)
        #expect(pick != "yukon")
        #expect(ids.contains(pick))
    }
    #expect(StringCatalog.text("toolbar.surprise", .en) == "Surprise Me")
    #expect(StringCatalog.text("toolbar.surprise", .ptBR) == "Jogo Aleatório")
    #expect(StringCatalog.table(.ptBR)["game.russian-solitaire.name"] == "Paciência Russa")
    #expect(StringCatalog.table(.ptBR)["game.alaska.name"] == "Alasca")
}
