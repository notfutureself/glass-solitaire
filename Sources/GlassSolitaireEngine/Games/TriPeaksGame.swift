import Foundation

/// TriPeaks. Three peaks of overlapping cards over a row of ten. Play one rank up or down
/// onto the waste, wrapping between King and Ace. Uncovered cards turn face up.
public struct TriPeaksGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "tripeaks",
        name: "TriPeaks",
        category: "Golf type",
        difficulty: .easy,
        rulesSummary: "Three peaks sit on a row of ten cards. A card plays when both cards covering it are gone. It must be one rank higher or lower than the waste, of any suit, and a King meets an Ace. Uncovered cards turn face up. Draw one card. No redeal. Clear the peaks.",
        decks: 1
    )

    public static let openMetadata = GameMetadata(
        id: "tripeaks-open",
        name: "TriPeaks Open",
        category: "Golf type",
        difficulty: .easy,
        rulesSummary: "TriPeaks with every card face up. Three peaks sit on a row of ten. A card plays when both cards covering it are gone, one rank higher or lower than the waste, and a King meets an Ace. Draw one card. No redeal. Clear the peaks.",
        decks: 1
    )

    public var metadata: GameMetadata { open ? Self.openMetadata : Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public let open: Bool

    public static let peakCount = 28
    public static let talonIndex = 0
    public static let wasteIndex = 1
    public static let peakStart = 2
    /// PySol `ThreePeaks_RowStack.STEP`: from a card, step ahead and test the two cards there.
    static let coverStep = [3, 4, 5, 6, 6, 7, 7, 8, 8, 9, 9, 9, 9, 9, 9, 9, 9, 9]

    public init(open: Bool = false, dealNumber: Int = 1) {
        self.open = open
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(
            talon: [Self.talonIndex],
            waste: [Self.wasteIndex],
            special: Array(Self.peakStart..<(Self.peakStart + Self.peakCount))
        )
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = Deck.standard()
        var rng = SeededRNG(seed: seed)
        rng.shuffle(&deck)
        var piles = [
            Pile(id: Self.talonIndex, kind: .talon, label: "Stock"),
            Pile(id: Self.wasteIndex, kind: .waste, label: "Waste")
        ]
        for index in 0..<Self.peakCount {
            piles.append(Pile(id: Self.peakStart + index, kind: .tableau, label: "Peak \(index + 1)"))
        }
        for index in 0..<18 {
            var card = deck.removeLast()
            card.faceUp = open
            piles[Self.peakStart + index].cards = [card]
        }
        for index in 18..<Self.peakCount {
            var card = deck.removeLast()
            card.faceUp = true
            piles[Self.peakStart + index].cards = [card]
        }
        var waste = deck.removeLast()
        waste.faceUp = true
        piles[Self.wasteIndex].cards = [waste]
        piles[Self.talonIndex].cards = deck.map { card in
            var dealt = card
            dealt.faceUp = false
            return dealt
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        revealUncovered()
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        StockCycling.canDraw(
            talonCount: state.piles[Self.talonIndex].cards.count,
            wasteCount: state.piles[Self.wasteIndex].cards.count,
            round: state.round,
            maxRounds: state.maxRounds
        )
    }

    public mutating func performStockDeal() {
        StockCycling.draw(
            state: &state,
            talon: Self.talonIndex,
            waste: Self.wasteIndex,
            count: 1,
            keepTalonTopFaceUp: false
        )
        state.sequence = 0
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        guard let waste = state.piles[Self.wasteIndex].top else { return moves }
        for pile in layout.special where isFree(pile) {
            guard let card = state.piles[pile].top else { continue }
            guard RulePrimitives.ranksAdjacent(card.rank, waste.rank, wrap: true) else { continue }
            moves.append(Move(
                action: .transfer(from: pile, to: Self.wasteIndex, count: 1),
                label: "Play \(card.displayName) onto \(waste.displayName)",
                hintScore: 540 + (pile - Self.peakStart < 18 ? 30 : 0)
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
        case .transfer(let from, let to, _):
            guard var card = state.piles[from].cards.popLast() else { return }
            card.faceUp = true
            state.piles[to].cards.append(card)
            state.sequence = DealNumberLimits.incremented(state.sequence)
            revealUncovered()
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        layout.special.allSatisfy { state.piles[$0].cards.isEmpty }
    }

    public func canPickUp(pile: Int, at index: Int) -> Bool {
        guard state.piles.indices.contains(pile) else { return false }
        let cards = state.piles[pile].cards
        guard cards.indices.contains(index), index == cards.count - 1 else { return false }
        return isFree(pile)
    }

    public func isFree(_ pile: Int) -> Bool {
        let index = pile - Self.peakStart
        guard (0..<Self.peakCount).contains(index), state.piles[pile].top != nil else { return false }
        return isExposed(pile) && state.piles[pile].top?.faceUp == true
    }
}

extension TriPeaksGame {
    private mutating func revealUncovered() {
        for pile in layout.special where !blocked(pile) {
            guard let top = state.piles[pile].cards.indices.last, !state.piles[pile].cards[top].faceUp else { continue }
            state.piles[pile].cards[top].faceUp = true
        }
    }

    private func blocked(_ pile: Int) -> Bool {
        !isExposed(pile)
    }

    private func isExposed(_ pile: Int) -> Bool {
        let index = pile - Self.peakStart
        guard (0..<Self.peakCount).contains(index) else { return false }
        var cursor = index
        while cursor < Self.coverStep.count {
            cursor += Self.coverStep[cursor]
            if cursor >= Self.peakCount { break }
            for offset in 0..<2 where cursor + offset < Self.peakCount {
                if !state.piles[Self.peakStart + cursor + offset].cards.isEmpty {
                    return false
                }
            }
        }
        return true
    }

    private mutating func recomputeScore() {
        let left = layout.special.reduce(0) { $0 + state.piles[$1].cards.count }
        state.score = Self.peakCount - left
    }
}
