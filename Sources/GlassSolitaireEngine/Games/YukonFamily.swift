import Foundation

/// Yukon, Russian Solitaire, and their relatives, following the standard published rules of each game.
/// A face-up card brings every card above it. Only the grabbed card has to match the build.
enum YukonFamily {
    static func metadata(_ variant: TableauVariant) -> GameMetadata {
        switch variant {
        case .russianSolitaire:
            return entry("russian-solitaire", "Russian Solitaire", .medium, 1,
                "Yukon dealt the same way. Build down by suit. The face-up card you grab brings every card above it. Empty columns take a King. Foundations build up by suit from the Ace, and a card placed there stays. There is no stock.")
        case .moosehide:
            return entry("moosehide", "Moosehide", .hard, 1,
                "Yukon dealt the same way. Build down in any suit but the same. The grabbed card brings every face-up card above it. Empty columns take a King. Foundations build up by suit from the Ace, and a card placed there stays. There is no stock.")
        case .odessa:
            return entry("odessa", "Odessa", .medium, 1,
                "Russian Solitaire on a different deal: three face-down rows, two face-up rows, two extra face-up cards on the middle five columns, then one face-up card on every column. Build down by suit. Empty columns take a King. There is no stock.")
        case .alaska:
            return entry("alaska", "Alaska", .medium, 1,
                "Russian Solitaire that builds up or down by suit, without wrapping past the Ace or the King. The grabbed card brings every face-up card above it. Empty columns take a King. Foundations build up by suit from the Ace, and a card placed there stays. There is no stock.")
        case .roslin:
            return entry("roslin", "Roslin", .hard, 1,
                "Yukon that builds up or down by alternate color, without wrapping. The grabbed card brings every face-up card above it. Empty columns take a King. Foundations build up by suit from the Ace, and a card placed there stays. There is no stock.")
        case .australianPatience:
            return entry("australian-patience", "Australian Patience", .medium, 1,
                "Four face-up cards on each of seven columns. Build down by suit, and the grabbed card brings every face-up card above it. Empty columns take a King. Foundations build up by suit from the Ace. Draw one card. No redeal.")
        case .outbackPatience:
            return entry("outback-patience", "Outback Patience", .medium, 2,
                "Two decks and eight columns of seven face-up cards. Build down by suit, and the grabbed card brings every face-up card above it. Empty columns take a King. Eight foundations build up by suit from the Ace. Draw one card. No redeal.")
        case .tasmanianPatience:
            return entry("tasmanian-patience", "Tasmanian Patience", .medium, 1,
                "Australian Patience, except the stock turns three cards and the waste may be turned unlimited times. Build down by suit. Empty columns take a King.")
        case .canberra:
            return entry("canberra", "Canberra", .medium, 1,
                "Australian Patience with one redeal, two passes in all. Build down by suit. Empty columns take a King. Draw one card.")
        case .rawPrawn:
            return entry("raw-prawn", "Raw Prawn", .medium, 1,
                "Australian Patience, except any card may fill an empty column. Build down by suit. Draw one card. No redeal.")
        case .bimBom:
            return entry("bim-bom", "Bim Bom", .medium, 2,
                "Two decks and eight columns of five face-up cards. Build down by suit, and the grabbed card brings every face-up card above it. Any card may fill an empty column. Eight foundations build up by suit from the Ace. Draw one card. No redeal.")
        case .geoffrey:
            return entry("geoffrey", "Geoffrey", .hard, 1,
                "Eight columns. The first four hold seven face-up cards. The last four hold four face-down cards under two face-up cards. Build down by suit. The grabbed card brings every face-up card above it. Empty columns take a King. There is no stock.")
        case .queensland:
            return entry("queensland", "Queensland", .medium, 1,
                "A Yukon triangle of face-down cards, four face-up rows, and the last three cards on the first columns. Build down by suit. Any card may fill an empty column. Foundations build up by suit from the Ace, and a card placed there stays. There is no stock.")
        case .brisbane:
            return entry("brisbane", "Brisbane", .medium, 1,
                "Queensland's deal. Build down by rank, in any suit. The grabbed card brings every face-up card above it. Any card may fill an empty column. There is no stock.")
        case .yukonCells:
            return entry("yukon-cells", "Yukon Cells", .medium, 1,
                "Yukon with two free cells. Each cell holds one card. Build down by alternate color, and the grabbed card brings every face-up card above it. Empty columns take a King. There is no stock.")
        case .russianCell:
            return entry("russian-cell", "Russian Cell", .medium, 1,
                "Yukon Cells built down by suit. Two free cells hold one card each. The grabbed card brings every face-up card above it. Empty columns take a King. There is no stock.")
        case .doubleYukon:
            return entry("double-yukon", "Double Yukon", .medium, 2,
                "Two decks and ten columns. Build down by alternate color, and the grabbed card brings every face-up card above it. Empty columns take a King. Eight foundations build up by suit from the Ace, and a card placed there stays. There is no stock.")
        case .doubleRussianSolitaire:
            return entry("double-russian-solitaire", "Double Russian Solitaire", .medium, 2,
                "Double Yukon built down by suit. Empty columns take a King. Eight foundations. There is no stock.")
        case .tripleYukon:
            return entry("triple-yukon", "Triple Yukon", .hard, 3,
                "Three decks and thirteen columns. Build down by alternate color in the Yukon way. Empty columns take a King. Twelve foundations. There is no stock.")
        case .tripleRussianSolitaire:
            return entry("triple-russian-solitaire", "Triple Russian Solitaire", .hard, 3,
                "Triple Yukon built down by suit. Empty columns take a King. Twelve foundations. There is no stock.")
        case .quadrupleYukon:
            return entry("quadruple-yukon", "Quadruple Yukon", .hard, 4,
                "Four decks and sixteen columns. Build down by alternate color in the Yukon way. Empty columns take a King. Sixteen foundations. There is no stock.")
        case .russianSpider:
            return entry("russian-spider", "Russian Spider", .medium, 1,
                "Yukon's deal. Build down by suit, and moving a face-up card takes every card above it. A King-to-Ace run of one suit leaves the table. Empty columns take a King. There is no stock.",
                category: "Spider type")
        case .doubleRussianSpider:
            return entry("double-russian-spider", "Double Russian Spider", .medium, 2,
                "Two decks and ten columns, dealt like Double Yukon. Build down by suit in the Yukon way. A King-to-Ace run of one suit leaves the table. Empty columns take a King. Eight completed suits win.",
                category: "Spider type")
        case .chineseDiscipline:
            return entry("chinese-discipline", "Chinese Discipline", .medium, 1,
                "Seven columns mix face-up and face-down cards, and three cards remain in the stock. Build down by alternate color in the Yukon way. Empty columns take a King. The stock deals one face-up card onto every column.")
        case .chineseSolitaire:
            return entry("chinese-solitaire", "Chinese Solitaire", .medium, 1,
                "Chinese Discipline, except any card may fill an empty column. The stock deals one face-up card onto every column.")
        case .queenie:
            return entry("queenie", "Queenie", .medium, 1,
                "A face-up triangle on seven columns, with the rest of the deck in the stock. Build down by alternate color in the Yukon way. Empty columns take a King. The stock deals one face-up card onto every column.")
        case .rushdike:
            return entry("rushdike", "Rushdike", .medium, 1,
                "A face-down triangle with the last card of each column face up. Build down by suit in the Yukon way. Empty columns take a King. The stock deals one face-up card onto every column.")
        case .russianPoint:
            return entry("russian-point", "Russian Point", .medium, 1,
                "A face-down diamond and one face-up row, with the rest of the deck in the stock. Build down by suit in the Yukon way. Empty columns take a King. The stock deals one face-up card onto every column.")
        case .yukonKings:
            return entry("yukon-kings", "Yukon Kings", .medium, 1,
                "Yukon's deal and building, with no foundations. Assemble four columns of thirteen cards, King down to Ace, in alternate colors. Empty columns take a King. The other columns may be empty.")
        case .kiev:
            return entry("kiev", "Kiev", .medium, 1,
                "Three face-down rows and one face-up row. Build down by suit in the Yukon way. Any card may fill an empty column. A King-to-Ace run of one suit leaves the table. The stock deals one face-up card onto every column.",
                category: "Spider type")
        case .dnieper:
            return entry("dnieper", "Dnieper", .medium, 1,
                "Kiev, and the tableau wraps from Ace onto King. Build down by suit. Any card may fill an empty column. A King-to-Ace run of one suit leaves the table. The stock deals a row.",
                category: "Spider type")
        case .sevastopol:
            return entry("sevastopol", "Sevastopol", .medium, 1,
                "Two face-down rows, one extra face-down card on columns two, four, and six, then one face-up row. Build down by suit in the Yukon way. Any card may fill an empty column. A completed suit leaves the table. The stock deals a row.",
                category: "Spider type")
        case .hawaiian:
            return entry("hawaiian", "Hawaiian", .medium, 2,
                "Two decks. Fifty-four cards start in the reserve and five face-up cards sit on each of ten columns. Only the top reserve card plays. Build down by alternate color in the Yukon way. Any card may fill an empty column. Eight foundations.")
        case .yukonicPlague:
            return entry("yukonic-plague", "Yukonic Plague", .medium, 1,
                "Thirteen cards in the reserve, and only the top one plays. The seven columns mix face-down and face-up cards. Build down by alternate color in the Yukon way. Empty columns take a King. There is no stock.")
        default:
            preconditionFailure("Not a Yukon-family game")
        }
    }

