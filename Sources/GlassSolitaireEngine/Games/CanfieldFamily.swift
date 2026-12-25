import Foundation

/// Canfield relatives, following the standard published rules of each game.
/// The original Canfield stays its own catalog entry. These deals share its reserve, base card, and waste.
enum CanfieldFamily {
    struct Portrait {
        var variant: TableauVariant
        var id: String
        var name: String
        var ptName: String
        var difficulty: Difficulty
        var columns: Int
        var foundations: Int
        var foundationCopies: Int
        var decks: Int
        var build: TableauSpec.Build
        var group: TableauSpec.Group
        var wrap: Bool
        var autoFill: Bool
        var draw: Int
        var rounds: Int
        var foundationBase: TableauSpec.FoundationBase
        var reserveCards: Int
        var reserveFaceUp: Bool

        var spec: TableauSpec {
            TableauSpec(
                columns: columns,
                freeCells: 0,
                reserves: 1,
                foundations: foundations,
                foundationCopies: foundationCopies,
                drawCount: draw,
                hasStock: true,
                hasWaste: true,
                maxRounds: rounds,
                build: build,
                group: group,
                empty: .any,
                wrap: wrap,
                spiderRemove: false,
                autoFillReserve: autoFill,
                moveOffFoundation: true,
                deal: .canfield,
                decks: decks,
                foundationBase: foundationBase,
                reserveCards: reserveCards,
                reserveFaceUp: reserveFaceUp
            )
        }

        var copy: (en: String, pt: String) {
            let baseEN: String
            let basePT: String
            switch foundationBase {
            case .dealt(.two):
                baseEN = "The Twos start the foundations, which build up by suit and wrap from King to Ace."
                basePT = "Os Dois abrem as fundações, que sobem por naipe e dão a volta do Rei para o Ás."
            case .dealt(.ace):
                baseEN = "The Aces start the foundations, which build up by suit."
                basePT = "Os Ases abrem as fundações, que sobem por naipe."
            default:
                if wrap {
                    baseEN = "The first card sets the foundation base. Foundations build up by suit and wrap."
                    basePT = "A primeira carta define a base das fundações. Elas sobem por naipe e dão a volta."
                } else {
                    baseEN = "The first card sets the foundation base. Foundations build up by suit."
                    basePT = "A primeira carta define a base das fundações. Elas sobem por naipe."
                }
            }
            let buildEN: String
            let buildPT: String
            switch build {
            case .alternate:
                buildEN = "Build down by alternate color"
                buildPT = "Monte em ordem decrescente, alternando as cores"
            case .sameSuit:
                buildEN = "Build down by suit"
                buildPT = "Monte em ordem decrescente por naipe"
            case .anySuit:
                buildEN = "Build down by rank in any suit"
                buildPT = "Monte em ordem decrescente por valor, de qualquer naipe"
            case .sameColor, .otherSuit:
                buildEN = "Build down"
                buildPT = "Monte em ordem decrescente"
            }
            let wrapEN = wrap ? ", wrapping from Ace to King" : ""
            let wrapPT = wrap ? ", e o Ás continua no Rei" : ""
            let moveEN: String
            let movePT: String
            switch group {
            case .canfield:
                moveEN = "Move one card, or a whole column when it is a proper sequence."
                movePT = "Mova uma carta, ou a coluna inteira quando ela for uma sequência correta."
            case .single:
                moveEN = "Move one card at a time."
                movePT = "Mova uma carta de cada vez."
            default:
                moveEN = "Move a proper sequence."
                movePT = "Mova uma sequência correta."
            }
            let reserveEN = reserveFaceUp
                ? "\(reserveCards) face-up cards form the reserve."
                : "\(reserveCards) cards form the reserve, and only the top one is face up."
            let reservePT = reserveFaceUp
                ? "\(reserveCards) cartas viradas para cima formam a reserva."
                : "\(reserveCards) cartas formam a reserva, e só a de cima fica virada para cima."
            let emptyEN = autoFill
                ? "Empty columns refill from the reserve."
                : "Any card may fill an empty column."
            let emptyPT = autoFill
                ? "Colunas vazias são preenchidas pela reserva."
                : "Qualquer carta pode ocupar uma coluna vazia."
            let drawEN = draw == 1 ? "Draw one card." : "Draw \(draw) cards."
            let drawPT = draw == 1 ? "Compre uma carta." : "Compre \(draw) cartas."
            let roundEN: String
            let roundPT: String
            if rounds < 0 {
                roundEN = "The waste may be turned unlimited times."
                roundPT = "O descarte pode ser virado sem limite."
            } else if rounds <= 1 {
                roundEN = "No redeal."
                roundPT = "Sem nova distribuição."
            } else if rounds == 2 {
                roundEN = "The waste may be turned once more, for two passes in all."
                roundPT = "O descarte pode ser virado mais uma vez, em duas passagens no total."
            } else {
                roundEN = "The waste may be turned \(rounds - 1) times in all."
                roundPT = "O descarte pode ser virado \(rounds) vezes no total."
            }
            let decksEN = decks == 1 ? "" : " \(decks) decks."
            let decksPT = decks == 1 ? "" : " \(decks) baralhos."
            let en = "\(baseEN) \(columns) columns.\(decksEN) \(reserveEN) \(buildEN)\(wrapEN). \(moveEN) \(emptyEN) \(drawEN) \(roundEN)"
            let pt = "\(basePT) \(columns) colunas.\(decksPT) \(reservePT) \(buildPT)\(wrapPT). \(movePT) \(emptyPT) \(drawPT) \(roundPT)"
            return (en, pt)
        }

