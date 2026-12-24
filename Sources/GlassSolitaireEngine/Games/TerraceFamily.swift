import Foundation

/// Terrace, Queen of Italy, General's Patience, and Big Terrace.
/// The first card played from a column sets the foundation rank.
public struct TerraceGame: SolitaireGame {
    public enum Kind: Sendable {
        case terrace
        case queenOfItaly
        case generalsPatience
        case bigTerrace

        var decks: Int { self == .bigTerrace ? 4 : 2 }
        var columns: Int { self == .bigTerrace ? 11 : 9 }
        var openingColumns: Int { self == .bigTerrace ? 5 : 4 }
        var reserveCount: Int { self == .generalsPatience ? 13 : (self == .bigTerrace ? 19 : 11) }
        var sameSuitFoundations: Bool { self == .generalsPatience }
        var autoFill: Bool { self != .queenOfItaly }
        var moveOffFoundation: Bool { self == .queenOfItaly }

        var id: String {
            switch self {
            case .terrace: "terrace"
            case .queenOfItaly: "queen-of-italy"
            case .generalsPatience: "generals-patience"
            case .bigTerrace: "big-terrace"
            }
        }
    }

    public static func metadata(for kind: Kind) -> GameMetadata {
        switch kind {
        case .terrace:
            GameMetadata(
                id: kind.id,
                name: "Terrace",
                category: "Terrace type",
                difficulty: .hard,
                rulesSummary: "Two decks. Eleven reserve cards, then one card on each of the first four columns. The first card played from a column sets the foundation rank, and it must match that foundation's suit. Foundations then build up by alternate color and wrap. Columns build down by alternate color, one card at a time, and wrap. Empty columns and an empty waste fill by themselves. The reserve plays only to the foundations. No redeal.",
                decks: 2
            )
        case .queenOfItaly:
            GameMetadata(
                id: kind.id,
                name: "Queen of Italy",
                category: "Terrace type",
                difficulty: .medium,
                rulesSummary: "Terrace, except empty columns are not filled from the waste, and a foundation card may be moved back to a column.",
                decks: 2
            )
        case .generalsPatience:
            GameMetadata(
                id: kind.id,
                name: "General's Patience",
                category: "Terrace type",
                difficulty: .medium,
                rulesSummary: "Terrace with thirteen reserve cards. Foundations build up in suit from the rank of the first card, and wrap. Columns build down by alternate color. Empty columns fill from the waste.",
                decks: 2
            )
        case .bigTerrace:
            GameMetadata(
                id: kind.id,
                name: "Big Terrace",
                category: "Terrace type",
                difficulty: .hard,
                rulesSummary: "Four decks. Nineteen reserve cards and eleven columns, with one card on each of the first five. The first card from a column sets the foundation rank. Foundations build up by alternate color and wrap. Empty columns fill from the waste.",
                decks: 4
            )
        }
    }

    public var metadata: GameMetadata { Self.metadata(for: kind) }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public let kind: Kind

    public static let talonIndex = 0
    public static let wasteIndex = 1
    public static let reserveIndex = 2

    public init(kind: Kind, dealNumber: Int = 1) {
        self.kind = kind
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        let foundationCount = kind.decks * 4
        let foundations = Array(3..<(3 + foundationCount))
        let rows = Array((3 + foundationCount)..<(3 + foundationCount + kind.columns))
        return LayoutMap(
            talon: [Self.talonIndex],
            waste: [Self.wasteIndex],
            foundations: foundations,
            tableau: rows,
            reserves: [Self.reserveIndex]
        )
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = ClassicCards.shuffled(copies: kind.decks, seed: seed)
        var piles = [
            Pile(id: Self.talonIndex, kind: .talon, label: "Stock"),
            Pile(id: Self.wasteIndex, kind: .waste, label: "Waste"),
            Pile(id: Self.reserveIndex, kind: .reserve, label: "Reserve")
        ]
        for index in 0..<kind.decks * 4 {
            let suit = Suit(rawValue: index / kind.decks)
            piles.append(Pile(id: piles.count, kind: .foundation, label: "Foundation \(index + 1)", suit: suit))
        }
        for index in 0..<kind.columns {
            piles.append(Pile(id: piles.count, kind: .tableau, label: "Column \(index + 1)"))
        }
        for _ in 0..<kind.reserveCount {
            piles[Self.reserveIndex].cards.append(ClassicCards.take(&deck, faceUp: true))
        }
        for column in layout.tableau.prefix(kind.openingColumns) {
            piles[column].cards = [ClassicCards.take(&deck, faceUp: true)]
        }
        piles[Self.talonIndex].cards = ClassicCards.bury(deck)
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        state.baseRank != nil && !state.piles[Self.talonIndex].cards.isEmpty
    }