    static func spec(_ variant: TableauVariant) -> TableauSpec {
        switch variant {
        case .russianSolitaire:
            return layout(columns: 7, build: .sameSuit, deal: .yukon)
        case .moosehide:
            return layout(columns: 7, build: .otherSuit, deal: .yukon)
        case .odessa:
            return layout(columns: 7, build: .sameSuit, deal: odessaDeal())
        case .alaska:
            return layout(columns: 7, build: .sameSuit, direction: .either, deal: .yukon)
        case .roslin:
            return layout(columns: 7, build: .alternate, direction: .either, deal: .yukon)
        case .australianPatience:
            return layout(columns: 7, build: .sameSuit, waste: true, drawCount: 1, maxRounds: 1, stock: .waste, moveOffFoundation: true, deal: openRows(4))
        case .outbackPatience:
            return layout(columns: 8, decks: 2, build: .sameSuit, waste: true, drawCount: 1, maxRounds: 1, stock: .waste, moveOffFoundation: true, deal: openRows(7))
        case .tasmanianPatience:
            return layout(columns: 7, build: .sameSuit, waste: true, drawCount: 3, maxRounds: -1, stock: .waste, moveOffFoundation: true, deal: openRows(4))
        case .canberra:
            return layout(columns: 7, build: .sameSuit, waste: true, drawCount: 1, maxRounds: 2, stock: .waste, moveOffFoundation: true, deal: openRows(4))
        case .rawPrawn:
            return layout(columns: 7, build: .sameSuit, empty: .any, waste: true, drawCount: 1, maxRounds: 1, stock: .waste, moveOffFoundation: true, deal: openRows(4))
        case .bimBom:
            return layout(columns: 8, decks: 2, build: .sameSuit, empty: .any, waste: true, drawCount: 1, maxRounds: 1, stock: .waste, moveOffFoundation: true, deal: openRows(5))
        case .geoffrey:
            return layout(columns: 8, build: .sameSuit, deal: geoffreyDeal())
        case .queensland:
            return layout(columns: 7, build: .sameSuit, empty: .any, deal: queenslandDeal())
        case .brisbane:
            return layout(columns: 7, build: .anySuit, empty: .any, deal: queenslandDeal())
        case .yukonCells:
            return layout(columns: 7, freeCells: 2, build: .alternate, deal: .yukon)
        case .russianCell:
            return layout(columns: 7, freeCells: 2, build: .sameSuit, deal: .yukon)
        case .doubleYukon:
            return layout(columns: 10, decks: 2, build: .alternate, deal: buriedFan(starts: 1..<9, faceUpRows: 6))
        case .doubleRussianSolitaire:
            return layout(columns: 10, decks: 2, build: .sameSuit, deal: buriedFan(starts: 1..<9, faceUpRows: 6))
        case .tripleYukon:
            return layout(columns: 13, decks: 3, build: .alternate, deal: buriedFan(starts: 1..<13, faceUpRows: 6))
        case .tripleRussianSolitaire:
            return layout(columns: 13, decks: 3, build: .sameSuit, deal: buriedFan(starts: 1..<13, faceUpRows: 6))
        case .quadrupleYukon:
            return layout(columns: 16, decks: 4, build: .alternate, deal: quadrupleDeal())
        case .russianSpider:
            return layout(columns: 7, build: .sameSuit, spider: true, deal: .yukon)
        case .doubleRussianSpider:
            return layout(columns: 10, decks: 2, build: .sameSuit, spider: true, deal: buriedFan(starts: 1..<9, faceUpRows: 6))
        case .chineseDiscipline:
            return layout(columns: 7, build: .alternate, stock: .dealRow, deal: chineseDeal())
        case .chineseSolitaire:
            return layout(columns: 7, build: .alternate, empty: .any, stock: .dealRow, deal: chineseDeal())
        case .queenie:
            return layout(columns: 7, build: .alternate, stock: .dealRow, deal: triangle(columns: 7, buriedFaceUp: true, reverse: true))
        case .rushdike:
            return layout(columns: 7, build: .sameSuit, stock: .dealRow, deal: triangle(columns: 7, buriedFaceUp: false, reverse: true))
        case .russianPoint:
            return layout(columns: 7, build: .sameSuit, stock: .dealRow, deal: russianPointDeal())
        case .yukonKings:
            return layout(columns: 7, build: .alternate, win: .sequences, deal: .yukon)
        case .kiev:
            return layout(columns: 7, build: .sameSuit, empty: .any, spider: true, stock: .dealRow, deal: kievDeal())
        case .dnieper:
            return layout(columns: 7, build: .sameSuit, empty: .any, wrap: true, spider: true, stock: .dealRow, deal: kievDeal())
        case .sevastopol:
            return layout(columns: 7, build: .sameSuit, empty: .any, spider: true, stock: .dealRow, deal: sevastopolDeal())
        case .hawaiian:
            return layout(columns: 10, decks: 2, reserves: 1, build: .alternate, empty: .any, moveOffFoundation: true, deal: hawaiianDeal())
        case .yukonicPlague:
            return layout(columns: 7, reserves: 1, build: .alternate, deal: yukonicDeal())
        default:
            preconditionFailure("Not a Yukon-family game")
        }
    }

