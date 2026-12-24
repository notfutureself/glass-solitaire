import Foundation

/// Tableau solitaires that share a stock, a waste, foundations, and columns.
/// Spider, FreeCell, and Canfield are the same shape with different deal and build rules.
public enum TableauVariant: String, Codable, Sendable, CaseIterable, Identifiable {
    case klondike
    case klondikeDraw3
    case freecell
    case spider1
    case spider2
    case spider4
    case yukon
    case russianSolitaire
    case moosehide
    case odessa
    case alaska
    case roslin
    case australianPatience
    case outbackPatience
    case tasmanianPatience
    case canberra
    case rawPrawn
    case bimBom
    case geoffrey
    case queensland
    case brisbane
    case yukonCells
    case russianCell
    case doubleYukon
    case doubleRussianSolitaire
    case tripleYukon
    case tripleRussianSolitaire
    case quadrupleYukon
    case russianSpider
    case doubleRussianSpider
    case chineseDiscipline
    case chineseSolitaire
    case queenie
    case rushdike
    case russianPoint
    case yukonKings
    case kiev
    case dnieper
    case sevastopol
    case hawaiian
    case yukonicPlague
    case bakersDozen
    case fan
    case ceilingFan
    case scotchPatience
    case shamrocks
    case shamrocksII
    case laBelleLucie
    case superFlowerGarden
    case trefoil
    case streetsAndAlleys
    case beleagueredCastle
    case citadel
    case exiledKings
    case fortress
    case castlesInSpain
    case goodMeasure
    case spanishPatience
    case portugueseSolitaire
    case spanishPatienceII
    case vineyard
    case cruel
    case relaxedCruel
    case martha
    case stewart
    case bakersDozenTwo
    case flowerGarden
    case kingAlbert
    case raglan
    case relaxedRaglan
    case brigade
    case fortyThieves
    case busyAces
    case limited
    case waningMoon
    case fortyAndEight
    case famousFifty
    case sixtyThieves
    case eightyThieves
    case express
    case carnation
    case thirtyNineSteps
    case sanJuanHill
    case corona
    case deuces
    case pluto
    case josephine
    case lucas
    case napoleonsSquare
    case courtyard
    case marieRose
    case malmaison
    case bigCourtyard
    case interchange
    case unlimited
    case tripleInterchange
    case streets
    case maria
    case emperor
    case roosevelt
    case bigStreets
    case numberTen
    case rankAndFile
    case numberTwelve
    case tripleLine
    case alternation
    case zebra
    case redAndBlack
    case indian
    case napoleonsFolly
    case midshipman
    case mumbai
    case napoleonsExile
    case doubleRail
    case singleRail
    case tripleRail
    case finalBattle
    case napoleonsShoulder
    case breakwater
    case littleForty
    case waterloo
    case diplomat
    case ladyPalk
    case congress
    case rowsOfFour
    case parliament
    case mcclellan
    case littleNapoleon
    case quadrangle
    case squadron
    case cascade
    case bigForty
    case aliBaba
    case cassim
    case sanibel
    case canfield
    case superiorCanfield
    case rainbow
    case storehouse
    case chameleon
    case americanToad
    case acme
    case demon
    case rainfall
    case doubleCanfield
    case variegatedCanfield
    case halfKlondike
    case vegasKlondike
    case casinoKlondike
    case trigon
    case thumbAndPouch
    case chinaman
    case whitehead
    case smokey
    case eastcliff
    case easthaven
    case westcliff
    case westhaven
    case gypsy
    case relaxedFreeCell
    case bakersGame
    case kingOnlyBakersGame
    case foreCell
    case eightOff
    case seahavenTowers
    case penguin
    case spiderette
    case willOTheWisp
    case simpleSimon
    case mrsMop
    case scorpion
    case wasp
    case relaxedSpider

    public var id: String { metadata.id }

