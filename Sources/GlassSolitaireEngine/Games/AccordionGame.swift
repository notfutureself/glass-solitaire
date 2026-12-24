import Foundation

/// Accordion. Cards sit in one row. A card may move one or three places to the left
/// onto a card of the same suit or rank. The covered card is removed and the row closes up.
public struct AccordionGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "accordion",
        name: "Accordion",
        category: "Accordion type",
        difficulty: .medium,
        rulesSummary: "Deal three cards, then one at a time to the end of the row. Move a card one or three places to the left onto a card of the same suit or the same rank. The covered card is removed and the gap closes. Finish with a single card.",
        decks: 1
    )

    public enum Style: Sendable {
        /// One or three places to the left. One card remains.
        case classic
        /// One or three places, either direction. One card remains.
        case relaxed
        /// Two or three places to the left. Two cards remain.
        case skidoo
        /// Classic moves with two decks. One card remains.
        case twoDecks

        var distances: [Int] {
            switch self {
            case .classic, .relaxed, .twoDecks: [1, 3]
            case .skidoo: [2, 3]
            }
        }

        var leftOnly: Bool { self != .relaxed }
        var decks: Int { self == .twoDecks ? 2 : 1 }
        var remainder: Int { self == .skidoo ? 2 : 1 }
    }

    public static func metadata(for style: Style) -> GameMetadata {
        switch style {
        case .classic:
            return metadata
        case .relaxed:
            return GameMetadata(
                id: "relaxed-accordion",
                name: "Relaxed Accordion",
                category: "Accordion type",
                difficulty: .medium,
                rulesSummary: "Accordion, and a card may move one or three places to the left or to the right onto the same suit or the same rank. The covered card is removed and the gap closes. Deal one card at a time. Finish with a single card.",
                decks: 1
            )
        case .skidoo:
            return GameMetadata(
                id: "23-skidoo",
                name: "23 Skidoo",
                category: "Accordion type",
                difficulty: .medium,
                rulesSummary: "Deal three cards, then one at a time. Move a card two or three places to the left onto the same suit or the same rank. The covered card is removed and the gap closes. Finish with two cards.",
                decks: 1
            )
        case .twoDecks:
            return GameMetadata(
                id: "accordion-2",
                name: "Accordion (2 Decks)",
                category: "Accordion type",
                difficulty: .hard,
                rulesSummary: "Accordion with two decks. Deal three cards, then one at a time. Move a card one or three places to the left onto the same suit or the same rank. The covered card is removed. Finish with a single card.",
                decks: 2
            )
        }
    }

    public var metadata: GameMetadata { Self.metadata(for: style) }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public let style: Style

    public static let rowIndex = 0
    public static let foundationIndex = 1
    public static let talonIndex = 2

    public init(style: Style = .classic, dealNumber: Int = 1) {
        self.style = style
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(
            talon: [Self.talonIndex],
            foundations: [Self.foundationIndex],
            special: [Self.rowIndex]
        )
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = Deck.standard(copies: style.decks)
        var rng = SeededRNG(seed: seed)
        rng.shuffle(&deck)
        var piles = [
            Pile(id: Self.rowIndex, kind: .tableau, label: "Row"),
            Pile(id: Self.foundationIndex, kind: .foundation, label: "Discard"),
            Pile(id: Self.talonIndex, kind: .talon, label: "Stock")
        ]
        for _ in 0..<3 {
            var card = deck.removeLast()
            card.faceUp = true
            piles[Self.rowIndex].cards.append(card)
        }
        piles[Self.talonIndex].cards = deck.map { card in
            var dealt = card
            dealt.faceUp = false
            return dealt
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        !state.piles[Self.talonIndex].cards.isEmpty
    }

    public mutating func performStockDeal() {
        guard !state.piles[Self.talonIndex].cards.isEmpty else { return }
        var card = state.piles[Self.talonIndex].cards.removeLast()
        card.faceUp = true
        state.piles[Self.rowIndex].cards.append(card)
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        let row = state.piles[Self.rowIndex].cards
        var moves: [Move] = []
        for index in row.indices {
            for distance in style.distances {
                let destinations = style.leftOnly ? [index - distance] : [index - distance, index + distance]
                for destination in destinations {
                    guard row.indices.contains(destination) else { continue }
                    let moving = row[index]
                    let covered = row[destination]
                    guard moving.suit == covered.suit || moving.rank == covered.rank else { continue }
                    let rankBonus = moving.rank == covered.rank ? 40 : 0
                    let directionBonus = destination < index ? 20 : 0
                    let longJump = distance == (style.distances.max() ?? distance)
                    moves.append(Move(
                        action: .accordion(fromIndex: index, toIndex: destination),
                        label: "Move \(moving.displayName) onto \(covered.displayName)",
                        hintScore: (longJump ? 620 : 520) + rankBonus + directionBonus
                    ))
                }
            }
        }
        if canDealStock() {
            moves.append(Move(action: .stockDeal, label: "Deal a card", hintScore: 40))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        case .accordion(let fromIndex, let toIndex):
            var row = state.piles[Self.rowIndex].cards
            guard row.indices.contains(fromIndex), row.indices.contains(toIndex), fromIndex != toIndex else { return }
            let moving = row[fromIndex]
            let covered = row[toIndex]
            if fromIndex > toIndex {
                row.remove(at: fromIndex)
                row.remove(at: toIndex)
                row.insert(moving, at: toIndex)
            } else {
                row.remove(at: toIndex)
                row.remove(at: fromIndex)
                row.insert(moving, at: toIndex - 1)
            }
            var discarded = covered
            discarded.faceUp = true
            state.piles[Self.foundationIndex].cards.append(discarded)
            state.piles[Self.rowIndex].cards = row
            recomputeScore()
        default:
            break
        }
    }

    public func canPickUp(pile: Int, at index: Int) -> Bool {
        guard pile == Self.rowIndex, state.piles.indices.contains(pile) else { return false }
        let cards = state.piles[pile].cards
        guard cards.indices.contains(index) else { return false }
        return cards[index].faceUp
    }

    public func isWonState() -> Bool {
        state.piles[Self.rowIndex].cards.count == style.remainder
            && state.piles[Self.talonIndex].cards.isEmpty
    }

    private mutating func recomputeScore() {
        state.score = state.piles[Self.foundationIndex].cards.count
    }
}
