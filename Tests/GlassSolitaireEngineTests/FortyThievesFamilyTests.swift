import Testing
@testable import GlassSolitaireEngine

private struct FortyExpect {
    var variant: TableauVariant
    var columns: Int
    var down: Int = 0
    var up: Int = 0
    var pairs: Int? = nil
    var decks: Int
    var draw: Int = 1
    var rounds: Int = 1
    var dealtRank: Rank? = nil
    var stockBase: Bool = false
    var requiredBase: Rank? = nil
    var freeCells: Int = 0
    var cellCards: Int = 0
    var build: TableauSpec.Build
    var group: TableauSpec.Group
    var empty: TableauSpec.EmptyPolicy = .any
    var fill: Bool = false
    var wrap: Bool = false
    var leave: Bool = true
    var foundation: TableauSpec.FoundationBuild = .suit
    var category: String = "Forty Thieves type"

    var faces: [Bool] {
        if let pairs {
            var pattern: [Bool] = []
            for _ in 0..<pairs {
                pattern.append(true)
                pattern.append(false)
            }
            pattern.append(true)
            return pattern
        }
        return Array(repeating: false, count: down) + Array(repeating: true, count: up)
    }
}

private let fortyExpects: [FortyExpect] = [
    FortyExpect(variant: .busyAces, columns: 12, up: 1, decks: 2, build: .sameSuit, group: .single),
    FortyExpect(variant: .limited, columns: 12, up: 3, decks: 2, build: .sameSuit, group: .single),
    FortyExpect(variant: .waningMoon, columns: 13, up: 4, decks: 2, build: .sameSuit, group: .single),
    FortyExpect(variant: .fortyAndEight, columns: 8, up: 4, decks: 2, rounds: 2, build: .sameSuit, group: .single),
    FortyExpect(variant: .famousFifty, columns: 10, up: 5, decks: 2, build: .sameSuit, group: .single),
    FortyExpect(variant: .sixtyThieves, columns: 12, up: 5, decks: 3, build: .sameSuit, group: .single),
    FortyExpect(variant: .eightyThieves, columns: 10, up: 8, decks: 4, build: .sameSuit, group: .single),
    FortyExpect(variant: .express, columns: 14, up: 3, decks: 3, build: .sameSuit, group: .single),
    FortyExpect(variant: .carnation, columns: 16, up: 3, decks: 4, build: .sameSuit, group: .single),
    FortyExpect(variant: .thirtyNineSteps, columns: 13, up: 3, decks: 2, build: .sameSuit, group: .single),
    FortyExpect(variant: .sanJuanHill, columns: 10, up: 4, decks: 2, dealtRank: .ace, build: .sameSuit, group: .single),
    FortyExpect(variant: .corona, columns: 12, up: 3, decks: 2, build: .sameSuit, group: .single, fill: true, leave: false),
    FortyExpect(variant: .deuces, columns: 10, up: 1, decks: 2, dealtRank: .two, build: .sameSuit, group: .single, wrap: true),
    FortyExpect(variant: .pluto, columns: 12, up: 1, decks: 2, requiredBase: .two, build: .sameSuit, group: .single, wrap: true),
    FortyExpect(variant: .josephine, columns: 10, up: 4, decks: 2, build: .sameSuit, group: .run),
    FortyExpect(variant: .lucas, columns: 13, up: 4, decks: 2, build: .sameSuit, group: .run),
    FortyExpect(variant: .napoleonsSquare, columns: 12, up: 4, decks: 2, build: .sameSuit, group: .run),
    FortyExpect(variant: .courtyard, columns: 12, up: 1, decks: 2, build: .sameSuit, group: .run, fill: true),
    FortyExpect(variant: .marieRose, columns: 12, up: 5, decks: 3, build: .sameSuit, group: .run),
    FortyExpect(variant: .malmaison, columns: 10, up: 8, decks: 4, build: .sameSuit, group: .run),
    FortyExpect(variant: .bigCourtyard, columns: 12, up: 1, decks: 3, build: .sameSuit, group: .run, fill: true),
    FortyExpect(variant: .interchange, columns: 7, pairs: 3, decks: 2, build: .sameSuit, group: .run, empty: .kings),
    FortyExpect(variant: .unlimited, columns: 7, pairs: 3, decks: 2, rounds: -1, build: .sameSuit, group: .run, empty: .kings),
    FortyExpect(variant: .tripleInterchange, columns: 9, pairs: 4, decks: 3, rounds: -1, build: .sameSuit, group: .run),
    FortyExpect(variant: .streets, columns: 10, up: 4, decks: 2, build: .alternate, group: .single),
    FortyExpect(variant: .maria, columns: 9, up: 4, decks: 2, build: .alternate, group: .single),
    FortyExpect(variant: .emperor, columns: 10, down: 3, up: 1, decks: 2, build: .alternate, group: .single),
    FortyExpect(variant: .roosevelt, columns: 7, up: 4, decks: 2, build: .alternate, group: .single),
    FortyExpect(variant: .bigStreets, columns: 12, up: 4, decks: 3, build: .alternate, group: .single),
    FortyExpect(variant: .numberTen, columns: 10, down: 2, up: 2, decks: 2, build: .alternate, group: .run),
    FortyExpect(variant: .rankAndFile, columns: 10, down: 3, up: 1, decks: 2, build: .alternate, group: .run),
    FortyExpect(variant: .numberTwelve, columns: 12, down: 2, up: 2, decks: 3, build: .alternate, group: .run),
    FortyExpect(variant: .tripleLine, columns: 12, up: 3, decks: 2, rounds: 2, build: .alternate, group: .run, fill: true, leave: false),
    FortyExpect(variant: .alternation, columns: 7, pairs: 3, decks: 2, build: .alternate, group: .run),
    FortyExpect(variant: .zebra, columns: 8, up: 1, decks: 2, rounds: 2, dealtRank: .ace, build: .alternate, group: .single, fill: true, leave: false, foundation: .alternateColor),
    FortyExpect(variant: .redAndBlack, columns: 8, up: 1, decks: 2, dealtRank: .ace, build: .alternate, group: .run, foundation: .alternateColor),
    FortyExpect(variant: .indian, columns: 10, down: 1, up: 2, decks: 2, build: .otherSuit, group: .single),
    FortyExpect(variant: .napoleonsFolly, columns: 10, up: 4, decks: 2, build: .otherSuit, group: .single),
    FortyExpect(variant: .midshipman, columns: 9, down: 2, up: 2, decks: 2, build: .otherSuit, group: .single),
    FortyExpect(variant: .mumbai, columns: 13, down: 1, up: 2, decks: 3, build: .otherSuit, group: .single),
    FortyExpect(variant: .napoleonsExile, columns: 10, up: 4, decks: 2, build: .anySuit, group: .single),
    FortyExpect(variant: .doubleRail, columns: 5, up: 1, decks: 2, build: .anySuit, group: .run),
    FortyExpect(variant: .singleRail, columns: 4, up: 1, decks: 1, build: .anySuit, group: .run),
    FortyExpect(variant: .tripleRail, columns: 9, up: 1, decks: 3, build: .anySuit, group: .run),
    FortyExpect(variant: .finalBattle, columns: 6, up: 1, decks: 2, build: .anySuit, group: .run),
    FortyExpect(variant: .napoleonsShoulder, columns: 12, up: 4, decks: 2, build: .anySuit, group: .single, empty: .waste),
    FortyExpect(variant: .breakwater, columns: 7, pairs: 3, decks: 2, build: .anySuit, group: .run),
    FortyExpect(variant: .littleForty, columns: 10, up: 4, decks: 2, draw: 3, rounds: 4, build: .anySuit, group: .sameSuitRun, fill: true),
    FortyExpect(variant: .waterloo, columns: 6, up: 1, decks: 2, dealtRank: .ace, build: .anySuit, group: .sameSuitRun),
    FortyExpect(variant: .diplomat, columns: 8, up: 4, decks: 2, build: .anySuit, group: .single),
    FortyExpect(variant: .ladyPalk, columns: 8, up: 4, decks: 2, build: .anySuit, group: .run),
    FortyExpect(variant: .congress, columns: 8, up: 1, decks: 2, build: .anySuit, group: .single, fill: true),
    FortyExpect(variant: .rowsOfFour, columns: 8, up: 4, decks: 2, rounds: 3, build: .anySuit, group: .single),
    FortyExpect(variant: .parliament, columns: 8, up: 1, decks: 2, dealtRank: .ace, build: .anySuit, group: .single, fill: true),
    FortyExpect(variant: .mcclellan, columns: 8, down: 3, up: 1, decks: 2, build: .sameSuit, group: .run),
    FortyExpect(variant: .littleNapoleon, columns: 8, down: 3, up: 1, decks: 2, build: .anySuit, group: .sameSuitRun),
    FortyExpect(variant: .quadrangle, columns: 12, up: 3, decks: 2, stockBase: true, build: .sameSuit, group: .single, fill: true, wrap: true, leave: false),
    FortyExpect(variant: .squadron, columns: 10, up: 4, decks: 2, freeCells: 3, cellCards: 3, build: .sameSuit, group: .single),
    FortyExpect(variant: .cascade, columns: 7, up: 5, decks: 1, freeCells: 2, build: .alternate, group: .run, foundation: .alternateColor),
    FortyExpect(variant: .bigForty, columns: 10, up: 4, decks: 1, rounds: -1, build: .sameSuit, group: .run, category: "Klondike type"),
    FortyExpect(variant: .aliBaba, columns: 10, up: 4, decks: 1, rounds: -1, dealtRank: .ace, build: .sameSuit, group: .run, category: "Klondike type"),
    FortyExpect(variant: .cassim, columns: 7, up: 4, decks: 1, rounds: -1, dealtRank: .ace, build: .sameSuit, group: .run, category: "Klondike type"),
    FortyExpect(variant: .sanibel, columns: 10, down: 3, up: 7, decks: 2, build: .alternate, group: .yukon, leave: false, category: "Yukon type")
]

