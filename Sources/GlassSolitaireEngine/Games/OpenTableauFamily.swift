import Foundation

/// Fan, Beleaguered Castle, Baker's Dozen relatives, Flower Garden, and Raglan.
/// Deals follow the standard published rules of each game.
enum OpenTableauFamily {
    enum Aces { case none, all, two }

    enum Opening: Equatable {
        case fan
        case rows(Int)
        /// Full face-up rows, then one more card on each of the first columns.
        case rowsExtra(Int, Int)
        /// Face-down, face-up, face-down, face-up. Martha and Stewart.
        case layered
        case kingAlbert
        case raglan
        case rowsThenReserves(Int)
        case citadel
    }

    struct Portrait {
        var variant: TableauVariant
        var id: String
        var name: String
        var ptName: String
        var difficulty: Difficulty
        var category: String
        var columns: Int
        var reserves: Int = 0
        var foundations: Int = 4
        var foundationCopies: Int = 1
        var decks: Int = 1
        var build: TableauSpec.Build
        var group: TableauSpec.Group
        var empty: TableauSpec.EmptyPolicy
        var direction: TableauSpec.RankDirection = .down
        var leave: Bool = true
        var foundationBuild: TableauSpec.FoundationBuild = .suit
        var foundationBase: TableauSpec.FoundationBase = .ace
        var maxCards: Int = 0
        var singleOnEmpty: Bool = false
        var buryKings: Bool = false
        var dealtAces: Int = 0
        var stock: TableauSpec.StockPlay = .none
        var rounds: Int = 1
        var aces: Aces = .none
        var opening: Opening

        var spec: TableauSpec {
            TableauSpec(
                columns: columns,
                freeCells: 0,
                reserves: reserves,
                foundations: foundations,
                foundationCopies: foundationCopies,
                drawCount: 0,
                hasStock: stock != .none,
                hasWaste: false,
                maxRounds: rounds,
                build: build,
                group: group,
                empty: empty,
                wrap: false,
                spiderRemove: false,
                autoFillReserve: false,
                moveOffFoundation: leave,
                deal: opening == .citadel ? .citadel : .script(steps),
                stock: stock,
                decks: decks,
                direction: direction,
                foundationBuild: foundationBuild,
                foundationBase: foundationBase,
                maxCards: maxCards,
                singleOnEmpty: singleOnEmpty,
                buryKings: buryKings,
                dealtAces: dealtAces
            )
        }

        var copy: (en: String, pt: String) {
            var en: [String] = []
            var pt: [String] = []
            switch aces {
            case .none:
                break
            case .all:
                en.append("The Aces start on the foundations.")
                pt.append("Os Ases começam nas fundações.")
            case .two:
                en.append("Two Aces start on the foundations.")
                pt.append("Dois Ases começam nas fundações.")
            }
            en.append(layout.en)
            pt.append(layout.pt)
            if buryKings {
                en.append("Kings sit under the other cards in their column.")
                pt.append("Os Reis ficam sob as outras cartas da coluna.")
            }
            if maxCards == 3 {
                en.append("A pile holds at most three cards.")
                pt.append("Uma pilha tem no máximo três cartas.")
            }
            en.append(buildCopy.en)
            pt.append(buildCopy.pt)
            en.append(emptyCopy.en)
            pt.append(emptyCopy.pt)
            en.append(foundationCopy.en)
            pt.append(foundationCopy.pt)
            if !leave {
                en.append("A card on a foundation stays there.")
                pt.append("Uma carta na fundação permanece lá.")
            }
            en.append(stockCopy.en)
            pt.append(stockCopy.pt)
            return (en.joined(separator: " "), pt.joined(separator: " "))
        }

        private var reserveSteps: [DealStep] {
            (0..<reserves).map { .reserve($0, faceUp: true) }
        }

