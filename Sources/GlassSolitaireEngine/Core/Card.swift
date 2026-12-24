import Foundation

/// French-deck suit. Raw values match a stable foundation order: clubs, diamonds, hearts, spades.
public enum Suit: Int, Codable, CaseIterable, Sendable, Hashable, Comparable {
    case clubs = 0
    case diamonds
    case hearts
    case spades

    public var isRed: Bool {
        self == .diamonds || self == .hearts
    }

    public var name: String {
        switch self {
        case .clubs: "Clubs"
        case .diamonds: "Diamonds"
        case .hearts: "Hearts"
        case .spades: "Spades"
        }
    }

    public var symbol: String {
        switch self {
        case .clubs: "♣"
        case .diamonds: "♦"
        case .hearts: "♥"
        case .spades: "♠"
        }
    }

    public static func < (lhs: Suit, rhs: Suit) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// French-deck rank. Ace is low (1) for building foundations. Games that treat Ace as high
/// (Aces Up) or that wrap (Canfield, TriPeaks) do so in their own rules.
public enum Rank: Int, Codable, CaseIterable, Sendable, Hashable, Comparable {
    case ace = 1
    case two, three, four, five, six, seven, eight, nine, ten
    case jack, queen, king

    public var symbol: String {
        switch self {
        case .ace: "A"
        case .jack: "J"
        case .queen: "Q"
        case .king: "K"
        case .ten: "10"
        default: String(rawValue)
        }
    }

    public var name: String {
        switch self {
        case .ace: "Ace"
        case .jack: "Jack"
        case .queen: "Queen"
        case .king: "King"
        default: symbol
        }
    }

    /// Next rank building up, or nil at a King when wrapping is off.
    public func successor(wrap: Bool) -> Rank? {
        if let next = Rank(rawValue: rawValue + 1) {
            return next
        }
        return wrap ? .ace : nil
    }

    /// Next rank building down, or nil at an Ace when wrapping is off.
    public func predecessor(wrap: Bool) -> Rank? {
        if let next = Rank(rawValue: rawValue - 1) {
            return next
        }
        return wrap ? .king : nil
    }

    /// Steps along a wrapping foundation that starts at `base` (0 for the base rank itself).
    public func steps(from base: Rank) -> Int {
        (rawValue - base.rawValue + 13) % 13
    }

    public static func < (lhs: Rank, rhs: Rank) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// A single playing card. `copy` distinguishes identical suit/rank pairs from multi-deck games.
public struct Card: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: Int
    public let suit: Suit
    public let rank: Rank
    public let copy: Int
    public var faceUp: Bool

    public init(id: Int, suit: Suit, rank: Rank, copy: Int = 0, faceUp: Bool = false) {
        self.id = id
        self.suit = suit
        self.rank = rank
        self.copy = copy
        self.faceUp = faceUp
    }

    public var displayName: String {
        "\(rank.name) of \(suit.name)"
    }

    public var shortCode: String {
        "\(rank.symbol)\(suit.symbol)\(faceUp ? "" : "·")"
    }
}

/// Builds ordered decks. Callers shuffle with `SeededRNG`.
public enum Deck {
    /// One or more standard 52-card decks, suits in enum order, ranks Ace through King.
    public static func standard(copies: Int = 1) -> [Card] {
        make(copies: copies, suits: Suit.allCases)
    }

    /// Spider decks are always 104 cards. One suit uses eight Spade packs, two suits use
    /// four Hearts packs and four Spade packs, four suits use two full decks.
    public static func spider(suitCount: Int) -> [Card] {
        switch suitCount {
        case 1:
            return make(copies: 8, suits: [.spades])
        case 2:
            return make(copies: 4, suits: [.hearts, .spades])
        default:
            return make(copies: 2, suits: Suit.allCases)
        }
    }

    public static func make(copies: Int, suits: [Suit], ranks: [Rank] = Rank.allCases) -> [Card] {
        var cards: [Card] = []
        var nextID = 0
        let packCount = max(1, copies)
        for copy in 0..<packCount {
            for suit in suits {
                for rank in ranks {
                    cards.append(Card(id: nextID, suit: suit, rank: rank, copy: copy, faceUp: false))
                    nextID += 1
                }
            }
        }
        return cards
    }
}