@Test func everyFortyThievesDealMatchesItsPublishedShape() {
    #expect(fortyExpects.count == FortyThievesFamily.games.count)
    #expect(Set(fortyExpects.map(\.variant)) == Set(FortyThievesFamily.games.map(\.variant)))
    for shape in fortyExpects {
        let game = TableauGame(variant: shape.variant, dealNumber: 4)
        let spec = shape.variant.spec
        let total = shape.decks * 52
        #expect(game.metadata.decks == shape.decks)
        #expect(game.metadata.category == shape.category)
        #expect(spec.columns == shape.columns)
        #expect(spec.build == shape.build)
        #expect(spec.group == shape.group)
        #expect(spec.empty == shape.empty)
        #expect(spec.fillEmptyFromWaste == shape.fill)
        #expect(spec.wrap == shape.wrap)
        #expect(spec.moveOffFoundation == shape.leave)
        #expect(spec.foundationBuild == shape.foundation)
        #expect(spec.maxRounds == shape.rounds)
        #expect(spec.drawCount == shape.draw)
        #expect(spec.foundations == 4 * shape.decks)
        #expect(game.layout.tableau.count == shape.columns)
        #expect(game.layout.freeCells.count == shape.freeCells)
        #expect(game.layout.foundations.count == 4 * shape.decks)
        #expect(game.state.allCards.count == total)
        #expect(Set(game.state.allCards.map(\.id)).count == total)

        let faces = shape.faces
        for column in game.layout.tableau {
            #expect(game.state.piles[column].cards.map(\.faceUp) == faces)
        }
        let tableauCards = shape.columns * faces.count
        let foundationCards = game.layout.foundations.reduce(0) { $0 + game.state.piles[$1].cards.count }
        let cellCards = game.layout.freeCells.reduce(0) { $0 + game.state.piles[$1].cards.count }
        let waste = game.layout.waste[0]
        #expect(game.state.piles[waste].cards.count == shape.draw)
        #expect(game.state.piles[waste].cards.allSatisfy { $0.faceUp })
        #expect(cellCards == shape.cellCards)
        let dealt = shape.stockBase ? 1 : (shape.dealtRank == nil ? 0 : 4 * shape.decks)
        #expect(foundationCards == dealt)
        let stock = total - tableauCards - cellCards - foundationCards - shape.draw
        #expect(game.state.piles[game.layout.talon[0]].cards.count == stock)

        if let rank = shape.dealtRank {
            #expect(game.state.baseRank == rank)
            #expect(game.layout.foundations.allSatisfy { game.state.piles[$0].cards.map(\.rank) == [rank] })
        } else if let rank = shape.requiredBase {
            #expect(game.state.baseRank == rank)
            #expect(foundationCards == 0)
        } else if shape.stockBase {
            #expect(game.state.baseRank != nil)
            let housed = game.layout.foundations.flatMap { game.state.piles[$0].cards }
            #expect(housed.count == 1)
            #expect(housed.first?.rank == game.state.baseRank)
        } else {
            #expect(game.state.baseRank == nil)
            #expect(foundationCards == 0)
        }
    }
    #expect(tableauCards(of: .famousFifty) == 50)
    #expect(tableauCards(of: .sixtyThieves) == 60)
    #expect(tableauCards(of: .eightyThieves) == 80)
    #expect(tableauCards(of: .thirtyNineSteps) == 39)
    #expect(tableauCards(of: .maria) == 36)
}