        private var steps: [DealStep] {
            switch opening {
            case .fan:
                return [
                    .columns(.prefix(17), faceUp: true, times: 2),
                    .columns(.all, faceUp: true)
                ]
            case .rows(let count):
                return [.columns(.all, faceUp: true, times: count)]
            case .rowsExtra(let count, let extra):
                return [
                    .columns(.all, faceUp: true, times: count),
                    .columns(.prefix(extra), faceUp: true)
                ]
            case .layered:
                return [
                    .columns(.all, faceUp: false),
                    .columns(.all, faceUp: true),
                    .columns(.all, faceUp: false),
                    .columns(.all, faceUp: true)
                ]
            case .kingAlbert:
                var dealt = (1..<columns).map { DealStep.columns(.from($0), faceUp: true) }
                dealt.append(.columns(.all, faceUp: true))
                dealt.append(contentsOf: reserveSteps)
                return dealt
            case .raglan:
                var dealt = (0..<6).map { DealStep.columns(.from($0), faceUp: true) }
                dealt.append(.columns(.from(6), faceUp: true))
                dealt.append(contentsOf: reserveSteps)
                return dealt
            case .rowsThenReserves(let count):
                return [.columns(.all, faceUp: true, times: count)] + reserveSteps
            case .citadel:
                return []
            }
        }

        private var layout: (en: String, pt: String) {
            switch opening {
            case .fan:
                (
                    "Eighteen piles: seventeen of three face-up cards and one single card.",
                    "Dezoito pilhas: dezessete com três cartas viradas para cima e uma com uma só carta."
                )
            case .rows(let count):
                (
                    "\(columns) columns of \(count) face-up cards.",
                    "\(columns) colunas de \(count) cartas viradas para cima."
                )
            case .rowsExtra(let count, let extra):
                (
                    "\(columns) columns of \(count) face-up cards, plus one more card on each of the first \(extra) columns.",
                    "\(columns) colunas de \(count) cartas viradas para cima, mais uma carta em cada uma das primeiras \(extra) colunas."
                )
            case .layered:
                (
                    "Twelve columns alternate face-down and face-up cards, four deep.",
                    "Doze colunas alternam cartas viradas para baixo e para cima, quatro em cada."
                )
            case .kingAlbert:
                (
                    "Nine face-up columns grow from one card to nine. \(reserves) reserve cards are in play one at a time.",
                    "Nove colunas viradas para cima crescem de uma carta até nove. \(reserves) cartas da reserva entram em jogo uma de cada vez."
                )
            case .raglan:
                (
                    "Nine face-up columns hold 42 cards. \(reserves) reserve cards are in play one at a time.",
                    "Nove colunas viradas para cima recebem 42 cartas. \(reserves) cartas da reserva entram em jogo uma de cada vez."
                )
            case .rowsThenReserves(let count):
                (
                    "\(columns) columns of \(count) face-up cards. \(reserves) reserve cards are in play one at a time.",
                    "\(columns) colunas de \(count) cartas viradas para cima. \(reserves) cartas da reserva entram em jogo uma de cada vez."
                )
            case .citadel:
                (
                    "The Aces start on the foundations. Each remaining card is played to a foundation when it fits, and otherwise to the next column.",
                    "Os Ases começam nas fundações. Cada carta restante vai para uma fundação quando encaixa e, caso contrário, para a próxima coluna."
                )
            }
        }

