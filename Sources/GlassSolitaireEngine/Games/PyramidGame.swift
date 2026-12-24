import Foundation

/// Pyramid, following PySol's face-up stock: the top stock card and the waste are both in play.
/// Pairs sum to 13. Kings leave alone. Three passes through the stock.
public struct PyramidGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "pyramid",
        name: "Pyramid",
        category: "Pairing type",
        difficulty: .medium,
        rulesSummary: "Twenty-eight cards form a pyramid. A card is free when nothing covers it. Remove a King alone, or two free cards whose ranks sum to 13, including the waste and the face-up stock card. Draw the stock one card at a time. The waste may be turned twice more, for three passes in all. Clear every card.",
        decks: 1
    )

    public static let relaxedMetadata = GameMetadata(
        id: "relaxed-pyramid",
        name: "Relaxed Pyramid",
        category: "Pairing type",
        difficulty: .medium,
        rulesSummary: "The Pyramid deal. A card is free when nothing covers it. Remove a King alone, or two free cards whose ranks sum to 13, including the waste and the face-up stock card. Draw one card, with three passes. The pyramid itself must be cleared. Cards may remain in the stock.",
        decks: 1
    )

    public enum Clearance: Sendable { case allCards, pyramidOnly }

    public var metadata: GameMetadata { clearance == .pyramidOnly ? Self.relaxedMetadata : Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public let clearance: Clearance

    public static let pyramidCount = 28
    public static let talonIndex = 0
    public static let wasteIndex = 1
    public static let foundationIndex = 2
    public static let pyramidStart = 3

    public init(clearance: Clearance = .allCards, dealNumber: Int = 1) {
        self.clearance = clearance
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(
            talon: [Self.talonIndex],
            waste: [Self.wasteIndex],
            foundations: [Self.foundationIndex],
            special: Array(Self.pyramidStart..<(Self.pyramidStart + Self.pyramidCount))
        )
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = Deck.standard()
        var rng = SeededRNG(seed: seed)
        rng.shuffle(&deck)
        var piles = Self.emptyPiles()
        for offset in 0..<Self.pyramidCount {
            var card = deck.removeLast()
            card.faceUp = true
            piles[Self.pyramidStart + offset].cards = [card]
        }
        var waste = deck.removeLast()
        waste.faceUp = true
        piles[Self.wasteIndex].cards = [waste]
        piles[Self.talonIndex].cards = deck
        if let top = piles[Self.talonIndex].cards.indices.last {
            piles[Self.talonIndex].cards[top].faceUp = true
        }
        state = GameState(
            piles: piles,
            seed: seed,
            dealNumber: number,
            round: 1,
            maxRounds: 3
        )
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
            keepTalonTopFaceUp: true
        )
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        let free = freePiles()
        var moves: [Move] = []
        for pile in free {
            guard let card = state.piles[pile].top else { continue }
            if card.rank == .king {
                moves.append(Move(
                    action: .singleRemove(pile: pile),
                    label: "Remove the King of \(card.suit.name)",
                    hintScore: HintEngine.safeFoundationScore
                ))
            }
        }
        for leftIndex in free.indices {
            for rightIndex in free.indices where rightIndex > leftIndex {
                let left = free[leftIndex]
                let right = free[rightIndex]
                guard let a = state.piles[left].top, let b = state.piles[right].top else { continue }
                guard RulePrimitives.pyramidPairs(a.rank, b.rank) else { continue }
                let uncover = coversCount(left) + coversCount(right)
                moves.append(Move(
                    action: .pairRemove(first: left, second: right),
                    label: "Pair \(a.displayName) with \(b.displayName)",
                    hintScore: 560 + uncover * 40
                ))
            }
        }
        if canDealStock() {
            let recycling = state.piles[Self.talonIndex].cards.isEmpty
            moves.append(Move(
                action: .stockDeal,
                label: recycling ? "Turn the waste" : "Deal from the stock",
                hintScore: 40
            ))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        case .singleRemove(let pile):
            discard(pile)
        case .pairRemove(let first, let second):
            discard(first)
            discard(second)
        default:
            break
        }
        recomputeScore()
    }

    public func isWonState() -> Bool {
        if clearance == .pyramidOnly {
            return layout.special.allSatisfy { state.piles[$0].cards.isEmpty }
        }
        return state.piles[Self.foundationIndex].cards.count == 52
    }

    /// Row and column of a pyramid pile, with the apex at row 0.
    public static func position(ofPile pile: Int) -> (row: Int, column: Int)? {
        let index = pile - pyramidStart
        guard index >= 0, index < pyramidCount else { return nil }
        var row = 0
        var start = 0
        while start + row + 1 <= index {
            start += row + 1
            row += 1
        }
        return (row, index - start)
    }

    public func canPickUp(pile: Int, at index: Int) -> Bool {
        guard state.piles.indices.contains(pile) else { return false }
        let cards = state.piles[pile].cards
        guard cards.indices.contains(index), index == cards.count - 1 else { return false }
        return isFree(pile)
    }

    public func isFree(_ pile: Int) -> Bool {
        guard state.piles.indices.contains(pile), state.piles[pile].top?.faceUp == true else { return false }
        if pile == Self.talonIndex || pile == Self.wasteIndex {
            return true
        }
        guard let position = Self.position(ofPile: pile) else { return false }
        if position.row >= 6 {
            return true
        }
        let start = (0...position.row).reduce(0) { $0 + $1 }
        let belowStart = start + position.row + 1
        let covers = [belowStart + position.column, belowStart + position.column + 1]
        return covers.allSatisfy { state.piles[Self.pyramidStart + $0].cards.isEmpty }
    }
}

extension PyramidGame {
    private static func emptyPiles() -> [Pile] {
        var piles = [
            Pile(id: talonIndex, kind: .talon, label: "Stock"),
            Pile(id: wasteIndex, kind: .waste, label: "Waste"),
            Pile(id: foundationIndex, kind: .foundation, label: "Discard")
        ]
        for index in 0..<pyramidCount {
            piles.append(Pile(id: pyramidStart + index, kind: .tableau, label: "Pyramid \(index + 1)"))
        }
        return piles
    }

    private func freePiles() -> [Int] {
        var piles: [Int] = []
        if isFree(Self.talonIndex) { piles.append(Self.talonIndex) }
        if isFree(Self.wasteIndex) { piles.append(Self.wasteIndex) }
        for pile in layout.special where isFree(pile) {
            piles.append(pile)
        }
        return piles
    }

    private func coversCount(_ pile: Int) -> Int {
        guard let position = Self.position(ofPile: pile), position.row > 0 else { return 0 }
        return 7 - position.row
    }

    private mutating func discard(_ pile: Int) {
        guard var card = state.piles[pile].cards.popLast() else { return }
        card.faceUp = true
        state.piles[Self.foundationIndex].cards.append(card)
        if pile == Self.talonIndex, let top = state.piles[pile].cards.indices.last {
            state.piles[pile].cards[top].faceUp = true
        }
    }

    private mutating func recomputeScore() {
        state.score = state.piles[Self.foundationIndex].cards.count
    }
}