    public mutating func performStockDeal() {
        guard canDealStock() else { return }
        state.piles[Self.wasteIndex].cards.append(ClassicCards.take(&state.piles[Self.talonIndex].cards, faceUp: true))
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        for source in playableSources() {
            guard let card = state.piles[source].top else { continue }
            for foundation in layout.foundations where foundationAccepts(card, from: source, pile: foundation) {
                moves.append(Move(
                    action: .transfer(from: source, to: foundation, count: 1),
                    label: "Build \(card.displayName)",
                    hintScore: state.baseRank == nil ? 860 : 740
                ))
            }
            if state.baseRank != nil, source != Self.reserveIndex {
                for row in layout.tableau where row != source && rowAccepts(card, from: source, pile: row) {
                    moves.append(Move(
                        action: .transfer(from: source, to: row, count: 1),
                        label: "Play \(card.displayName)",
                        hintScore: 420
                    ))
                }
            }
        }
        if canDealStock() {
            moves.append(Move(action: .stockDeal, label: "Deal from the stock", hintScore: 40))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        case .transfer(let from, let to, _):
            guard var card = state.piles[from].cards.popLast() else { return }
            card.faceUp = true
            let opening = state.baseRank == nil && layout.foundations.contains(to)
            state.piles[to].cards.append(card)
            if opening {
                state.baseRank = card.rank
                if kind.autoFill {
                    for row in layout.tableau where state.piles[row].cards.isEmpty && !state.piles[Self.talonIndex].cards.isEmpty {
                        state.piles[row].cards = [ClassicCards.take(&state.piles[Self.talonIndex].cards, faceUp: true)]
                    }
                    if !state.piles[Self.talonIndex].cards.isEmpty {
                        state.piles[Self.wasteIndex].cards = [ClassicCards.take(&state.piles[Self.talonIndex].cards, faceUp: true)]
                    }
                }
            } else if kind.autoFill {
                fillEmpties()
            }
            recomputeScore()
        default:
            break
        }
    }

    public func canPickUp(pile: Int, at index: Int) -> Bool {
        guard playableSources().contains(pile), state.piles.indices.contains(pile) else { return false }
        let cards = state.piles[pile].cards
        guard cards.indices.contains(index), index == cards.count - 1 else { return false }
        return cards[index].faceUp
    }

    public func isWonState() -> Bool {
        layout.foundations.allSatisfy { state.piles[$0].cards.count == 13 }
    }

    private func playableSources() -> [Int] {
        var sources = layout.tableau + [Self.reserveIndex, Self.wasteIndex]
        if kind.moveOffFoundation {
            sources += layout.foundations
        }
        return sources
    }

    private func foundationAccepts(_ card: Card, from source: Int, pile: Int) -> Bool {
        let foundation = state.piles[pile]
        guard foundation.cards.count < 13 else { return false }
        guard let suit = foundation.suit, card.suit == suit || foundation.cards.last != nil else {
            return false
        }
        if foundation.cards.isEmpty {
            if state.baseRank == nil {
                return layout.tableau.contains(source) && card.suit == suit
            }
            return card.rank == state.baseRank && card.suit == suit
        }
        guard let top = foundation.top, top.rank.successor(wrap: true) == card.rank else { return false }
        if kind.sameSuitFoundations {
            return card.suit == top.suit
        }
        return card.suit.isRed != top.suit.isRed
    }

    private func rowAccepts(_ card: Card, from source: Int, pile: Int) -> Bool {
        guard state.baseRank != nil, source != Self.reserveIndex else { return false }
        let row = state.piles[pile]
        guard let top = row.top else { return true }
        return top.rank.predecessor(wrap: true) == card.rank && card.suit.isRed != top.suit.isRed
    }

    private mutating func fillEmpties() {
        if state.piles[Self.wasteIndex].cards.isEmpty, !state.piles[Self.talonIndex].cards.isEmpty {
            state.piles[Self.wasteIndex].cards = [ClassicCards.take(&state.piles[Self.talonIndex].cards, faceUp: true)]
        }
        for row in layout.tableau where state.piles[row].cards.isEmpty {
            guard let card = state.piles[Self.wasteIndex].cards.popLast() else { break }
            state.piles[row].cards = [card]
            if state.piles[Self.wasteIndex].cards.isEmpty, !state.piles[Self.talonIndex].cards.isEmpty {
                state.piles[Self.wasteIndex].cards = [ClassicCards.take(&state.piles[Self.talonIndex].cards, faceUp: true)]
            }
        }
    }

    private mutating func recomputeScore() {
        state.score = layout.foundations.reduce(0) { $0 + state.piles[$1].cards.count }
    }
}

extension TerraceGame {
    static var translations: [String: GameTranslation] {
        [
            "terrace": GameTranslation(
                name: "Terraço",
                rules: "Dois baralhos. Onze cartas na reserva e uma carta em cada uma das quatro primeiras colunas. A primeira carta jogada de uma coluna define o valor das fundações e precisa ser do naipe daquela fundação. As fundações sobem alternando as cores e dão a volta. As colunas descem alternando as cores, uma carta de cada vez, e dão a volta. Colunas vazias e um descarte vazio se preenchem sozinhos. A reserva joga só nas fundações. Sem nova distribuição."
            ),
            "queen-of-italy": GameTranslation(
                name: "Rainha da Itália",
                rules: "Terraço, mas as colunas vazias não são preenchidas pelo descarte, e uma carta da fundação pode voltar para uma coluna."
            ),
            "generals-patience": GameTranslation(
                name: "Paciência do General",
                rules: "Terraço com treze cartas na reserva. As fundações sobem por naipe a partir do valor da primeira carta e dão a volta. As colunas descem alternando as cores. Colunas vazias são preenchidas pelo descarte."
            ),
            "big-terrace": GameTranslation(
                name: "Terraço Grande",
                rules: "Quatro baralhos. Dezenove cartas na reserva e onze colunas, com uma carta em cada uma das cinco primeiras. A primeira carta de uma coluna define o valor das fundações. As fundações sobem alternando as cores e dão a volta. Colunas vazias são preenchidas pelo descarte."
            )
        ]
    }
}