@Test func sequencesSuitAndRankFollowTheFortyThievesRules() {
    var josephine = TableauGame(variant: .josephine, dealNumber: 2)
    let josephineMap = josephine.layout
    josephine.state.piles[josephineMap.tableau[0]].cards = [card(1, .hearts, .ten)]
    josephine.state.piles[josephineMap.tableau[1]].cards = [card(2, .hearts, .nine), card(3, .hearts, .eight)]
    let sequence = josephine.apply(move(from: josephineMap.tableau[1], to: josephineMap.tableau[0], count: 2))
    #expect(sequence)
    josephine.undo()
    josephine.state.piles[josephineMap.tableau[1]].cards = [card(2, .hearts, .nine), card(4, .clubs, .eight)]
    let mixed = josephine.apply(move(from: josephineMap.tableau[1], to: josephineMap.tableau[0], count: 2))
    #expect(!mixed)

    var busy = TableauGame(variant: .busyAces, dealNumber: 2)
    let busyMap = busy.layout
    busy.state.piles[busyMap.tableau[0]].cards = [card(1, .hearts, .ten)]
    busy.state.piles[busyMap.tableau[1]].cards = [card(2, .hearts, .nine), card(3, .hearts, .eight)]
    let pair = busy.apply(move(from: busyMap.tableau[1], to: busyMap.tableau[0], count: 2))
    #expect(!pair)
    busy.state.piles[busyMap.tableau[1]].cards = [card(2, .hearts, .nine)]
    let one = busy.apply(move(from: busyMap.tableau[1], to: busyMap.tableau[0], count: 1))
    #expect(one)

    var streets = TableauGame(variant: .streets, dealNumber: 2)
    let streetsMap = streets.layout
    streets.state.piles[streetsMap.tableau[0]].cards = [card(1, .hearts, .ten)]
    streets.state.piles[streetsMap.tableau[1]].cards = [card(2, .diamonds, .nine)]
    let sameColor = streets.apply(move(from: streetsMap.tableau[1], to: streetsMap.tableau[0], count: 1))
    #expect(!sameColor)
    streets.state.piles[streetsMap.tableau[2]].cards = [card(3, .clubs, .nine)]
    let alternate = streets.apply(move(from: streetsMap.tableau[2], to: streetsMap.tableau[0], count: 1))
    #expect(alternate)

    var numberTen = TableauGame(variant: .numberTen, dealNumber: 2)
    let tenMap = numberTen.layout
    numberTen.state.piles[tenMap.tableau[0]].cards = [card(1, .spades, .king)]
    numberTen.state.piles[tenMap.tableau[1]].cards = [card(2, .hearts, .queen), card(3, .clubs, .jack)]
    let alternatingRun = numberTen.apply(move(from: tenMap.tableau[1], to: tenMap.tableau[0], count: 2))
    #expect(alternatingRun)

    var indian = TableauGame(variant: .indian, dealNumber: 2)
    let indianMap = indian.layout
    indian.state.piles[indianMap.tableau[0]].cards = [card(1, .hearts, .ten)]
    indian.state.piles[indianMap.tableau[1]].cards = [card(2, .hearts, .nine)]
    let ownSuit = indian.apply(move(from: indianMap.tableau[1], to: indianMap.tableau[0], count: 1))
    #expect(!ownSuit)
    indian.state.piles[indianMap.tableau[2]].cards = [card(3, .hearts, .nine)]
    indian.state.piles[indianMap.tableau[3]].cards = [card(4, .spades, .nine)]
    let other = indian.apply(move(from: indianMap.tableau[3], to: indianMap.tableau[0], count: 1))
    #expect(other)

    var diplomat = TableauGame(variant: .diplomat, dealNumber: 2)
    let diplomatMap = diplomat.layout
    diplomat.state.piles[diplomatMap.tableau[0]].cards = [card(1, .clubs, .ten)]
    diplomat.state.piles[diplomatMap.tableau[1]].cards = [card(2, .hearts, .nine), card(3, .diamonds, .eight)]
    let rankPair = diplomat.apply(move(from: diplomatMap.tableau[1], to: diplomatMap.tableau[0], count: 2))
    #expect(!rankPair)
    diplomat.state.piles[diplomatMap.tableau[1]].cards = [card(2, .hearts, .nine)]
    let rankOne = diplomat.apply(move(from: diplomatMap.tableau[1], to: diplomatMap.tableau[0], count: 1))
    #expect(rankOne)

    var little = TableauGame(variant: .littleNapoleon, dealNumber: 2)
    let littleMap = little.layout
    little.state.piles[littleMap.tableau[0]].cards = [card(1, .hearts, .ten)]
    little.state.piles[littleMap.tableau[1]].cards = [card(2, .clubs, .nine)]
    let anySuit = little.apply(move(from: littleMap.tableau[1], to: littleMap.tableau[0], count: 1))
    #expect(anySuit)
    little.state.piles[littleMap.tableau[2]].cards = [card(5, .spades, .seven), card(6, .hearts, .six)]
    little.state.piles[littleMap.tableau[3]].cards = [card(7, .clubs, .eight)]
    let mixedRun = little.apply(move(from: littleMap.tableau[2], to: littleMap.tableau[3], count: 2))
    #expect(!mixedRun)
    little.state.piles[littleMap.tableau[4]].cards = [card(8, .clubs, .seven), card(9, .clubs, .six)]
    let suitedRun = little.apply(move(from: littleMap.tableau[4], to: littleMap.tableau[3], count: 2))
    #expect(suitedRun)
}