    private static func entry(
        _ id: String,
        _ name: String,
        _ difficulty: Difficulty,
        _ decks: Int,
        _ rules: String,
        category: String = "Yukon type"
    ) -> GameMetadata {
        GameMetadata(id: id, name: name, category: category, difficulty: difficulty, rulesSummary: rules, decks: decks)
    }

    private static func layout(
        columns: Int,
        decks: Int = 1,
        freeCells: Int = 0,
        reserves: Int = 0,
        build: TableauSpec.Build,
        empty: TableauSpec.EmptyPolicy = .kings,
        wrap: Bool = false,
        spider: Bool = false,
        waste: Bool = false,
        drawCount: Int = 1,
        maxRounds: Int = 1,
        stock: TableauSpec.StockPlay = .none,
        moveOffFoundation: Bool = false,
        direction: TableauSpec.RankDirection = .down,
        win: TableauSpec.Win = .foundations,
        deal: TableauSpec.Deal
    ) -> TableauSpec {
        TableauSpec(
            columns: columns,
            freeCells: freeCells,
            reserves: reserves,
            foundations: win == .sequences ? 0 : 4 * decks,
            foundationCopies: max(decks, 1),
            drawCount: waste ? drawCount : 0,
            hasStock: stock != .none,
            hasWaste: waste,
            maxRounds: maxRounds,
            build: build,
            group: .yukon,
            empty: empty,
            wrap: wrap,
            spiderRemove: spider,
            autoFillReserve: false,
            moveOffFoundation: moveOffFoundation,
            deal: deal,
            stock: stock,
            decks: decks,
            direction: direction,
            win: win
        )
    }

