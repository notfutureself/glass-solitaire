import Foundation

/// Forty Thieves, its Napoleon relatives, Diplomat, Sanibel, and Big Forty.
/// Deals and builds follow the standard published rules of each game.
enum FortyThievesFamily {
    struct Portrait {
        var variant: TableauVariant
        var id: String
        var name: String
        var ptName: String
        var difficulty: Difficulty
        var decks: Int
        var columns: Int
        var down: Int = 0
        var up: Int = 0
        var pairs: Int? = nil
        var build: TableauSpec.Build
        var group: TableauSpec.Group
        var empty: TableauSpec.EmptyPolicy = .any
        var fill: Bool = false
        var wrap: Bool = false
        var leave: Bool = true
        var foundations: TableauSpec.FoundationBuild = .suit
        var base: TableauSpec.FoundationBase = .ace
        var freeCells: Int = 0
        var cellCards: Int = 0
        var draw: Int = 1
        var rounds: Int = 1
        var category: String = "Forty Thieves type"

        var spec: TableauSpec {
            var steps: [DealStep] = []
            for index in 0..<cellCards {
                steps.append(.freeCell(index, faceUp: true))
            }
            if let pairs {
                for _ in 0..<pairs {
                    steps.append(.columns(.all, faceUp: true))
                    steps.append(.columns(.all, faceUp: false))
                }
                steps.append(.columns(.all, faceUp: true))
            } else {
                if down > 0 {
                    steps.append(.columns(.all, faceUp: false, times: down))
                }
                if up > 0 {
                    steps.append(.columns(.all, faceUp: true, times: up))
                }
            }
            return TableauSpec(
                columns: columns,
                freeCells: freeCells,
                reserves: 0,
                foundations: 4 * decks,
                foundationCopies: decks,
                drawCount: draw,
                hasStock: true,
                hasWaste: true,
                maxRounds: rounds,
                build: build,
                group: group,
                empty: empty,
                wrap: wrap,
                spiderRemove: false,
                autoFillReserve: false,
                moveOffFoundation: leave,
                deal: .script(steps),
                decks: decks,
                fillEmptyFromWaste: fill,
                foundationBuild: foundations,
                foundationBase: base
            )
        }