    public var metadata: GameMetadata {
        switch self {
        case .klondike:
            GameMetadata(
                id: "klondike",
                name: "Klondike",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Deal seven columns, one more card in each. Build down by alternate color. Empty columns take a King. Foundations build up by suit from the Ace. Draw one card from the stock. The waste may be turned unlimited times.",
                decks: 1
            )
        case .klondikeDraw3:
            GameMetadata(
                id: "klondike-draw3",
                name: "Klondike (Draw 3)",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Klondike dealt the same way, but the stock turns three cards at a time. Only the top waste card is in play. The waste may be turned unlimited times.",
                decks: 1
            )
        case .freecell:
            GameMetadata(
                id: "freecell",
                name: "FreeCell",
                category: "FreeCell type",
                difficulty: .medium,
                rulesSummary: "All cards are dealt face up into eight columns. Four free cells each hold one card. Build down by alternate color. Move a sequence when the free cells and empty columns can hold it. Foundations build up by suit from the Ace. Any card may fill an empty column.",
                decks: 1
            )
        case .spider1:
            GameMetadata(
                id: "spider-1",
                name: "Spider (1 Suit)",
                category: "Spider type",
                difficulty: .easy,
                rulesSummary: "Two decks of Spades, ten columns. Build down regardless of suit. Only a same-suit sequence may move. A King-to-Ace run of one suit leaves the table. Deal a new row when no column is empty.",
                decks: 2
            )
        case .spider2:
            GameMetadata(
                id: "spider-2",
                name: "Spider (2 Suits)",
                category: "Spider type",
                difficulty: .medium,
                rulesSummary: "Spider played with Hearts and Spades. Build down by rank. Move only a same-suit sequence. Completed King-to-Ace suits are removed. Deal a row only when every column has a card.",
                decks: 2
            )
        case .spider4:
            GameMetadata(
                id: "spider-4",
                name: "Spider (4 Suits)",
                category: "Spider type",
                difficulty: .hard,
                rulesSummary: "Classic Spider with two full decks. Build down by rank and move only same-suit sequences. Eight completed suits win the game. The stock deals one card to every column.",
                decks: 2
            )
        case .yukon:
            GameMetadata(
                id: "yukon",
                name: "Yukon",
                category: "Yukon type",
                difficulty: .medium,
                rulesSummary: "Seven columns. The face-up card you grab brings every card on top of it, even when they are not in sequence. The grabbed card must build down by alternate color. Empty columns take a King. Foundations build up by suit from the Ace. There is no stock.",
                decks: 1
            )
        case .russianSolitaire, .moosehide, .odessa, .alaska, .roslin, .australianPatience, .outbackPatience,
             .tasmanianPatience, .canberra, .rawPrawn, .bimBom, .geoffrey, .queensland, .brisbane, .yukonCells,
             .russianCell, .doubleYukon, .doubleRussianSolitaire, .tripleYukon, .tripleRussianSolitaire,
             .quadrupleYukon, .russianSpider, .doubleRussianSpider, .chineseDiscipline, .chineseSolitaire,
             .queenie, .rushdike, .russianPoint, .yukonKings, .kiev, .dnieper, .sevastopol, .hawaiian, .yukonicPlague:
            YukonFamily.metadata(self)
        case .bakersDozen:
            GameMetadata(
                id: "bakers-dozen",
                name: "Baker's Dozen",
                category: "Baker's Dozen type",
                difficulty: .medium,
                rulesSummary: "Thirteen columns of four face-up cards. Kings are moved under the other cards in their column. Build down by rank, one card at a time. Empty columns stay empty. Foundations build up by suit from the Ace.",
                decks: 1
            )
        case .fan, .ceilingFan, .scotchPatience, .shamrocks, .shamrocksII, .laBelleLucie, .superFlowerGarden,
             .trefoil, .streetsAndAlleys, .beleagueredCastle, .citadel, .exiledKings, .fortress, .castlesInSpain,
             .goodMeasure, .spanishPatience, .portugueseSolitaire, .spanishPatienceII, .vineyard, .cruel,
             .relaxedCruel, .martha, .stewart, .bakersDozenTwo, .flowerGarden, .kingAlbert, .raglan,
             .relaxedRaglan, .brigade:
            OpenTableauFamily.metadata(self)
        case .fortyThieves:
            GameMetadata(
                id: "forty-thieves",
                name: "Forty Thieves",
                category: "Forty Thieves type",
                difficulty: .veryHard,
                rulesSummary: "Two decks, ten columns of four face-up cards. Build down by suit, one card at a time. Any card may fill an empty column. Eight foundations build up by suit from the Ace. Draw one card. No redeal.",
                decks: 2
            )
        case .busyAces, .limited, .waningMoon, .fortyAndEight, .famousFifty, .sixtyThieves, .eightyThieves,
             .express, .carnation, .thirtyNineSteps, .sanJuanHill, .corona, .deuces, .pluto, .josephine,
             .lucas, .napoleonsSquare, .courtyard, .marieRose, .malmaison, .bigCourtyard, .interchange,
             .unlimited, .tripleInterchange, .streets, .maria, .emperor, .roosevelt, .bigStreets, .numberTen,
             .rankAndFile, .numberTwelve, .tripleLine, .alternation, .zebra, .redAndBlack, .indian,
             .napoleonsFolly, .midshipman, .mumbai, .napoleonsExile, .doubleRail, .singleRail, .tripleRail,
             .finalBattle, .napoleonsShoulder, .breakwater, .littleForty, .waterloo, .diplomat, .ladyPalk,
             .congress, .rowsOfFour, .parliament, .mcclellan, .littleNapoleon, .quadrangle, .squadron,
             .cascade, .bigForty, .aliBaba, .cassim, .sanibel:
            FortyThievesFamily.metadata(self)
        case .canfield:
            GameMetadata(
                id: "canfield",
                name: "Canfield",
                category: "Canfield type",
                difficulty: .hard,
                rulesSummary: "The first card sets the foundation base. Thirteen cards form the reserve. Four tableau cards build down by alternate color, wrapping from Ace to King. Move one card, or a whole column when it is a proper sequence. Empty columns refill from the reserve. Draw three, with unlimited redeals.",
                decks: 1
            )
        case .superiorCanfield, .rainbow, .storehouse, .chameleon, .americanToad, .acme, .demon, .rainfall,
             .doubleCanfield, .variegatedCanfield:
            CanfieldFamily.metadata(self)
        case .halfKlondike:
            GameMetadata(
                id: "half-klondike",
                name: "Half Klondike",
                category: "Klondike type",
                difficulty: .easy,
                rulesSummary: "Klondike played on four columns. Build down by alternate color. Empty columns take a King. Foundations build up by suit from the Ace. Draw one card. The waste may be turned unlimited times.",
                decks: 1
            )
        case .vegasKlondike:
            GameMetadata(
                id: "vegas-klondike",
                name: "Vegas Klondike",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Klondike with a single pass through the stock. The score starts at minus the deck and pays 5 for every card built on a foundation. Build down by alternate color. Empty columns take a King. No redeal.",
                decks: 1
            )
        case .casinoKlondike:
            GameMetadata(
                id: "casino-klondike",
                name: "Casino Klondike",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Vegas scoring with two redeals, three passes in all. Build down by alternate color. Empty columns take a King. Foundations build up by suit from the Ace. Draw one card.",
                decks: 1
            )
        case .trigon:
            GameMetadata(
                id: "trigon",
                name: "Trigon",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Klondike dealt in the usual triangle. Build down by suit, and move a same-suit sequence. Empty columns take a King. Foundations build up by suit from the Ace. Draw one card. The waste may be turned unlimited times.",
                decks: 1
            )
        case .thumbAndPouch:
            GameMetadata(
                id: "thumb-and-pouch",
                name: "Thumb and Pouch",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Klondike dealt in the usual triangle. Build down by rank in any other suit, never the same suit. Any card may fill an empty column. Foundations build up by suit from the Ace. Draw one card. No redeal.",
                decks: 1
            )
        case .chinaman:
            GameMetadata(
                id: "chinaman",
                name: "Chinaman",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Thumb and Pouch dealt the same way, but the stock turns three cards and empty columns take a King. The waste may be turned once more, for two passes in all.",
                decks: 1
            )
        case .whitehead:
            GameMetadata(
                id: "whitehead",
                name: "Whitehead",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "All seven columns are dealt face up. Build down by color. Only a same-suit sequence may move. Any card may fill an empty column. Foundations build up by suit from the Ace. Draw one card. No redeal.",
                decks: 1
            )
        case .smokey:
            GameMetadata(
                id: "smokey",
                name: "Smokey",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Whitehead, except empty columns take a King and the waste may be turned twice more, for three passes in all.",
                decks: 1
            )
        case .eastcliff:
            GameMetadata(
                id: "eastcliff",
                name: "Eastcliff",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Seven columns of three cards, the last face up. Build down by alternate color. Any card may fill an empty column. Foundations build up by suit from the Ace. Draw one card. No redeal.",
                decks: 1
            )
        case .easthaven:
            GameMetadata(
                id: "easthaven",
                name: "Easthaven",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Eastcliff without a waste pile. The stock deals one face-up card onto every column, including an empty one. Build down by alternate color. Any card may fill an empty column. No redeal.",
                decks: 1
            )
        case .westcliff:
            GameMetadata(
                id: "westcliff",
                name: "Westcliff",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Ten columns of three cards, the last face up. Build down by alternate color. Any card may fill an empty column. Foundations build up by suit from the Ace, and a card placed there stays. Draw one card. No redeal.",
                decks: 1
            )
        case .westhaven:
            GameMetadata(
                id: "westhaven",
                name: "Westhaven",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Westcliff without a waste pile. The stock deals one face-up card onto every column. Foundations build up by suit from the Ace, and a card placed there stays. No redeal.",
                decks: 1
            )
        case .gypsy:
            GameMetadata(
                id: "gypsy",
                name: "Gypsy",
                category: "Gypsy type",
                difficulty: .medium,
                rulesSummary: "Two decks and eight columns of three cards, the last face up. Build down by alternate color. Any card may fill an empty column. Eight foundations build up by suit from the Ace. The stock deals one face-up card onto every column. No redeal.",
                decks: 2
            )
        case .relaxedFreeCell:
            GameMetadata(
                id: "relaxed-freecell",
                name: "Relaxed FreeCell",
                category: "FreeCell type",
                difficulty: .medium,
                rulesSummary: "FreeCell dealt the same way. Build down by alternate color, and move a whole sequence with no free-cell limit. Four free cells each hold one card. Any card may fill an empty column. Foundations build up by suit from the Ace.",
                decks: 1
            )
        case .bakersGame:
            GameMetadata(
                id: "bakers-game",
                name: "Baker's Game",
                category: "FreeCell type",
                difficulty: .hard,
                rulesSummary: "FreeCell dealt the same way. Build down by suit, and move a sequence only when the free cells and empty columns can hold it. Any card may fill an empty column. Foundations build up by suit from the Ace.",
                decks: 1
            )
        case .kingOnlyBakersGame:
            GameMetadata(
                id: "king-only-bakers-game",
                name: "King Only Baker's Game",
                category: "FreeCell type",
                difficulty: .hard,
                rulesSummary: "Baker's Game, except an empty column takes only a King. A sequence may be only one card longer than the number of empty free cells. Empty columns do not raise that limit.",
                decks: 1
            )
        case .foreCell:
            GameMetadata(
                id: "forecell",
                name: "ForeCell",
                category: "FreeCell type",
                difficulty: .medium,
                rulesSummary: "Eight columns of six face-up cards, and the four free cells start filled. Build down by alternate color. Empty columns take a King. A sequence may be only one card longer than the number of empty free cells.",
                decks: 1
            )
        case .eightOff:
            GameMetadata(
                id: "eight-off",
                name: "Eight Off",
                category: "FreeCell type",
                difficulty: .hard,
                rulesSummary: "Eight columns of six face-up cards. Eight free cells, four of them filled at the start. Build down by suit. Empty columns take a King. A sequence may be only one card longer than the number of empty free cells.",
                decks: 1
            )
        case .seahavenTowers:
            GameMetadata(
                id: "seahaven-towers",
                name: "Seahaven Towers",
                category: "FreeCell type",
                difficulty: .hard,
                rulesSummary: "Ten columns of five face-up cards. Four free cells, and the two middle cells start with a card. Build down by suit. Empty columns take a King. A sequence may be only one card longer than the number of empty free cells.",
                decks: 1
            )
        case .penguin:
            GameMetadata(
                id: "penguin",
                name: "Penguin",
                category: "FreeCell type",
                difficulty: .hard,
                rulesSummary: "The four cards of one rank are the base. Three start the foundations and the fourth is dealt into the tableau. Seven columns of seven face-up cards and seven empty free cells. Build down by suit, wrapping from Ace to King. An empty column takes the rank just below the base. Foundations build up by suit from the base and a card placed there stays.",
                decks: 1
            )
        case .spiderette:
            GameMetadata(
                id: "spiderette",
                name: "Spiderette",
                category: "Spider type",
                difficulty: .medium,
                rulesSummary: "One deck in a seven-column triangle, the last card of each column face up. Build down regardless of suit. Only a same-suit sequence may move. A King-to-Ace run of one suit leaves the table. Deal a new row when no column is empty.",
                decks: 1
            )
        case .willOTheWisp:
            GameMetadata(
                id: "will-o-the-wisp",
                name: "Will o' the Wisp",
                category: "Spider type",
                difficulty: .medium,
                rulesSummary: "Seven columns of three cards, the last face up. Build down regardless of suit. Only a same-suit sequence may move. A King-to-Ace run of one suit leaves the table. Deal a new row when no column is empty.",
                decks: 1
            )
        case .simpleSimon:
            GameMetadata(
                id: "simple-simon",
                name: "Simple Simon",
                category: "Spider type",
                difficulty: .hard,
                rulesSummary: "One deck, all face up: three columns of eight, then seven down to one. No stock. Build down regardless of suit. A sequence may change suit only as often as the empty columns allow, and an empty column does not count when the sequence moves there. A King-to-Ace run of one suit leaves the table.",
                decks: 1
            )
        case .mrsMop:
            GameMetadata(
                id: "mrs-mop",
                name: "Mrs. Mop",
                category: "Spider type",
                difficulty: .hard,
                rulesSummary: "Two decks dealt face up into thirteen columns of eight. No stock. Build down regardless of suit. Only a same-suit sequence may move. A King-to-Ace run of one suit leaves the table. Any card may fill an empty column.",
                decks: 2
            )
        case .scorpion:
            GameMetadata(
                id: "scorpion",
                name: "Scorpion",
                category: "Spider type",
                difficulty: .hard,
                rulesSummary: "The first four columns have three face-down cards. Every column then has four face-up cards, and three cards remain in the stock. Build down by suit. Moving a face-up card takes every card above it. Empty columns take a King. A King-to-Ace run of one suit leaves the table. The stock deals one face-up card onto each column it can reach.",
                decks: 1
            )
        case .wasp:
            GameMetadata(
                id: "wasp",
                name: "Wasp",
                category: "Spider type",
                difficulty: .hard,
                rulesSummary: "Scorpion, except any card may fill an empty column. Build down by suit, and moving a face-up card takes every card above it. A King-to-Ace run of one suit leaves the table.",
                decks: 1
            )
        case .relaxedSpider:
            GameMetadata(
                id: "relaxed-spider",
                name: "Relaxed Spider",
                category: "Spider type",
                difficulty: .medium,
                rulesSummary: "Spider with four suits. The stock deals one face-up card onto every column it can reach, including an empty column, and it may deal a short row when the stock is smaller than the tableau.",
                decks: 2
            )
        }
    }