    private static func openRows(_ rows: Int) -> TableauSpec.Deal {
        .script([.columns(.all, faceUp: true, times: rows)])
    }

    private static func odessaDeal() -> TableauSpec.Deal {
        .script([
            .columns(.all, faceUp: false, times: 3),
            .columns(.all, faceUp: true, times: 2),
            .columns(.range(1, 6), faceUp: true, times: 2),
            .columns(.all, faceUp: true)
        ])
    }

    private static func geoffreyDeal() -> TableauSpec.Deal {
        var steps: [DealStep] = []
        for limit in [4, 4, 4, 4, 8] {
            steps.append(.columns(.prefix(limit), faceUp: true))
            steps.append(.columns(.from(limit), faceUp: false))
        }
        steps.append(.columns(.all, faceUp: true))
        steps.append(.columns(.prefix(4), faceUp: true))
        return .script(steps)
    }

    private static func queenslandDeal() -> TableauSpec.Deal {
        var steps: [DealStep] = []
        for start in 1..<7 {
            steps.append(.columns(.from(start), faceUp: false))
        }
        steps.append(.columns(.all, faceUp: true, times: 5))
        return .script(steps)
    }

    private static func buriedFan(starts: Range<Int>, faceUpRows: Int) -> TableauSpec.Deal {
        var steps: [DealStep] = []
        for start in starts {
            steps.append(.columns(.from(start), faceUp: false))
        }
        steps.append(.columns(.all, faceUp: true, times: faceUpRows))
        return .script(steps)
    }

