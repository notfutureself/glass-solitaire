import Foundation

/// Where a pile sits in the tableau. Standard solitaire pile roles.
public enum PileKind: String, Codable, Sendable, Hashable, CaseIterable {
    case talon
    case waste
    case foundation
    case tableau
    case reserve
    case freeCell
}

/// An ordered pile. Index 0 is the bottom of the pile; the last card is the top.
public struct Pile: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: Int
    public var kind: PileKind
    public var cards: [Card]
    public var label: String
    /// Suit locked to a foundation, when the pile only accepts one suit.
    public var suit: Suit?

    public init(id: Int, kind: PileKind, cards: [Card] = [], label: String, suit: Suit? = nil) {
        self.id = id
        self.kind = kind
        self.cards = cards
        self.label = label
        self.suit = suit
    }

    public var isEmpty: Bool { cards.isEmpty }

    public var top: Card? { cards.last }

    public func suffix(_ count: Int) -> [Card] {
        guard count > 0, count <= cards.count else { return [] }
        return Array(cards.suffix(count))
    }
}

/// Stable pile index groups so the interface can lay a game out without knowing each ruleset.
public struct LayoutMap: Codable, Equatable, Hashable, Sendable {
    public var talon: [Int]
    public var waste: [Int]
    public var foundations: [Int]
    public var tableau: [Int]
    public var freeCells: [Int]
    public var reserves: [Int]
    /// Ordered play positions that are not simple columns (pyramid, peaks).
    public var special: [Int]

    public init(
        talon: [Int] = [],
        waste: [Int] = [],
        foundations: [Int] = [],
        tableau: [Int] = [],
        freeCells: [Int] = [],
        reserves: [Int] = [],
        special: [Int] = []
    ) {
        self.talon = talon
        self.waste = waste
        self.foundations = foundations
        self.tableau = tableau
        self.freeCells = freeCells
        self.reserves = reserves
        self.special = special
    }

    public var allPlayable: [Int] {
        waste + foundations + tableau + freeCells + reserves + special
    }

    /// Every pile index this layout names, including the stock.
    public var referencedPiles: [Int] {
        talon + waste + foundations + tableau + freeCells + reserves + special
    }

    /// Indices a previous game's slots would use that do not exist in a pile array of `pileCount`.
    public func indicesOutside(pileCount: Int) -> [Int] {
        referencedPiles.filter { $0 < 0 || $0 >= pileCount }
    }

    /// True when every pile index is named once and every name is inside `0..<pileCount`.
    public func isConsistent(pileCount: Int) -> Bool {
        let refs = referencedPiles
        guard refs.count == pileCount, Set(refs).count == refs.count else { return false }
        return indicesOutside(pileCount: pileCount).isEmpty
    }
}