    var cardCount: Int { spec.resolvedDecks * 52 }

    var spec: TableauSpec {
        switch self {
        case .klondike:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: -1,
                build: .alternate, group: .run, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondike
            )
        case .klondikeDraw3:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 3, hasStock: true, hasWaste: true, maxRounds: -1,
                build: .alternate, group: .run, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondike
            )
        case .freecell:
            TableauSpec(
                columns: 8, freeCells: 4, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 0, hasStock: false, hasWaste: false, maxRounds: 1,
                build: .alternate, group: .freeCell, empty: .any, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .freecell
            )
        case .spider1:
            spiderSpec(suits: 1)
        case .spider2:
            spiderSpec(suits: 2)
        case .spider4:
            spiderSpec(suits: 4)
        case .yukon:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 0, hasStock: false, hasWaste: false, maxRounds: 1,
                build: .alternate, group: .yukon, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .yukon
            )
        case .russianSolitaire, .moosehide, .odessa, .alaska, .roslin, .australianPatience, .outbackPatience,
             .tasmanianPatience, .canberra, .rawPrawn, .bimBom, .geoffrey, .queensland, .brisbane, .yukonCells,
             .russianCell, .doubleYukon, .doubleRussianSolitaire, .tripleYukon, .tripleRussianSolitaire,
             .quadrupleYukon, .russianSpider, .doubleRussianSpider, .chineseDiscipline, .chineseSolitaire,
             .queenie, .rushdike, .russianPoint, .yukonKings, .kiev, .dnieper, .sevastopol, .hawaiian, .yukonicPlague:
            YukonFamily.spec(self)
        case .bakersDozen:
            TableauSpec(
                columns: 13, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 0, hasStock: false, hasWaste: false, maxRounds: 1,
                build: .anySuit, group: .single, empty: .none, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .bakersDozen
            )
        case .fan, .ceilingFan, .scotchPatience, .shamrocks, .shamrocksII, .laBelleLucie, .superFlowerGarden,
             .trefoil, .streetsAndAlleys, .beleagueredCastle, .citadel, .exiledKings, .fortress, .castlesInSpain,
             .goodMeasure, .spanishPatience, .portugueseSolitaire, .spanishPatienceII, .vineyard, .cruel,
             .relaxedCruel, .martha, .stewart, .bakersDozenTwo, .flowerGarden, .kingAlbert, .raglan,
             .relaxedRaglan, .brigade:
            OpenTableauFamily.spec(self)
        case .fortyThieves:
            TableauSpec(
                columns: 10, freeCells: 0, reserves: 0, foundations: 8, foundationCopies: 2,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: 1,
                build: .sameSuit, group: .single, empty: .any, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .fortyThieves
            )
        case .busyAces, .limited, .waningMoon, .fortyAndEight, .famousFifty, .sixtyThieves, .eightyThieves,
             .express, .carnation, .thirtyNineSteps, .sanJuanHill, .corona, .deuces, .pluto, .josephine,
             .lucas, .napoleonsSquare, .courtyard, .marieRose, .malmaison, .bigCourtyard, .interchange,
             .unlimited, .tripleInterchange, .streets, .maria, .emperor, .roosevelt, .bigStreets, .numberTen,
             .rankAndFile, .numberTwelve, .tripleLine, .alternation, .zebra, .redAndBlack, .indian,
             .napoleonsFolly, .midshipman, .mumbai, .napoleonsExile, .doubleRail, .singleRail, .tripleRail,
             .finalBattle, .napoleonsShoulder, .breakwater, .littleForty, .waterloo, .diplomat, .ladyPalk,
             .congress, .rowsOfFour, .parliament, .mcclellan, .littleNapoleon, .quadrangle, .squadron,
             .cascade, .bigForty, .aliBaba, .cassim, .sanibel:
            FortyThievesFamily.spec(self)
        case .canfield:
            TableauSpec(
                columns: 4, freeCells: 0, reserves: 1, foundations: 4, foundationCopies: 1,
                drawCount: 3, hasStock: true, hasWaste: true, maxRounds: -1,
                build: .alternate, group: .canfield, empty: .any, wrap: true,
                spiderRemove: false, autoFillReserve: true, moveOffFoundation: true, deal: .canfield
            )
        case .superiorCanfield, .rainbow, .storehouse, .chameleon, .americanToad, .acme, .demon, .rainfall,
             .doubleCanfield, .variegatedCanfield:
            CanfieldFamily.spec(self)
        case .halfKlondike:
            klondikeSpec(columns: 4, drawCount: 1, maxRounds: -1)
        case .vegasKlondike:
            klondikeSpec(columns: 7, drawCount: 1, maxRounds: 1, score: .casino)
        case .casinoKlondike:
            klondikeSpec(columns: 7, drawCount: 1, maxRounds: 3, score: .casino)
        case .trigon:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: -1,
                build: .sameSuit, group: .run, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondike
            )
        case .thumbAndPouch:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: 1,
                build: .otherSuit, group: .run, empty: .any, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondike
            )
        case .chinaman:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 3, hasStock: true, hasWaste: true, maxRounds: 2,
                build: .otherSuit, group: .run, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondike
            )
        case .whitehead:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: 1,
                build: .sameColor, group: .sameSuitRun, empty: .any, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondikeFaceUp
            )
        case .smokey:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: 3,
                build: .sameColor, group: .sameSuitRun, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondikeFaceUp
            )
        case .eastcliff:
            rowSpec(columns: 7, waste: true, moveOffFoundation: true)
        case .easthaven:
            rowSpec(columns: 7, waste: false, moveOffFoundation: true)
        case .westcliff:
            rowSpec(columns: 10, waste: true, moveOffFoundation: false)
        case .westhaven:
            rowSpec(columns: 10, waste: false, moveOffFoundation: false)
        case .gypsy:
            TableauSpec(
                columns: 8, freeCells: 0, reserves: 0, foundations: 8, foundationCopies: 2,
                drawCount: 1, hasStock: true, hasWaste: false, maxRounds: 1,
                build: .alternate, group: .run, empty: .any, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true,
                deal: .fixedRows(faceDown: 2), stock: .dealRow
            )
        case .relaxedFreeCell:
            cellSpec(build: .alternate, group: .run, empty: .any, deal: .freecell)
        case .bakersGame:
            cellSpec(build: .sameSuit, group: .freeCell, empty: .any, deal: .freecell)
        case .kingOnlyBakersGame:
            cellSpec(build: .sameSuit, group: .cellRun, empty: .kings, deal: .freecell)
        case .foreCell:
            cellSpec(
                build: .alternate, group: .cellRun, empty: .kings,
                deal: .rowsThenCells(rows: 6, cells: [0, 1, 2, 3])
            )
        case .eightOff:
            cellSpec(
                columns: 8, freeCells: 8,
                build: .sameSuit, group: .cellRun, empty: .kings,
                deal: .rowsThenCells(rows: 6, cells: [0, 2, 4, 6])
            )
        case .seahavenTowers:
            cellSpec(
                columns: 10, freeCells: 4,
                build: .sameSuit, group: .cellRun, empty: .kings,
                deal: .rowsThenCells(rows: 5, cells: [1, 2])
            )
        case .penguin:
            cellSpec(
                columns: 7, freeCells: 7,
                build: .sameSuit, group: .run, empty: .belowBase,
                deal: .penguin, wrap: true, moveOffFoundation: false
            )
        case .spiderette:
            smallSpider(columns: 7, group: .sameSuitRun, empty: .any, deal: .klondike, stock: .spider, hasStock: true)
        case .willOTheWisp:
            smallSpider(
                columns: 7, group: .sameSuitRun, empty: .any,
                deal: .fixedRows(faceDown: 2), stock: .spider, hasStock: true
            )
        case .simpleSimon:
            smallSpider(columns: 10, group: .simon, empty: .any, deal: .simpleSimon, stock: .none, hasStock: false)
        case .mrsMop:
            TableauSpec(
                columns: 13, freeCells: 0, reserves: 0, foundations: 8, foundationCopies: 1,
                drawCount: 0, hasStock: false, hasWaste: false, maxRounds: 1,
                build: .anySuit, group: .sameSuitRun, empty: .any, wrap: false,
                spiderRemove: true, autoFillReserve: false, moveOffFoundation: false,
                deal: .openRows(8), stock: .none
            )
        case .scorpion:
            smallSpider(columns: 7, group: .yukon, build: .sameSuit, empty: .kings, deal: .scorpion, stock: .dealRow, hasStock: true)
        case .wasp:
            smallSpider(columns: 7, group: .yukon, build: .sameSuit, empty: .any, deal: .scorpion, stock: .dealRow, hasStock: true)
        case .relaxedSpider:
            spiderSpec(suits: 4, stock: .dealRow)
        }
    }

    /// One-deck Spider relatives. Foundations receive the four completed suits.
    private func smallSpider(
        columns: Int,
        group: TableauSpec.Group,
        build: TableauSpec.Build = .anySuit,
        empty: TableauSpec.EmptyPolicy,
        deal: TableauSpec.Deal,
        stock: TableauSpec.StockPlay,
        hasStock: Bool
    ) -> TableauSpec {
        TableauSpec(
            columns: columns, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
            drawCount: 1, hasStock: hasStock, hasWaste: false, maxRounds: 1,
            build: build, group: group, empty: empty, wrap: false,
            spiderRemove: true, autoFillReserve: false, moveOffFoundation: false,
            deal: deal, stock: stock
        )
    }

    private func cellSpec(
        columns: Int = 8,
        freeCells: Int = 4,
        build: TableauSpec.Build,
        group: TableauSpec.Group,
        empty: TableauSpec.EmptyPolicy,
        deal: TableauSpec.Deal,
        wrap: Bool = false,
        moveOffFoundation: Bool = true
    ) -> TableauSpec {
        TableauSpec(
            columns: columns, freeCells: freeCells, reserves: 0, foundations: 4, foundationCopies: 1,
            drawCount: 0, hasStock: false, hasWaste: false, maxRounds: 1,
            build: build, group: group, empty: empty, wrap: wrap,
            spiderRemove: false, autoFillReserve: false, moveOffFoundation: moveOffFoundation,
            deal: deal, stock: .none
        )
    }

    private func klondikeSpec(columns: Int, drawCount: Int, maxRounds: Int, score: TableauSpec.ScoreStyle = .foundations) -> TableauSpec {
        TableauSpec(
            columns: columns, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
            drawCount: drawCount, hasStock: true, hasWaste: true, maxRounds: maxRounds,
            build: .alternate, group: .run, empty: .kings, wrap: false,
            spiderRemove: false, autoFillReserve: false, moveOffFoundation: true,
            deal: .klondike, score: score
        )
    }

    /// Eastcliff shape: two face-down rows and one face-up row.
    private func rowSpec(columns: Int, waste: Bool, moveOffFoundation: Bool) -> TableauSpec {
        TableauSpec(
            columns: columns, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
            drawCount: 1, hasStock: true, hasWaste: waste, maxRounds: 1,
            build: .alternate, group: .run, empty: .any, wrap: false,
            spiderRemove: false, autoFillReserve: false, moveOffFoundation: moveOffFoundation,
            deal: .fixedRows(faceDown: 2), stock: waste ? .waste : .dealRow
        )
    }

    private func spiderSpec(suits: Int, stock: TableauSpec.StockPlay = .spider) -> TableauSpec {
        TableauSpec(
            columns: 10, freeCells: 0, reserves: 0, foundations: 8, foundationCopies: 1,
            drawCount: 1, hasStock: true, hasWaste: false, maxRounds: 1,
            build: .anySuit, group: .sameSuitRun, empty: .any, wrap: false,
            spiderRemove: true, autoFillReserve: false, moveOffFoundation: false,
            deal: .spider, stock: stock, spiderSuits: suits
        )
    }

    var layout: LayoutMap {
        spec.makeLayout().layout
    }
}