    private static func quadrupleDeal() -> TableauSpec.Deal {
        var steps: [DealStep] = []
        for start in 1..<16 {
            steps.append(.columns(.from(start), faceUp: false))
        }
        steps.append(.columns(.range(1, 13), faceUp: true))
        steps.append(.columns(.from(1), faceUp: true, times: 4))
        steps.append(.columns(.all, faceUp: true))
        return .script(steps)
    }

    private static func chineseDeal() -> TableauSpec.Deal {
        var steps: [DealStep] = []
        for limit in [3, 3, 3, 4, 5, 6] {
            steps.append(.columns(.prefix(limit), faceUp: true))
            steps.append(.columns(.from(limit), faceUp: false))
        }
        steps.append(.columns(.all, faceUp: true))
        return .script(steps)
    }

    private static func triangle(columns: Int, buriedFaceUp: Bool, reverse: Bool) -> TableauSpec.Deal {
        var steps: [DealStep] = []
        for start in 1..<columns {
            steps.append(.columns(.from(start), faceUp: buriedFaceUp, reverse: reverse))
        }
        steps.append(.columns(.all, faceUp: true, reverse: reverse))
        return .script(steps)
    }

    private static func russianPointDeal() -> TableauSpec.Deal {
        var steps: [DealStep] = []
        for inset in [1, 1, 2, 2, 3, 3] {
            steps.append(.columns(.range(inset, 7 - inset), faceUp: false))
        }
        steps.append(.columns(.all, faceUp: true))
        return .script(steps)
    }

    private static func kievDeal() -> TableauSpec.Deal {
        .script([
            .columns(.all, faceUp: false, times: 3),
            .columns(.all, faceUp: true)
        ])
    }

    private static func sevastopolDeal() -> TableauSpec.Deal {
        .script([
            .columns(.all, faceUp: false, times: 2),
            .columns(.indices([1, 3, 5]), faceUp: false),
            .columns(.all, faceUp: true)
        ])
    }

    private static func hawaiianDeal() -> TableauSpec.Deal {
        .script([
            .reserve(0, faceUp: true, times: 54),
            .columns(.all, faceUp: true, times: 5)
        ])
    }

    private static func yukonicDeal() -> TableauSpec.Deal {
        var steps: [DealStep] = [
            .reserve(0, faceUp: true, times: 13),
            .columns(.range(1, 7), faceUp: false, times: 2)
        ]
        for start in 1..<6 {
            steps.append(.columns(.range(start, 7), faceUp: true))
        }
        steps.append(.columns(.all, faceUp: true))
        return .script(steps)
    }
}