        var copy: (en: String, pt: String) {
            let deckEN = ["One deck", "Two decks", "Three decks", "Four decks"][decks - 1]
            let deckPT = ["Um baralho", "Dois baralhos", "Três baralhos", "Quatro baralhos"][decks - 1]
            let layoutEN: String
            let layoutPT: String
            if pairs != nil {
                layoutEN = "\(columns) columns alternate face-up and face-down cards and end face up"
                layoutPT = "\(columns) colunas alternam cartas viradas para cima e para baixo e terminam viradas para cima"
            } else if down == 0 {
                layoutEN = "\(columns) columns of \(Self.cardsEN(up, faceUp: true))"
                layoutPT = "\(columns) colunas de \(Self.cardsPT(up, faceUp: true))"
            } else {
                layoutEN = "\(columns) columns, with \(Self.cardsEN(down, faceUp: false)) under \(Self.cardsEN(up, faceUp: true))"
                layoutPT = "\(columns) colunas, com \(Self.cardsPT(down, faceUp: false)) sob \(Self.cardsPT(up, faceUp: true))"
            }

            let buildEN: String
            let buildPT: String
            switch (build, group) {
            case (.sameSuit, .single):
                buildEN = "Build down by suit, one card at a time."
                buildPT = "Monte em ordem decrescente por naipe, uma carta de cada vez."
            case (.sameSuit, .run):
                buildEN = "Build down by suit, and a same-suit sequence moves as one."
                buildPT = "Monte em ordem decrescente por naipe, e uma sequência do mesmo naipe se move junta."
            case (.alternate, .single):
                buildEN = "Build down by alternate color, one card at a time."
                buildPT = "Monte em ordem decrescente, alternando as cores, uma carta de cada vez."
            case (.alternate, .run):
                buildEN = "Build down by alternate color, and an alternating sequence moves as one."
                buildPT = "Monte em ordem decrescente, alternando as cores, e uma sequência alternada se move junta."
            case (.anySuit, .single):
                buildEN = "Build down by rank, one card at a time."
                buildPT = "Monte em ordem decrescente por valor, uma carta de cada vez."
            case (.anySuit, .run):
                buildEN = "Build down by rank, and a descending sequence moves as one."
                buildPT = "Monte em ordem decrescente por valor, e uma sequência decrescente se move junta."
            case (.otherSuit, .single):
                buildEN = "Build down in any suit but the same, one card at a time."
                buildPT = "Monte em ordem decrescente em qualquer naipe, menos o mesmo, uma carta de cada vez."
            case (.alternate, .yukon):
                buildEN = "The card you grab brings every face-up card above it. Build down by alternate color."
                buildPT = "A carta que você pega leva todas as cartas viradas para cima acima dela. Monte em ordem decrescente, alternando as cores."
            case (.anySuit, .sameSuitRun):
                buildEN = "Build down by rank. Only a same-suit sequence may move."
                buildPT = "Monte em ordem decrescente por valor. Só uma sequência do mesmo naipe pode ser movida."
            default:
                preconditionFailure("Unsupported Forty Thieves build")
            }

            let emptyEN: String
            let emptyPT: String
            if fill {
                emptyEN = "An empty column is filled from the waste."
                emptyPT = "Uma coluna vazia é preenchida pelo descarte."
            } else {
                switch empty {
                case .any:
                    emptyEN = "Any card may fill an empty column."
                    emptyPT = "Qualquer carta pode ocupar uma coluna vazia."
                case .kings:
                    emptyEN = "Empty columns take a King."
                    emptyPT = "Colunas vazias recebem um Rei."
                case .waste:
                    emptyEN = "Only the waste may fill an empty column."
                    emptyPT = "Só o descarte pode ocupar uma coluna vazia."
                case .none, .belowBase:
                    preconditionFailure("Unsupported empty-column rule")
                }
            }

            let countEN = ["Four", "Eight", "Twelve", "Sixteen"][decks - 1]
            let countPT = ["Quatro", "Oito", "Doze", "Dezesseis"][decks - 1]
            let foundationEN: String
            let foundationPT: String
            switch base {
            case .nextStockCard:
                foundationEN = "The next stock card sets the foundation base. Foundations and columns build in suit and wrap."
                foundationPT = "A carta seguinte do monte define a base das fundações. Fundações e colunas montam por naipe e dão a volta."
            case .dealt(.two), .required(.two):
                foundationEN = "\(countEN) foundations build up by suit from the Two and wrap from King to Ace. Columns wrap the same way."
                foundationPT = "\(countPT) fundações sobem por naipe a partir do Dois e voltam do Rei ao Ás. As colunas fazem o mesmo."
            default:
                if foundations == .alternateColor {
                    foundationEN = "\(countEN) foundations build up by alternate color from the Ace."
                    foundationPT = "\(countPT) fundações sobem por cor alternada, a partir do Ás."
                } else {
                    foundationEN = "\(countEN) foundations build up by suit from the Ace."
                    foundationPT = "\(countPT) fundações sobem por naipe, a partir do Ás."
                }
            }

            var en = "\(deckEN) and \(layoutEN). \(buildEN) \(emptyEN) \(foundationEN)"
            var pt = "\(deckPT) e \(layoutPT). \(buildPT) \(emptyPT) \(foundationPT)"
            if !leave {
                en += " A card placed on a foundation stays."
                pt += " Uma carta colocada na fundação permanece."
            }
            switch base {
            case .dealt(.ace):
                en += " The Aces start on the foundations."
                pt += " Os ases começam nas fundações."
            case .dealt(.two):
                en += " The Twos start on the foundations."
                pt += " Os dois começam nas fundações."
            default:
                break
            }
            if cellCards > 0 {
                let wordEN = Self.countWordEN(cellCards)
                let wordPT = Self.countWordPT(cellCards)
                en += " \(wordEN) free cells start with one card each."
                pt += " \(wordPT) células livres começam com uma carta cada."
            } else if freeCells > 0 {
                let wordEN = Self.countWordEN(freeCells)
                let wordPT = Self.countWordPT(freeCells)
                en += " \(wordEN) free cells hold one card each."
                pt += " \(wordPT) células livres guardam uma carta cada."
            }
            switch (draw, rounds) {
            case (1, 1):
                en += " Draw one card. No redeal."
                pt += " Compre uma carta. Sem redistribuição."
            case (1, 2):
                en += " Draw one card. One redeal."
                pt += " Compre uma carta. Uma redistribuição."
            case (1, 3):
                en += " Draw one card. Two redeals."
                pt += " Compre uma carta. Duas redistribuições."
            case (1, -1):
                en += " Draw one card. The waste may be turned unlimited times."
                pt += " Compre uma carta. O descarte pode ser virado sem limite."
            case (3, 4):
                en += " Draw three cards. The waste may be turned three times."
                pt += " Compre três cartas. O descarte pode ser virado três vezes."
            default:
                preconditionFailure("Unsupported stock rule")
            }
            return (en, pt)
        }