@Test func foundationsWrapFillAndWasteFollowTheFortyThievesRules() {
    var colors = TableauGame(variant: .redAndBlack, dealNumber: 3)
    let colorMap = colors.layout
    let black = colorMap.foundations.first { colors.state.piles[$0].top?.suit.isRed == false }!
    let red = colorMap.foundations.first { colors.state.piles[$0].top?.suit.isRed == true }!
    colors.state.piles[colorMap.tableau[0]].cards = [card(20, .hearts, .two)]
    let ontoBlack = colors.apply(move(from: colorMap.tableau[0], to: black, count: 1))
    #expect(ontoBlack)
    colors.state.piles[colorMap.tableau[1]].cards = [card(21, .diamonds, .two)]
    let ontoRed = colors.apply(move(from: colorMap.tableau[1], to: red, count: 1))
    #expect(!ontoRed)
    colors.state.piles[colorMap.tableau[2]].cards = [card(22, .hearts, .queen), card(23, .clubs, .jack)]
    colors.state.piles[colorMap.tableau[3]].cards = [card(24, .spades, .king)]
    let colorRun = colors.apply(move(from: colorMap.tableau[2], to: colorMap.tableau[3], count: 2))
    #expect(colorRun)

    var deuces = TableauGame(variant: .deuces, dealNumber: 3)
    let deucesMap = deuces.layout
    #expect(deuces.layout.foundations.allSatisfy { deuces.state.piles[$0].top?.rank == .two })
    deuces.state.piles[deucesMap.tableau[0]].cards = [card(30, .hearts, .two)]
    deuces.state.piles[deucesMap.tableau[1]].cards = [card(31, .hearts, .ace)]
    let aceOnTwo = deuces.apply(move(from: deucesMap.tableau[1], to: deucesMap.tableau[0], count: 1))
    #expect(aceOnTwo)
    deuces.state.piles[deucesMap.tableau[2]].cards = [card(32, .clubs, .ace)]
    deuces.state.piles[deucesMap.tableau[3]].cards = [card(33, .clubs, .two)]
    let twoOnAce = deuces.apply(move(from: deucesMap.tableau[3], to: deucesMap.tableau[2], count: 1))
    #expect(!twoOnAce)

    var pluto = TableauGame(variant: .pluto, dealNumber: 3)
    let plutoMap = pluto.layout
    pluto.state.piles[plutoMap.tableau[0]].cards = [card(40, .clubs, .ace)]
    let aceFoundation = pluto.apply(move(from: plutoMap.tableau[0], to: plutoMap.foundations[0], count: 1))
    #expect(!aceFoundation)
    pluto.state.piles[plutoMap.tableau[1]].cards = [card(41, .clubs, .two)]
    let twoFoundation = pluto.apply(move(from: plutoMap.tableau[1], to: plutoMap.foundations[0], count: 1))
    #expect(twoFoundation)

    var square = TableauGame(variant: .quadrangle, dealNumber: 3)
    let squareMap = square.layout
    #expect(square.state.baseRank != nil)
    square.state.piles[squareMap.tableau[0]].cards = [card(50, .hearts, .ace)]
    square.state.piles[squareMap.tableau[1]].cards = [card(51, .hearts, .king)]
    let wrapped = square.apply(move(from: squareMap.tableau[1], to: squareMap.tableau[0], count: 1))
    #expect(wrapped)
    let housed = squareMap.foundations.first { !square.state.piles[$0].cards.isEmpty }!
    let off = square.apply(move(from: housed, to: squareMap.tableau[2], count: 1))
    #expect(!off)

    var yard = TableauGame(variant: .courtyard, dealNumber: 3)
    let yardMap = yard.layout
    yard.state.piles[yardMap.tableau[0]].cards = [card(60, .hearts, .nine)]
    yard.state.piles[yardMap.tableau[1]].cards = [card(61, .hearts, .ten)]
    yard.state.piles[yardMap.waste[0]].cards = [card(62, .clubs, .five)]
    let filled = yard.apply(move(from: yardMap.tableau[0], to: yardMap.tableau[1], count: 1))
    #expect(filled)
    #expect(yard.state.piles[yardMap.tableau[0]].cards.map(\.rank) == [.five])
    #expect(yard.state.piles[yardMap.waste[0]].cards.isEmpty)

    var shoulder = TableauGame(variant: .napoleonsShoulder, dealNumber: 3)
    let shoulderMap = shoulder.layout
    shoulder.state.piles[shoulderMap.tableau[0]].cards = []
    shoulder.state.piles[shoulderMap.tableau[1]].cards = [card(70, .hearts, .five)]
    let fromTableau = shoulder.apply(move(from: shoulderMap.tableau[1], to: shoulderMap.tableau[0], count: 1))
    #expect(!fromTableau)
    shoulder.state.piles[shoulderMap.waste[0]].cards = [card(71, .clubs, .king)]
    let fromWaste = shoulder.apply(move(from: shoulderMap.waste[0], to: shoulderMap.tableau[0], count: 1))
    #expect(fromWaste)

    var zebra = TableauGame(variant: .zebra, dealNumber: 3)
    let zebraMap = zebra.layout
    let zebraFoundation = zebraMap.foundations[0]
    #expect(zebra.state.piles[zebraFoundation].cards.count == 1)
    zebra.state.piles[zebraMap.tableau[0]].cards = []
    let leftFoundation = zebra.apply(move(from: zebraFoundation, to: zebraMap.tableau[0], count: 1))
    #expect(!leftFoundation)
}