/// Which columns receive the next card of a scripted deal.
enum DealSpan: Sendable, Equatable {
    case all
    /// `start..<columnCount`.
    case from(Int)
    /// The first `count` columns.
    case prefix(Int)
    /// `start..<end`.
    case range(Int, Int)
    case indices([Int])

    func indexes(columnCount: Int) -> [Int] {
        let limit = max(columnCount, 0)
        switch self {
        case .all:
            return Array(0..<limit)
        case .from(let start):
            return Array(min(max(start, 0), limit)..<limit)
        case .prefix(let count):
            return Array(0..<min(max(count, 0), limit))
        case .range(let start, let end):
            let lower = min(max(start, 0), limit)
            let upper = min(max(end, lower), limit)
            return Array(lower..<upper)
        case .indices(let values):
            return values.filter { $0 >= 0 && $0 < limit }
        }
    }
}

/// One pass of a scripted deal. `times` repeats the same row.
struct DealStep: Sendable, Equatable {
    enum Target: Sendable, Equatable {
        case columns(DealSpan)
        case reserve(Int)
        case freeCell(Int)
    }

    var target: Target
    var faceUp: Bool
    var times: Int
    var reverse: Bool

    init(_ target: Target, faceUp: Bool, times: Int = 1, reverse: Bool = false) {
        self.target = target
        self.faceUp = faceUp
        self.times = times
        self.reverse = reverse
    }