        private static func cardsEN(_ count: Int, faceUp: Bool) -> String {
            let side = faceUp ? "face-up" : "face-down"
            return count == 1 ? "1 \(side) card" : "\(count) \(side) cards"
        }

        private static func cardsPT(_ count: Int, faceUp: Bool) -> String {
            let side = faceUp ? "para cima" : "para baixo"
            if count == 1 { return "1 carta virada \(side)" }
            return "\(count) cartas viradas \(side)"
        }

        private static func countWordEN(_ count: Int) -> String {
            switch count {
            case 2: "Two"
            case 3: "Three"
            default: "\(count)"
            }
        }

        private static func countWordPT(_ count: Int) -> String {
            switch count {
            case 2: "Duas"
            case 3: "Três"
            default: "\(count)"
            }
        }
    }

    static let games: [Portrait] = [
        Portrait(variant: .busyAces, id: "busy-aces", name: "Busy Aces", ptName: "Ases Ocupados", difficulty: .medium, decks: 2, columns: 12, up: 1, build: .sameSuit, group: .single),
        Portrait(variant: .limited, id: "limited", name: "Limited", ptName: "Limitada", difficulty: .hard, decks: 2, columns: 12, up: 3, build: .sameSuit, group: .single),
        Portrait(variant: .waningMoon, id: "waning-moon", name: "Waning Moon", ptName: "Lua Minguante", difficulty: .hard, decks: 2, columns: 13, up: 4, build: .sameSuit, group: .single),
        Portrait(variant: .fortyAndEight, id: "forty-and-eight", name: "Forty and Eight", ptName: "Quarenta e Oito", difficulty: .hard, decks: 2, columns: 8, up: 4, build: .sameSuit, group: .single, rounds: 2),
        Portrait(variant: .famousFifty, id: "famous-fifty", name: "Famous Fifty", ptName: "Cinquenta Famosos", difficulty: .hard, decks: 2, columns: 10, up: 5, build: .sameSuit, group: .single),
        Portrait(variant: .sixtyThieves, id: "sixty-thieves", name: "Sixty Thieves", ptName: "Sessenta Ladrões", difficulty: .hard, decks: 3, columns: 12, up: 5, build: .sameSuit, group: .single),
        Portrait(variant: .eightyThieves, id: "eighty-thieves", name: "Eighty Thieves", ptName: "Oitenta Ladrões", difficulty: .hard, decks: 4, columns: 10, up: 8, build: .sameSuit, group: .single),
        Portrait(variant: .express, id: "express", name: "Express", ptName: "Expresso", difficulty: .hard, decks: 3, columns: 14, up: 3, build: .sameSuit, group: .single),
        Portrait(variant: .carnation, id: "carnation", name: "Carnation", ptName: "Cravo", difficulty: .hard, decks: 4, columns: 16, up: 3, build: .sameSuit, group: .single),
        Portrait(variant: .thirtyNineSteps, id: "thirty-nine-steps", name: "Thirty-Nine Steps", ptName: "Trinta e Nove Degraus", difficulty: .hard, decks: 2, columns: 13, up: 3, build: .sameSuit, group: .single),
        Portrait(variant: .sanJuanHill, id: "san-juan-hill", name: "San Juan Hill", ptName: "Colina de San Juan", difficulty: .medium, decks: 2, columns: 10, up: 4, build: .sameSuit, group: .single, base: .dealt(.ace)),
        Portrait(variant: .corona, id: "corona", name: "Corona", ptName: "Coroa", difficulty: .medium, decks: 2, columns: 12, up: 3, build: .sameSuit, group: .single, fill: true, leave: false),
        Portrait(variant: .deuces, id: "deuces", name: "Deuces", ptName: "Duques", difficulty: .hard, decks: 2, columns: 10, up: 1, build: .sameSuit, group: .single, wrap: true, base: .dealt(.two)),
        Portrait(variant: .pluto, id: "pluto", name: "Pluto", ptName: "Plutão", difficulty: .hard, decks: 2, columns: 12, up: 1, build: .sameSuit, group: .single, wrap: true, base: .required(.two)),
        Portrait(variant: .josephine, id: "josephine", name: "Josephine", ptName: "Josephine", difficulty: .hard, decks: 2, columns: 10, up: 4, build: .sameSuit, group: .run),
        Portrait(variant: .lucas, id: "lucas", name: "Lucas", ptName: "Lucas", difficulty: .hard, decks: 2, columns: 13, up: 4, build: .sameSuit, group: .run),
        Portrait(variant: .napoleonsSquare, id: "napoleons-square", name: "Napoleon's Square", ptName: "Quadrado de Napoleão", difficulty: .medium, decks: 2, columns: 12, up: 4, build: .sameSuit, group: .run),
        Portrait(variant: .courtyard, id: "courtyard", name: "Courtyard", ptName: "Pátio", difficulty: .medium, decks: 2, columns: 12, up: 1, build: .sameSuit, group: .run, fill: true),
        Portrait(variant: .marieRose, id: "marie-rose", name: "Marie Rose", ptName: "Marie Rose", difficulty: .hard, decks: 3, columns: 12, up: 5, build: .sameSuit, group: .run),
        Portrait(variant: .malmaison, id: "malmaison", name: "Malmaison", ptName: "Malmaison", difficulty: .hard, decks: 4, columns: 10, up: 8, build: .sameSuit, group: .run),
        Portrait(variant: .bigCourtyard, id: "big-courtyard", name: "Big Courtyard", ptName: "Pátio Grande", difficulty: .medium, decks: 3, columns: 12, up: 1, build: .sameSuit, group: .run, fill: true),
        Portrait(variant: .interchange, id: "interchange", name: "Interchange", ptName: "Intercâmbio", difficulty: .hard, decks: 2, columns: 7, pairs: 3, build: .sameSuit, group: .run, empty: .kings),
        Portrait(variant: .unlimited, id: "unlimited", name: "Unlimited", ptName: "Ilimitada", difficulty: .hard, decks: 2, columns: 7, pairs: 3, build: .sameSuit, group: .run, empty: .kings, rounds: -1),
        Portrait(variant: .tripleInterchange, id: "triple-interchange", name: "Triple Interchange", ptName: "Intercâmbio Triplo", difficulty: .hard, decks: 3, columns: 9, pairs: 4, build: .sameSuit, group: .run, rounds: -1),
        Portrait(variant: .streets, id: "streets", name: "Streets", ptName: "Ruas", difficulty: .hard, decks: 2, columns: 10, up: 4, build: .alternate, group: .single),
        Portrait(variant: .maria, id: "maria", name: "Maria", ptName: "Maria", difficulty: .medium, decks: 2, columns: 9, up: 4, build: .alternate, group: .single),
        Portrait(variant: .emperor, id: "emperor", name: "Emperor", ptName: "Imperador", difficulty: .medium, decks: 2, columns: 10, down: 3, up: 1, build: .alternate, group: .single),
        Portrait(variant: .roosevelt, id: "roosevelt", name: "Roosevelt", ptName: "Roosevelt", difficulty: .hard, decks: 2, columns: 7, up: 4, build: .alternate, group: .single),
        Portrait(variant: .bigStreets, id: "big-streets", name: "Big Streets", ptName: "Ruas Grandes", difficulty: .hard, decks: 3, columns: 12, up: 4, build: .alternate, group: .single),
        Portrait(variant: .numberTen, id: "number-ten", name: "Number Ten", ptName: "Número Dez", difficulty: .medium, decks: 2, columns: 10, down: 2, up: 2, build: .alternate, group: .run),
        Portrait(variant: .rankAndFile, id: "rank-and-file", name: "Rank and File", ptName: "Infantaria de linha", difficulty: .medium, decks: 2, columns: 10, down: 3, up: 1, build: .alternate, group: .run),
        Portrait(variant: .numberTwelve, id: "number-twelve", name: "Number Twelve", ptName: "Número Doze", difficulty: .medium, decks: 3, columns: 12, down: 2, up: 2, build: .alternate, group: .run),
        Portrait(variant: .tripleLine, id: "triple-line", name: "Triple Line", ptName: "Linha Tripla", difficulty: .medium, decks: 2, columns: 12, up: 3, build: .alternate, group: .run, fill: true, leave: false, rounds: 2),
        Portrait(variant: .alternation, id: "alternation", name: "Alternation", ptName: "Alternância", difficulty: .medium, decks: 2, columns: 7, pairs: 3, build: .alternate, group: .run),
        Portrait(variant: .zebra, id: "zebra", name: "Zebra", ptName: "Zebra", difficulty: .medium, decks: 2, columns: 8, up: 1, build: .alternate, group: .single, fill: true, leave: false, foundations: .alternateColor, base: .dealt(.ace), rounds: 2),
        Portrait(variant: .redAndBlack, id: "red-and-black", name: "Red and Black", ptName: "Vermelho e Preto", difficulty: .medium, decks: 2, columns: 8, up: 1, build: .alternate, group: .run, foundations: .alternateColor, base: .dealt(.ace)),
        Portrait(variant: .indian, id: "indian", name: "Indian", ptName: "Indiana", difficulty: .medium, decks: 2, columns: 10, down: 1, up: 2, build: .otherSuit, group: .single),
        Portrait(variant: .napoleonsFolly, id: "napoleons-folly", name: "Napoleon's Folly", ptName: "Loucura de Napoleão", difficulty: .hard, decks: 2, columns: 10, up: 4, build: .otherSuit, group: .single),
        Portrait(variant: .midshipman, id: "midshipman", name: "Midshipman", ptName: "Guarda-Marinha", difficulty: .medium, decks: 2, columns: 9, down: 2, up: 2, build: .otherSuit, group: .single),
        Portrait(variant: .mumbai, id: "mumbai", name: "Mumbai", ptName: "Mumbai", difficulty: .hard, decks: 3, columns: 13, down: 1, up: 2, build: .otherSuit, group: .single),
        Portrait(variant: .napoleonsExile, id: "napoleons-exile", name: "Napoleon's Exile", ptName: "Exílio de Napoleão", difficulty: .medium, decks: 2, columns: 10, up: 4, build: .anySuit, group: .single),
        Portrait(variant: .doubleRail, id: "double-rail", name: "Double Rail", ptName: "Trilho Duplo", difficulty: .medium, decks: 2, columns: 5, up: 1, build: .anySuit, group: .run),
        Portrait(variant: .singleRail, id: "single-rail", name: "Single Rail", ptName: "Trilho Único", difficulty: .easy, decks: 1, columns: 4, up: 1, build: .anySuit, group: .run),
        Portrait(variant: .tripleRail, id: "triple-rail", name: "Triple Rail", ptName: "Trilho Triplo", difficulty: .medium, decks: 3, columns: 9, up: 1, build: .anySuit, group: .run),
        Portrait(variant: .finalBattle, id: "final-battle", name: "Final Battle", ptName: "Batalha Final", difficulty: .medium, decks: 2, columns: 6, up: 1, build: .anySuit, group: .run),
        Portrait(variant: .napoleonsShoulder, id: "napoleons-shoulder", name: "Napoleon's Shoulder", ptName: "Ombro de Napoleão", difficulty: .medium, decks: 2, columns: 12, up: 4, build: .anySuit, group: .single, empty: .waste),
        Portrait(variant: .breakwater, id: "breakwater", name: "Breakwater", ptName: "Quebra-mar", difficulty: .hard, decks: 2, columns: 7, pairs: 3, build: .anySuit, group: .run),
        Portrait(variant: .littleForty, id: "little-forty", name: "Little Forty", ptName: "Quarenta Pequeno", difficulty: .medium, decks: 2, columns: 10, up: 4, build: .anySuit, group: .sameSuitRun, fill: true, draw: 3, rounds: 4),
        Portrait(variant: .waterloo, id: "waterloo", name: "Waterloo", ptName: "Waterloo", difficulty: .medium, decks: 2, columns: 6, up: 1, build: .anySuit, group: .sameSuitRun, base: .dealt(.ace)),
        Portrait(variant: .diplomat, id: "diplomat", name: "Diplomat", ptName: "Diplomata", difficulty: .medium, decks: 2, columns: 8, up: 4, build: .anySuit, group: .single),
        Portrait(variant: .ladyPalk, id: "lady-palk", name: "Lady Palk", ptName: "Lady Palk", difficulty: .medium, decks: 2, columns: 8, up: 4, build: .anySuit, group: .run),
        Portrait(variant: .congress, id: "congress", name: "Congress", ptName: "Congresso", difficulty: .hard, decks: 2, columns: 8, up: 1, build: .anySuit, group: .single, fill: true),
        Portrait(variant: .rowsOfFour, id: "rows-of-four", name: "Rows of Four", ptName: "Fileiras de Quatro", difficulty: .medium, decks: 2, columns: 8, up: 4, build: .anySuit, group: .single, rounds: 3),
        Portrait(variant: .parliament, id: "parliament", name: "Parliament", ptName: "Parlamento", difficulty: .medium, decks: 2, columns: 8, up: 1, build: .anySuit, group: .single, fill: true, base: .dealt(.ace)),
        Portrait(variant: .mcclellan, id: "mcclellan", name: "McClellan", ptName: "McClellan", difficulty: .medium, decks: 2, columns: 8, down: 3, up: 1, build: .sameSuit, group: .run),
        Portrait(variant: .littleNapoleon, id: "little-napoleon", name: "Little Napoleon", ptName: "Pequeno Napoleão", difficulty: .medium, decks: 2, columns: 8, down: 3, up: 1, build: .anySuit, group: .sameSuitRun),
        Portrait(variant: .quadrangle, id: "quadrangle", name: "Quadrangle", ptName: "Quadrângulo", difficulty: .medium, decks: 2, columns: 12, up: 3, build: .sameSuit, group: .single, fill: true, wrap: true, leave: false, base: .nextStockCard),
        Portrait(variant: .squadron, id: "squadron", name: "Squadron", ptName: "Esquadrão", difficulty: .hard, decks: 2, columns: 10, up: 4, build: .sameSuit, group: .single, freeCells: 3, cellCards: 3),
        Portrait(variant: .cascade, id: "cascade", name: "Cascade", ptName: "Cascata", difficulty: .medium, decks: 1, columns: 7, up: 5, build: .alternate, group: .run, foundations: .alternateColor, freeCells: 2),
        Portrait(variant: .bigForty, id: "big-forty", name: "Big Forty", ptName: "Quarenta Grande", difficulty: .medium, decks: 1, columns: 10, up: 4, build: .sameSuit, group: .run, rounds: -1, category: "Klondike type"),
        Portrait(variant: .aliBaba, id: "ali-baba", name: "Ali Baba", ptName: "Ali Babá", difficulty: .medium, decks: 1, columns: 10, up: 4, build: .sameSuit, group: .run, base: .dealt(.ace), rounds: -1, category: "Klondike type"),
        Portrait(variant: .cassim, id: "cassim", name: "Cassim", ptName: "Cassim", difficulty: .medium, decks: 1, columns: 7, up: 4, build: .sameSuit, group: .run, base: .dealt(.ace), rounds: -1, category: "Klondike type"),
        Portrait(variant: .sanibel, id: "sanibel", name: "Sanibel", ptName: "Sanibel", difficulty: .hard, decks: 2, columns: 10, down: 3, up: 7, build: .alternate, group: .yukon, leave: false, category: "Yukon type")
    ]

    static func metadata(_ variant: TableauVariant) -> GameMetadata {
        let game = portrait(variant)
        return GameMetadata(
            id: game.id,
            name: game.name,
            category: game.category,
            difficulty: game.difficulty,
            rulesSummary: game.copy.en,
            decks: game.decks
        )
    }

    static func spec(_ variant: TableauVariant) -> TableauSpec {
        portrait(variant).spec
    }

    static var translations: [String: GameTranslation] {
        Dictionary(uniqueKeysWithValues: games.map { game in
            (game.id, GameTranslation(name: game.ptName, rules: game.copy.pt))
        })
    }

    private static func portrait(_ variant: TableauVariant) -> Portrait {
        guard let game = games.first(where: { $0.variant == variant }) else {
            preconditionFailure("Missing Forty Thieves rules")
        }
        return game
    }
}