@Test func sanibelYukonBigFortyAndRedealsFollowTheRules() {
    var island = TableauGame(variant: .sanibel, dealNumber: 5)
    let islandMap = island.layout
    island.state.piles[islandMap.tableau[0]].cards = [card(80, .hearts, .queen), card(81, .clubs, .three)]
    island.state.piles[islandMap.tableau[1]].cards = [card(82, .spades, .king)]
    let grabbed = island.apply(move(from: islandMap.tableau[0], to: islandMap.tableau[1], count: 2))
    #expect(grabbed)
    island.state.piles[islandMap.tableau[2]].cards = [card(83, .clubs, .ace)]
    let housed = island.apply(move(from: islandMap.tableau[2], to: islandMap.foundations[0], count: 1))
    #expect(housed)
    island.state.piles[islandMap.tableau[3]].cards = []
    let returned = island.apply(move(from: islandMap.foundations[0], to: islandMap.tableau[3], count: 1))
    #expect(!returned)

    var forty = TableauGame(variant: .bigForty, dealNumber: 5)
    let fortyMap = forty.layout
    #expect(forty.metadata.decks == 1)
    #expect(fortyMap.foundations.count == 4)
    forty.state.piles[fortyMap.tableau[0]].cards = []
    forty.state.piles[fortyMap.tableau[1]].cards = [card(90, .diamonds, .five)]
    let anyEmpty = forty.apply(move(from: fortyMap.tableau[1], to: fortyMap.tableau[0], count: 1))
    #expect(anyEmpty)
    forty.state.piles[fortyMap.tableau[2]].cards = [card(91, .clubs, .king)]
    forty.state.piles[fortyMap.tableau[3]].cards = [card(92, .clubs, .queen), card(93, .clubs, .jack)]
    let suited = forty.apply(move(from: fortyMap.tableau[3], to: fortyMap.tableau[2], count: 2))
    #expect(suited)
    while !forty.state.piles[fortyMap.talon[0]].cards.isEmpty {
        let dealt = forty.apply(Move(action: .stockDeal, label: "deal"))
        #expect(dealt)
    }
    #expect(forty.canDealStock())
    let turned = forty.apply(Move(action: .stockDeal, label: "turn"))
    #expect(turned)
    #expect(forty.state.round == 2)

    var little = TableauGame(variant: .littleForty, dealNumber: 5)
    #expect(little.state.piles[little.layout.waste[0]].cards.count == 3)
    let before = little.state.piles[little.layout.waste[0]].cards.count
    let drawn = little.apply(Move(action: .stockDeal, label: "three"))
    #expect(drawn)
    #expect(little.state.piles[little.layout.waste[0]].cards.count == before + 3)

    var boxcar = TableauGame(variant: .fortyAndEight, dealNumber: 6)
    while !boxcar.state.piles[boxcar.layout.talon[0]].cards.isEmpty {
        let dealt = boxcar.apply(Move(action: .stockDeal, label: "deal"))
        #expect(dealt)
    }
    #expect(boxcar.canDealStock())
    let recycled = boxcar.apply(Move(action: .stockDeal, label: "turn"))
    #expect(recycled)
    #expect(boxcar.state.round == 2)
    while boxcar.canDealStock() {
        let dealt = boxcar.apply(Move(action: .stockDeal, label: "second"))
        #expect(dealt)
    }
    #expect(!boxcar.canDealStock())

    var rows = TableauGame(variant: .rowsOfFour, dealNumber: 6)
    #expect(rows.variant.spec.maxRounds == 3)
    while !rows.state.piles[rows.layout.talon[0]].cards.isEmpty {
        let dealt = rows.apply(Move(action: .stockDeal, label: "deal"))
        #expect(dealt)
    }
    let firstTurn = rows.apply(Move(action: .stockDeal, label: "turn"))
    #expect(firstTurn)
    #expect(rows.state.round == 2)
    #expect(rows.canDealStock())

    var wing = TableauGame(variant: .squadron, dealNumber: 6)
    let wingMap = wing.layout
    #expect(wingMap.freeCells.allSatisfy { wing.state.piles[$0].cards.count == 1 })
    wing.state.piles[wingMap.tableau[0]].cards = []
    let parked = wing.apply(move(from: wingMap.freeCells[0], to: wingMap.tableau[0], count: 1))
    #expect(parked)
    wing.state.piles[wingMap.tableau[1]].cards = [card(100, .spades, .four)]
    let stored = wing.apply(move(from: wingMap.tableau[1], to: wingMap.freeCells[0], count: 1))
    #expect(stored)
    let crowded = wing.apply(move(from: wingMap.tableau[0], to: wingMap.freeCells[0], count: 1))
    #expect(!crowded)
}

private func tableauCards(of variant: TableauVariant) -> Int {
    let game = TableauGame(variant: variant, dealNumber: 1)
    return game.layout.tableau.reduce(0) { $0 + game.state.piles[$1].cards.count }
}

private func card(_ id: Int, _ suit: Suit, _ rank: Rank) -> Card {
    Card(id: id, suit: suit, rank: rank, faceUp: true)
}

private func move(from: Int, to: Int, count: Int) -> Move {
    Move(action: .transfer(from: from, to: to, count: count), label: "move")
}
