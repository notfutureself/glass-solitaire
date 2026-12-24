import Foundation

/// Shared predicates used by every game. Game types decide which predicate applies;
/// they do not reimplement rank and color arithmetic.
public enum RulePrimitives {
    public enum SuitMatch: Sendable, Equatable {
        case alternateColor
        case sameSuit
        case anySuit
        case sameColor
        /// Any suit except the suit of the card already in play. Thumb and Pouch uses this.
        case otherSuit
    }

    public static func colorsAlternate(_ a: Card, _ b: Card) -> Bool {
        a.suit.isRed != b.suit.isRed
    }

    public static func suitsMatch(_ a: Card, _ b: Card, _ match: SuitMatch) -> Bool {
        switch match {
        case .alternateColor: colorsAlternate(a, b)
        case .sameSuit: a.suit == b.suit
        case .anySuit: true
        case .sameColor: a.suit.isRed == b.suit.isRed
        case .otherSuit: a.suit != b.suit
        }
    }

    /// The first card is the bottom of the moved stack (the card that lands first).
    /// A slice keeps the source pile's indexes, so this walks the collection instead of assuming index 0.
    public static func isDescendingRun<C: Collection>(_ cards: C, suits: SuitMatch, wrap: Bool) -> Bool where C.Element == Card {
        guard let first = cards.first else { return false }
        guard cards.allSatisfy(\.faceUp) else { return false }
        var previous = first
        for card in cards.dropFirst() {
            guard previous.rank.predecessor(wrap: wrap) == card.rank else { return false }
            guard suitsMatch(previous, card, suits) else { return false }
            previous = card
        }
        return true
    }

    public static func isSameSuitDescending<C: Collection>(_ cards: C) -> Bool where C.Element == Card {
        isDescendingRun(cards, suits: .sameSuit, wrap: false)
    }

    /// King through Ace, same suit, bottom to top of the thirteen-card stack.
    public static func isCompleteSuit<C: BidirectionalCollection>(_ cards: C) -> Bool where C.Element == Card {
        guard cards.count == 13, cards.first?.rank == .king, cards.last?.rank == .ace else { return false }
        guard isSameSuitDescending(cards) else { return false }
        return true
    }

    /// Junction when `moving` is placed onto `target` (the current top).
    public static func buildsDown(_ moving: Card, onto target: Card, suits: SuitMatch, wrap: Bool) -> Bool {
        guard target.rank.predecessor(wrap: wrap) == moving.rank else { return false }
        return suitsMatch(target, moving, suits)
    }

    /// Foundation build up. `base` nil means Aces start empty foundations.
    /// A foundation holds at most thirteen cards, so a wrapping build cannot lap itself.
    /// `match` is same suit for a normal foundation and alternate color for Red and Black.
    /// A pile that still has a suit locks only its base card when the build alternates color.
    public static func buildsUpFoundation(
        _ card: Card,
        onto pile: Pile,
        base: Rank?,
        wrap: Bool,
        match: SuitMatch = .sameSuit
    ) -> Bool {
        if pile.cards.count >= 13 {
            return false
        }
        if pile.cards.isEmpty {
            if let suit = pile.suit, card.suit != suit {
                return false
            }
            if let base {
                return card.rank == base
            }
            return card.rank == .ace
        }
        if match == .sameSuit, let suit = pile.suit, card.suit != suit {
            return false
        }
        guard let top = pile.top else { return false }
        guard suitsMatch(top, card, match) else { return false }
        return top.rank.successor(wrap: wrap) == card.rank
    }

    /// Pyramid: Ace is 1 … Queen is 12, and those pairs sum to 13. Kings are removed alone.
    public static func pyramidPairs(_ a: Rank, _ b: Rank) -> Bool {
        a != .king && b != .king && a.rawValue + b.rawValue == 13
    }

    /// Golf and TriPeaks. `wrap` lets a King play on an Ace and the reverse.
    public static func ranksAdjacent(_ a: Rank, _ b: Rank, wrap: Bool) -> Bool {
        if a.successor(wrap: false) == b || a.predecessor(wrap: false) == b {
            return true
        }
        if wrap {
            return (a == .king && b == .ace) || (a == .ace && b == .king)
        }
        return false
    }

    /// FreeCell supermove limit. `emptyColumns` excludes the destination when the
    /// destination itself is an empty column. The source column is not yet empty.
    public static func freeCellCapacity(freeCells: Int, emptyColumns: Int) -> Int {
        let spaces = max(0, freeCells)
        let empties = max(0, emptyColumns)
        var power = 1
        for _ in 0..<empties {
            power *= 2
        }
        return (spaces + 1) * power
    }

    /// A card may move to its foundation without taking away a builder that is still needed.
    /// Both opposite-color foundations must already have reached the previous rank.
    /// With two foundation piles per suit, every pile of that suit must have reached it.
    public static func isSafeFoundationMove(
        _ card: Card,
        foundations: [Pile],
        base: Rank?,
        wrap: Bool
    ) -> Bool {
        let cardSteps: Int
        if let base, wrap {
            cardSteps = card.rank.steps(from: base)
        } else {
            cardSteps = card.rank.rawValue
        }
        // The first two ranks of a foundation never have to stay on the tableau.
        if cardSteps <= 2 {
            return true
        }
        let needed = cardSteps - 1
        for suit in Suit.allCases where suit.isRed != card.suit.isRed {
            let piles = foundations.filter { $0.suit == suit }
            if piles.isEmpty {
                return false
            }
            for pile in piles {
                let reached: Int
                if let top = pile.top {
                    reached = (base != nil && wrap) ? top.rank.steps(from: base!) + 1 : top.rank.rawValue
                } else {
                    reached = 0
                }
                if reached < needed {
                    return false
                }
            }
        }
        return true
    }

    public static func faceUpSuffixCount(_ cards: [Card]) -> Int {
        var count = 0
        for card in cards.reversed() {
            if card.faceUp {
                count += 1
            } else {
                break
            }
        }
        return count
    }
}