    static func columns(_ span: DealSpan, faceUp: Bool, times: Int = 1, reverse: Bool = false) -> DealStep {
        DealStep(.columns(span), faceUp: faceUp, times: times, reverse: reverse)
    }

    static func reserve(_ index: Int, faceUp: Bool, times: Int = 1) -> DealStep {
        DealStep(.reserve(index), faceUp: faceUp, times: times)
    }

    static func freeCell(_ index: Int, faceUp: Bool, times: Int = 1) -> DealStep {
        DealStep(.freeCell(index), faceUp: faceUp, times: times)
    }
}

struct TableauSpec: Sendable, Equatable {
    enum Build: Sendable, Equatable { case alternate, sameSuit, anySuit, sameColor, otherSuit }
    enum Group: Sendable, Equatable { case run, sameSuitRun, yukon, freeCell, cellRun, canfield, single, simon }
    enum EmptyPolicy: Sendable, Equatable { case any, kings, none, belowBase, waste }
    enum Deal: Sendable, Equatable {
        case klondike
        /// Klondike triangle with every card face up. Whitehead deals this way.
        case klondikeFaceUp
        /// `faceDown` full rows, then one face-up row. Eastcliff, Easthaven, and Gypsy.
        case fixedRows(faceDown: Int)
        case freecell
        /// Face-up rows on every column, then one card on each listed free cell. ForeCell, Eight Off, Seahaven.
        case rowsThenCells(rows: Int, cells: [Int])
        /// Four cards of the top rank move to the top of the deck. Three open the foundations.
        case penguin
        /// Every card face up, `rows` on every column. Mrs. Mop deals eight.
        case openRows(Int)
        /// Simple Simon: face-up cards on the first 9, 8, 7, 6, 5, 4, and 3 columns, then one on every column.
        case simpleSimon
        /// Scorpion and Wasp: three passes covering four columns face down, three passes face up, then one face-up row.
        case scorpion
        case yukon
        case spider
        case fortyThieves
        case bakersDozen
        case canfield
        /// Aces are already on the foundations. Each later card builds there when it fits, or else fills the next column.
        case citadel
        /// Rows described in deal order. A short last row stops when the deck runs out.
        case script([DealStep])
    }
    /// How a click on the stock behaves after the opening deal.
    enum StockPlay: Sendable, Equatable {
        case waste
        case dealRow
        case spider
        case none
        /// Gather the tableau, shuffle, and deal piles of three. La Belle Lucie.
        case fanRedeal
        /// Gather the tableau without shuffling and deal packs of four. Cruel.
        case cruelRedeal
    }
    enum ScoreStyle: Sendable, Equatable {
        /// One point for each card on a foundation.
        case foundations
        /// Vegas: the deck is bought for its length, and each foundation card pays 5.
        case casino
    }
    /// Down only, or either neighboring rank. `wrap` still decides whether Ace meets King.
    enum RankDirection: Sendable, Equatable { case down, either }
    /// Foundations hold every card, or each occupied column is one thirteen-card run.
    enum Win: Sendable, Equatable { case foundations, sequences }
    /// Same-suit foundations, or alternate-color foundations that accept any suit.
    enum FoundationBuild: Sendable, Equatable {
        case suit
        /// Any suit may start a foundation. Red and Black.
        case alternateColor
        /// The Ace must match the foundation's suit. Later cards alternate color. Scotch Patience.
        case alternateFromSuit
    }
    /// What an empty foundation accepts, and whether those cards are dealt there at the start.
    enum FoundationBase: Sendable, Equatable {
        case ace
        /// Every card of this rank is dealt onto the foundations before the tableau.
        case dealt(Rank)
        /// Empty foundations accept only this rank. The cards stay in the deal.
        case required(Rank)
        /// After the opening waste, the next stock card sets the base and is placed on its foundation.
        case nextStockCard
    }

