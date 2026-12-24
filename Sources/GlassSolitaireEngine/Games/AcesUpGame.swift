import Foundation

/// Aces Up. Four columns. A top card may be discarded when a higher card of the same suit,
/// or an Ace, is also on top. Aces are high and stay. Empty columns take one card.
public struct AcesUpGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "aces-up",
        name: "Aces Up",
        category: "Aces Up type",
        difficulty: .easy,
        rulesSummary: "Deal four cards. Discard a top card when another top card of the same suit is higher. Aces are high and cannot be discarded. Move a top card into an empty column. Deal a fresh row of four. Finish with one Ace in each column.",
        decks: 1
    )

    public var metadata: GameMetadata { Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int

    public static let columns = 4

    public init(dealNumber: Int = 1) {
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(talon: [0], foundations: [1], tableau: Array(2..<(2 + Self.columns)))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = Deck.standard()
        var rng = SeededRNG(seed: seed)
        rng.shuffle(&deck)
        var piles = [
            Pile(id: 0, kind: .talon, label: "Stock"),
            Pile(id: 1, kind: .foundation, label: "Discard")
        ]
        for index in 0..<Self.columns {
            piles.append(Pile(id: 2 + index, kind: .tableau, label: "Column \(index + 1)"))
        }
        for column in 2..<piles.count {
            var card = deck.removeLast()
            card.faceUp = true
            piles[column].cards = [card]
        }
        piles[0].cards = deck.map { card in
            var dealt = card
            dealt.faceUp = false
            return dealt
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        !state.piles[0].cards.isEmpty
    }

    public mutating func performStockDeal() {
        for column in layout.tableau where !state.piles[0].cards.isEmpty {
            var card = state.piles[0].cards.removeLast()
            card.faceUp = true
            state.piles[column].cards.append(card)
        }
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        for source in layout.tableau {
            guard let card = state.piles[source].top else { continue }
            if canDiscard(card, from: source) {
                moves.append(Move(
                    action: .singleRemove(pile: source),
                    label: "Discard \(card.displayName)",
                    hintScore: 780
                ))
            }
            for destination in layout.tableau where destination != source && state.piles[destination].cards.isEmpty {
                moves.append(Move(
                    action: .transfer(from: source, to: destination, count: 1),
                    label: "Move \(card.displayName) to \(state.piles[destination].label)",
                    hintScore: 400
                ))
            }
        }
        if canDealStock() {
            moves.append(Move(action: .stockDeal, label: "Deal a row", hintScore: 40))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        case .singleRemove(let pile):
            guard var card = state.piles[pile].cards.popLast() else { return }
            card.faceUp = true
            state.piles[1].cards.append(card)
            recomputeScore()
        case .transfer(let from, let to, _):
            guard var card = state.piles[from].cards.popLast() else { return }
            card.faceUp = true
            state.piles[to].cards.append(card)
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        guard state.piles[1].cards.count == 48 else { return false }
        return layout.tableau.allSatisfy { pile in
            state.piles[pile].cards.count == 1 && state.piles[pile].cards[0].rank == .ace
        }
    }

    private func canDiscard(_ card: Card, from source: Int) -> Bool {
        guard card.rank != .ace else { return false }
        for column in layout.tableau where column != source {
            guard let other = state.piles[column].top, other.suit == card.suit else { continue }
            if other.rank == .ace || other.rank.rawValue > card.rank.rawValue {
                return true
            }
        }
        return false
    }

    private mutating func recomputeScore() {
        state.score = state.piles[1].cards.count
    }
}