        private var buildCopy: (en: String, pt: String) {
            switch (build, group, direction) {
            case (.sameSuit, .single, .down):
                ("Build down by suit, one card at a time.", "Monte em ordem decrescente por naipe, uma carta de cada vez.")
            case (.alternate, .single, .down):
                ("Build down by alternate color, one card at a time.", "Monte em ordem decrescente, alternando as cores, uma carta de cada vez.")
            case (.anySuit, .single, .down):
                ("Build down by rank, one card at a time.", "Monte em ordem decrescente por valor, uma carta de cada vez.")
            case (.sameSuit, .single, .either):
                ("Build up or down by suit, one card at a time. Ace and King do not meet.", "Monte para cima ou para baixo por naipe, uma carta de cada vez. O Ás e o Rei não se encontram.")
            case (.anySuit, .single, .either):
                ("Build up or down by rank, one card at a time. Ace and King do not meet.", "Monte para cima ou para baixo por valor, uma carta de cada vez. O Ás e o Rei não se encontram.")
            case (.alternate, .freeCell, .down):
                ("Build down by alternate color. A sequence may move when the empty columns can hold it.", "Monte em ordem decrescente, alternando as cores. Uma sequência pode ser movida quando as colunas vazias puderem segurá-la.")
            case (.anySuit, .freeCell, .down):
                ("Build down by rank. A sequence may move when the empty columns can hold it.", "Monte em ordem decrescente por valor. Uma sequência pode ser movida quando as colunas vazias puderem segurá-la.")
            case (.alternate, .run, .down):
                ("Build down by alternate color, and an alternating sequence moves as one.", "Monte em ordem decrescente, alternando as cores, e uma sequência alternada se move junta.")
            case (.anySuit, .run, .down):
                ("Build down by rank, and a descending sequence moves as one.", "Monte em ordem decrescente por valor, e uma sequência decrescente se move junta.")
            case (.sameSuit, .run, .down):
                ("Build down by suit, and a same-suit sequence moves as one.", "Monte em ordem decrescente por naipe, e uma sequência do mesmo naipe se move junta.")
            default:
                preconditionFailure("Unsupported open-tableau build")
            }
        }

        private var emptyCopy: (en: String, pt: String) {
            if singleOnEmpty, empty == .any {
                return ("An empty column takes one card, not a sequence.", "Uma coluna vazia recebe uma carta, não uma sequência.")
            }
            switch empty {
            case .any:
                return ("Any card may fill an empty column.", "Qualquer carta pode ocupar uma coluna vazia.")
            case .kings:
                return ("An empty column takes a King.", "Uma coluna vazia recebe um Rei.")
            case .none:
                return ("An empty column stays empty.", "Uma coluna vazia permanece vazia.")
            case .belowBase, .waste:
                preconditionFailure("Unsupported open-tableau empty column")
            }
        }

        private var foundationCopy: (en: String, pt: String) {
            switch foundationBuild {
            case .suit:
                ("Foundations build up by suit from the Ace.", "As fundações sobem por naipe a partir do Ás.")
            case .alternateColor, .alternateFromSuit:
                ("Foundations build up by alternate color from the Ace.", "As fundações sobem alternando as cores a partir do Ás.")
            }
        }

        private var stockCopy: (en: String, pt: String) {
            switch stock {
            case .fanRedeal:
                (
                    "The tableau may be redealt twice. The cards are shuffled into piles of three.",
                    "O tabuleiro pode ser redistribuído duas vezes. As cartas são embaralhadas em pilhas de três."
                )
            case .cruelRedeal:
                (
                    "The tableau may be redealt without shuffling, in packs of four.",
                    "O tabuleiro pode ser redistribuído sem embaralhar, em grupos de quatro."
                )
            case .none:
                ("There is no stock.", "Não há monte.")
            case .waste, .dealRow, .spider:
                preconditionFailure("Unsupported open-tableau stock")
            }
        }
    }