    var columns: Int
    var freeCells: Int
    var reserves: Int
    var foundations: Int
    var foundationCopies: Int
    var drawCount: Int
    var hasStock: Bool
    var hasWaste: Bool
    var maxRounds: Int
    var build: Build
    var group: Group
    var empty: EmptyPolicy
    var wrap: Bool
    var spiderRemove: Bool
    var autoFillReserve: Bool
    var moveOffFoundation: Bool
    var deal: Deal
    var stock: StockPlay = .waste
    var score: ScoreStyle = .foundations
    var spiderSuits: Int = 4
    /// Zero means one deck, or two when the layout has more than four foundations. Spider keeps its own packs.
    var decks: Int = 0
    var direction: RankDirection = .down
    var win: Win = .foundations
    /// An emptied column takes the waste card, dealing from the stock first when the waste is empty.
    var fillEmptyFromWaste: Bool = false
    var foundationBuild: FoundationBuild = .suit
    var foundationBase: FoundationBase = .ace
    /// Zero means a tableau pile has no cap. Shamrocks holds three.
    var maxCards: Int = 0
    /// An empty column accepts one card even when a sequence could move elsewhere. Martha.
    var singleOnEmpty: Bool = false
    /// After the deal, move every King in a column under the other cards. Baker's Dozen.
    var buryKings: Bool = false
    /// Lift this many Aces from the end of the deck onto their foundations before the rows. Zero skips it.
    var dealtAces: Int = 0
    /// Cards dealt into the Canfield reserve. Zero keeps the classic thirteen.
    var reserveCards: Int = 0
    /// Every reserve card is face up. Superior Canfield and American Toad.
    var reserveFaceUp: Bool = false

