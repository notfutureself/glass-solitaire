import Foundation

/// Golf and the close relatives that only change the wrap, the Kings, or the size of the deal.
public struct GolfGame: SolitaireGame {
    public enum Kind: Sendable {
        case classic
        case relaxed
        case deadKing
        case double

        var columns: Int { self == .double ? 9 : 7 }
        var rows: Int { self == .double ? 7 : 5 }
        var decks: Int { self == .double ? 2 : 1 }
        var wraps: Bool { self == .relaxed }
        var kingsPlay: Bool { self != .deadKing }
    }

    public static let metadata = GameMetadata(
        id: "golf",
        name: "Golf",
        category: "Golf type",
        difficulty: .easy,
        rulesSummary: "Seven columns of five cards, all face up. Only the top card of a column plays, and only onto the waste, one rank higher or lower regardless of suit. A King does not meet an Ace. Draw one card. No redeal. Clear the columns.",
        decks: 1
    )

    public static func metadata(for kind: Kind) -> GameMetadata {
        switch kind {
        case .classic:
            metadata
        case .relaxed:
            GameMetadata(
                id: "relaxed-golf",
                name: "Relaxed Golf",
                category: "Golf type",
                difficulty: .easy,
                rulesSummary: "Golf, and a King meets an Ace. Seven columns of five face-up cards. Play the top card one rank up or down onto the waste, of any suit. Draw one card. No redeal. Clear the columns.",
                decks: 1
            )
        case .deadKing:
            GameMetadata(
                id: "dead-king-golf",
                name: "Dead King Golf",
                category: "Golf type",
                difficulty: .easy,
                rulesSummary: "Golf, except a King never plays and nothing plays onto a King. Seven columns of five face-up cards. Other cards play one rank up or down onto the waste. Draw one card. No redeal. Clear the columns.",
                decks: 1
            )
        case .double:
            GameMetadata(
                id: "double-golf",
                name: "Double Golf",
                category: "Golf type",
                difficulty: .easy,
                rulesSummary: "Two decks. Nine columns of seven face-up cards. Play the top card one rank up or down onto the waste. A King does not meet an Ace. Draw one card. No redeal. Clear the columns.",
                decks: 2
            )
        }
    }

    public var metadata: GameMetadata { Self.metadata(for: kind) }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public let kind: Kind

    public static let columnCount = 7
    public static let rows = 5

    public init(kind: Kind = .classic, dealNumber: Int = 1) {
        self.kind = kind
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(talon: [0], waste: [1], tableau: Array(2..<(2 + kind.columns)))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = Deck.standard(copies: kind.decks)
        var rng = SeededRNG(seed: seed)
        rng.shuffle(&deck)
        var piles = [
            Pile(id: 0, kind: .talon, label: "Stock"),
            Pile(id: 1, kind: .waste, label: "Waste")
        ]
        for index in 0..<kind.columns {
            piles.append(Pile(id: 2 + index, kind: .tableau, label: "Column \(index + 1)"))
        }
        for _ in 0..<kind.rows {
            for column in 2..<piles.count {
                var card = deck.removeLast()
                card.faceUp = true
                piles[column].cards.append(card)
            }
        }
        var waste = deck.removeLast()
        waste.faceUp = true
        piles[1].cards = [waste]
        piles[0].cards = deck.map { card in
            var dealt = card
            dealt.faceUp = false
            return dealt
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        StockCycling.canDraw(
            talonCount: state.piles[0].cards.count,
            wasteCount: state.piles[1].cards.count,
            round: state.round,
            maxRounds: state.maxRounds
        )
    }

    public mutating func performStockDeal() {
        StockCycling.draw(state: &state, talon: 0, waste: 1, count: 1, keepTalonTopFaceUp: false)
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        guard let waste = state.piles[1].top else { return moves }
        for column in layout.tableau {
            guard let card = state.piles[column].top else { continue }
            guard plays(card, onto: waste) else { continue }
            moves.append(Move(
                action: .transfer(from: column, to: 1, count: 1),
                label: "Play \(card.displayName) onto \(waste.displayName)",
                hintScore: 520 + state.piles[column].cards.count
            ))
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
        case .transfer(let from, let to, let count):
            let moved = Array(state.piles[from].cards.suffix(count))
            state.piles[from].cards.removeLast(count)
            state.piles[to].cards.append(contentsOf: moved)
            recomputeScore()
        default:
            break
        }
    }

    public func canPickUp(pile: Int, at index: Int) -> Bool {
        guard layout.tableau.contains(pile), state.piles.indices.contains(pile) else { return false }
        let cards = state.piles[pile].cards
        guard cards.indices.contains(index), index == cards.count - 1 else { return false }
        return cards[index].faceUp
    }

    public func isWonState() -> Bool {
        layout.tableau.allSatisfy { state.piles[$0].cards.isEmpty }
    }

    /// Every column plays by the same rank rule, so the solver may sort them in the position key.
    public func solverSymmetryGroups() -> [[Int]] {
        layout.tableau.count > 1 ? [layout.tableau] : []
    }

    private func plays(_ card: Card, onto waste: Card) -> Bool {
        if !kind.kingsPlay, card.rank == .king || waste.rank == .king {
            return false
        }
        return RulePrimitives.ranksAdjacent(card.rank, waste.rank, wrap: kind.wraps)
    }

    private mutating func recomputeScore() {
        let left = layout.tableau.reduce(0) { $0 + state.piles[$1].cards.count }
        state.score = kind.columns * kind.rows - left
    }
}