        var metadata: GameMetadata {
            GameMetadata(
                id: id,
                name: name,
                category: "Canfield type",
                difficulty: difficulty,
                rulesSummary: copy.en,
                decks: decks
            )
        }

        var translation: GameTranslation {
            GameTranslation(name: ptName, rules: copy.pt)
        }
    }

    static let portraits: [Portrait] = [
        Portrait(
            variant: .superiorCanfield, id: "superior-canfield", name: "Superior Canfield", ptName: "Canfield Superior",
            difficulty: .medium, columns: 4, foundations: 4, foundationCopies: 1, decks: 1,
            build: .alternate, group: .canfield, wrap: true, autoFill: false, draw: 3, rounds: -1,
            foundationBase: .ace, reserveCards: 13, reserveFaceUp: true
        ),
        Portrait(
            variant: .rainbow, id: "rainbow", name: "Rainbow", ptName: "Arco-íris",
            difficulty: .medium, columns: 4, foundations: 4, foundationCopies: 1, decks: 1,
            build: .anySuit, group: .canfield, wrap: true, autoFill: true, draw: 1, rounds: 1,
            foundationBase: .ace, reserveCards: 13, reserveFaceUp: false
        ),
        Portrait(
            variant: .storehouse, id: "storehouse", name: "Storehouse", ptName: "Depósito",
            difficulty: .medium, columns: 4, foundations: 4, foundationCopies: 1, decks: 1,
            build: .sameSuit, group: .canfield, wrap: true, autoFill: true, draw: 1, rounds: 3,
            foundationBase: .dealt(.two), reserveCards: 13, reserveFaceUp: false
        ),
        Portrait(
            variant: .chameleon, id: "chameleon", name: "Chameleon", ptName: "Camaleão",
            difficulty: .medium, columns: 3, foundations: 4, foundationCopies: 1, decks: 1,
            build: .anySuit, group: .canfield, wrap: true, autoFill: true, draw: 1, rounds: 1,
            foundationBase: .ace, reserveCards: 12, reserveFaceUp: false
        ),
        Portrait(
            variant: .americanToad, id: "american-toad", name: "American Toad", ptName: "Sapo Americano",
            difficulty: .medium, columns: 8, foundations: 8, foundationCopies: 2, decks: 2,
            build: .sameSuit, group: .canfield, wrap: true, autoFill: true, draw: 1, rounds: 2,
            foundationBase: .ace, reserveCards: 20, reserveFaceUp: true
        ),
        Portrait(
            variant: .acme, id: "acme", name: "Acme", ptName: "Ápice",
            difficulty: .medium, columns: 4, foundations: 4, foundationCopies: 1, decks: 1,
            build: .sameSuit, group: .single, wrap: false, autoFill: true, draw: 1, rounds: 2,
            foundationBase: .dealt(.ace), reserveCards: 13, reserveFaceUp: false
        ),
        Portrait(
            variant: .demon, id: "demon", name: "Demon", ptName: "Demônio",
            difficulty: .medium, columns: 8, foundations: 8, foundationCopies: 2, decks: 2,
            build: .alternate, group: .run, wrap: true, autoFill: true, draw: 3, rounds: -1,
            foundationBase: .ace, reserveCards: 40, reserveFaceUp: false
        ),
        Portrait(
            variant: .rainfall, id: "rainfall", name: "Rainfall", ptName: "Chuva",
            difficulty: .medium, columns: 4, foundations: 4, foundationCopies: 1, decks: 1,
            build: .alternate, group: .canfield, wrap: true, autoFill: true, draw: 1, rounds: 3,
            foundationBase: .ace, reserveCards: 13, reserveFaceUp: false
        ),
        Portrait(
            variant: .doubleCanfield, id: "double-canfield", name: "Double Canfield", ptName: "Canfield Duplo",
            difficulty: .medium, columns: 5, foundations: 8, foundationCopies: 2, decks: 2,
            build: .alternate, group: .canfield, wrap: true, autoFill: true, draw: 3, rounds: -1,
            foundationBase: .ace, reserveCards: 13, reserveFaceUp: false
        ),
        Portrait(
            variant: .variegatedCanfield, id: "variegated-canfield", name: "Variegated Canfield", ptName: "Canfield Variado",
            difficulty: .medium, columns: 5, foundations: 8, foundationCopies: 2, decks: 2,
            build: .alternate, group: .canfield, wrap: false, autoFill: true, draw: 3, rounds: 3,
            foundationBase: .dealt(.ace), reserveCards: 13, reserveFaceUp: true
        )
    ]

    static func portrait(_ variant: TableauVariant) -> Portrait {
        guard let found = portraits.first(where: { $0.variant == variant }) else {
            preconditionFailure("Missing Canfield portrait")
        }
        return found
    }

    static func metadata(_ variant: TableauVariant) -> GameMetadata {
        portrait(variant).metadata
    }

    static func spec(_ variant: TableauVariant) -> TableauSpec {
        portrait(variant).spec
    }

    static var translations: [String: GameTranslation] {
        Dictionary(uniqueKeysWithValues: portraits.map { ($0.id, $0.translation) })
    }
}