    var resolvedDecks: Int {
        if decks > 0 { return decks }
        if deal == .spider { return 2 }
        return foundations > 4 ? 2 : 1
    }

    func makeDeck() -> [Card] {
        if deal == .spider {
            return Deck.spider(suitCount: spiderSuits)
        }
        return Deck.standard(copies: resolvedDecks)
    }

    var suitMatch: RulePrimitives.SuitMatch {
        switch build {
        case .alternate: .alternateColor
        case .sameSuit: .sameSuit
        case .anySuit: .anySuit
        case .sameColor: .sameColor
        case .otherSuit: .otherSuit
        }
    }

    func makeLayout() -> (piles: [Pile], layout: LayoutMap) {
        var piles: [Pile] = []
        func add(_ kind: PileKind, _ label: String, suit: Suit? = nil) -> Int {
            let id = piles.count
            piles.append(Pile(id: id, kind: kind, label: label, suit: suit))
            return id
        }
        let talon = [add(.talon, "Stock")]
        let waste = [add(.waste, "Waste")]
        var cells: [Int] = []
        for index in 0..<freeCells {
            cells.append(add(.freeCell, "Free Cell \(index + 1)"))
        }
        var reserveIDs: [Int] = []
        for index in 0..<reserves {
            let label = reserves == 1 ? "Reserve" : "Reserve \(index + 1)"
            reserveIDs.append(add(.reserve, label))
        }
        var foundationIDs: [Int] = []
        for index in 0..<foundations {
            let suit = (spiderRemove || foundationBuild == .alternateColor)
                ? nil
                : Suit(rawValue: index / max(1, foundationCopies))
            let label = suit.map { "Foundation \($0.name)" } ?? "Foundation \(index + 1)"
            foundationIDs.append(add(.foundation, label, suit: suit))
        }
        var columnsIDs: [Int] = []
        for index in 0..<columns {
            columnsIDs.append(add(.tableau, "Column \(index + 1)"))
        }
        let layout = LayoutMap(
            talon: talon,
            waste: waste,
            foundations: foundationIDs,
            tableau: columnsIDs,
            freeCells: cells,
            reserves: reserveIDs
        )
        return (piles, layout)
    }
}