    static let games: [Portrait] = [
        Portrait(variant: .fan, id: "fan", name: "Fan", ptName: "Leque", difficulty: .hard, category: "Fan type", columns: 18, build: .sameSuit, group: .single, empty: .kings, opening: .fan),
        Portrait(variant: .ceilingFan, id: "ceiling-fan", name: "Ceiling Fan", ptName: "Ventilador de Teto", difficulty: .hard, category: "Fan type", columns: 18, build: .alternate, group: .single, empty: .kings, opening: .fan),
        Portrait(variant: .scotchPatience, id: "scotch-patience", name: "Scotch Patience", ptName: "Paciência Escocesa", difficulty: .hard, category: "Fan type", columns: 18, build: .anySuit, group: .single, empty: .none, foundationBuild: .alternateFromSuit, opening: .fan),
        Portrait(variant: .shamrocks, id: "shamrocks", name: "Shamrocks", ptName: "Trevos", difficulty: .hard, category: "Fan type", columns: 18, build: .anySuit, group: .single, empty: .none, direction: .either, maxCards: 3, opening: .fan),
        Portrait(variant: .shamrocksII, id: "shamrocks-ii", name: "Shamrocks II", ptName: "Trevos II", difficulty: .hard, category: "Fan type", columns: 18, build: .anySuit, group: .single, empty: .none, direction: .either, maxCards: 3, buryKings: true, opening: .fan),
        Portrait(variant: .laBelleLucie, id: "la-belle-lucie", name: "La Belle Lucie", ptName: "La Belle Lucie", difficulty: .hard, category: "Fan type", columns: 18, build: .sameSuit, group: .single, empty: .none, stock: .fanRedeal, rounds: 3, opening: .fan),
        Portrait(variant: .superFlowerGarden, id: "super-flower-garden", name: "Super Flower Garden", ptName: "Super Jardim das Flores", difficulty: .hard, category: "Fan type", columns: 18, build: .anySuit, group: .single, empty: .none, stock: .fanRedeal, rounds: 3, opening: .fan),
        Portrait(variant: .trefoil, id: "trefoil", name: "Trefoil", ptName: "Trifólio", difficulty: .hard, category: "Fan type", columns: 16, build: .sameSuit, group: .single, empty: .none, foundationBase: .dealt(.ace), stock: .fanRedeal, rounds: 3, aces: .all, opening: .rows(3)),

        Portrait(variant: .streetsAndAlleys, id: "streets-and-alleys", name: "Streets and Alleys", ptName: "Ruas e Vielas", difficulty: .hard, category: "Beleaguered Castle type", columns: 8, build: .anySuit, group: .freeCell, empty: .any, leave: false, opening: .rowsExtra(6, 4)),
        Portrait(variant: .beleagueredCastle, id: "beleaguered-castle", name: "Beleaguered Castle", ptName: "Castelo Sitiado", difficulty: .hard, category: "Beleaguered Castle type", columns: 8, build: .anySuit, group: .freeCell, empty: .any, leave: false, foundationBase: .dealt(.ace), aces: .all, opening: .rows(6)),
        Portrait(variant: .citadel, id: "citadel", name: "Citadel", ptName: "Cidadela", difficulty: .hard, category: "Beleaguered Castle type", columns: 8, build: .anySuit, group: .freeCell, empty: .any, leave: false, foundationBase: .dealt(.ace), opening: .citadel),
        Portrait(variant: .exiledKings, id: "exiled-kings", name: "Exiled Kings", ptName: "Reis Exilados", difficulty: .hard, category: "Beleaguered Castle type", columns: 8, build: .anySuit, group: .run, empty: .kings, leave: false, foundationBase: .dealt(.ace), opening: .citadel),
        Portrait(variant: .fortress, id: "fortress", name: "Fortress", ptName: "Fortaleza", difficulty: .hard, category: "Beleaguered Castle type", columns: 10, build: .sameSuit, group: .single, empty: .any, direction: .either, opening: .rowsExtra(5, 2)),

        Portrait(variant: .castlesInSpain, id: "castles-in-spain", name: "Castles in Spain", ptName: "Castelos na Espanha", difficulty: .medium, category: "Baker's Dozen type", columns: 13, build: .alternate, group: .freeCell, empty: .any, opening: .rows(4)),
        Portrait(variant: .goodMeasure, id: "good-measure", name: "Good Measure", ptName: "Boa Medida", difficulty: .hard, category: "Baker's Dozen type", columns: 10, build: .anySuit, group: .single, empty: .none, buryKings: true, dealtAces: 2, aces: .two, opening: .rows(5)),
        Portrait(variant: .spanishPatience, id: "spanish-patience", name: "Spanish Patience", ptName: "Paciência Espanhola", difficulty: .hard, category: "Baker's Dozen type", columns: 13, build: .anySuit, group: .single, empty: .none, foundationBuild: .alternateFromSuit, buryKings: true, opening: .rows(4)),
        Portrait(variant: .portugueseSolitaire, id: "portuguese-solitaire", name: "Portuguese Solitaire", ptName: "Paciência Portuguesa", difficulty: .hard, category: "Baker's Dozen type", columns: 13, build: .anySuit, group: .single, empty: .kings, opening: .rows(4)),
        Portrait(variant: .spanishPatienceII, id: "spanish-patience-ii", name: "Spanish Patience II", ptName: "Paciência Espanhola II", difficulty: .hard, category: "Baker's Dozen type", columns: 13, build: .anySuit, group: .single, empty: .any, opening: .rows(4)),
        Portrait(variant: .vineyard, id: "vineyard", name: "Vineyard", ptName: "Vinhedo", difficulty: .hard, category: "Baker's Dozen type", columns: 10, build: .alternate, group: .single, empty: .any, opening: .rowsExtra(5, 2)),
        Portrait(variant: .cruel, id: "cruel", name: "Cruel", ptName: "Cruel", difficulty: .medium, category: "Baker's Dozen type", columns: 12, build: .sameSuit, group: .single, empty: .none, foundationBase: .dealt(.ace), stock: .cruelRedeal, rounds: -1, aces: .all, opening: .rows(4)),
        Portrait(variant: .relaxedCruel, id: "relaxed-cruel", name: "Relaxed Cruel", ptName: "Cruel Relaxado", difficulty: .medium, category: "Baker's Dozen type", columns: 12, build: .sameSuit, group: .run, empty: .none, foundationBase: .dealt(.ace), stock: .cruelRedeal, rounds: -1, aces: .all, opening: .rows(4)),
        Portrait(variant: .martha, id: "martha", name: "Martha", ptName: "Martha", difficulty: .medium, category: "Baker's Dozen type", columns: 12, build: .alternate, group: .freeCell, empty: .any, foundationBase: .dealt(.ace), singleOnEmpty: true, aces: .all, opening: .layered),
        Portrait(variant: .stewart, id: "stewart", name: "Stewart", ptName: "Stewart", difficulty: .medium, category: "Baker's Dozen type", columns: 12, build: .alternate, group: .single, empty: .any, foundationBase: .dealt(.ace), aces: .all, opening: .layered),
        Portrait(variant: .bakersDozenTwo, id: "bakers-dozen-2", name: "Baker's Dozen (2 Decks)", ptName: "Dúzia do Padeiro (2 Baralhos)", difficulty: .hard, category: "Baker's Dozen type", columns: 26, foundations: 8, foundationCopies: 2, decks: 2, build: .anySuit, group: .single, empty: .none, buryKings: true, opening: .rows(4)),

        Portrait(variant: .flowerGarden, id: "flower-garden", name: "Flower Garden", ptName: "Jardim das Flores", difficulty: .hard, category: "Raglan type", columns: 6, reserves: 16, build: .anySuit, group: .single, empty: .any, opening: .rowsThenReserves(6)),
        Portrait(variant: .kingAlbert, id: "king-albert", name: "King Albert", ptName: "Rei Alberto", difficulty: .hard, category: "Raglan type", columns: 9, reserves: 7, build: .alternate, group: .single, empty: .any, opening: .kingAlbert),
        Portrait(variant: .raglan, id: "raglan", name: "Raglan", ptName: "Raglan", difficulty: .hard, category: "Raglan type", columns: 9, reserves: 6, build: .alternate, group: .single, empty: .any, foundationBase: .dealt(.ace), aces: .all, opening: .raglan),
        Portrait(variant: .relaxedRaglan, id: "relaxed-raglan", name: "Relaxed Raglan", ptName: "Raglan Relaxado", difficulty: .hard, category: "Raglan type", columns: 9, reserves: 6, build: .alternate, group: .run, empty: .any, foundationBase: .dealt(.ace), aces: .all, opening: .raglan),
        Portrait(variant: .brigade, id: "brigade", name: "Brigade", ptName: "Brigada", difficulty: .hard, category: "Raglan type", columns: 7, reserves: 13, build: .anySuit, group: .single, empty: .any, foundationBase: .dealt(.ace), aces: .all, opening: .rowsThenReserves(5))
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
            preconditionFailure("Missing open-tableau rules")
        }
        return game
    }
}
