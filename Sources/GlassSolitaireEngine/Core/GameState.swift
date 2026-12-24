import Foundation

/// Fields that change while a deal is in play and must be restored by undo.
public struct StateCheckpoint: Codable, Equatable, Hashable, Sendable {
    public var piles: [Pile]
    public var moveCount: Int
    public var score: Int
    public var round: Int
    public var baseRank: Rank?
    public var won: Bool
    public var sequence: Int

    public init(
        piles: [Pile],
        moveCount: Int,
        score: Int,
        round: Int,
        baseRank: Rank?,
        won: Bool,
        sequence: Int
    ) {
        self.piles = piles
        self.moveCount = moveCount
        self.score = score
        self.round = round
        self.baseRank = baseRank
        self.won = won
        self.sequence = sequence
    }
}

/// The full position of one deal. History lives beside the state, not inside it,
/// so restoring a checkpoint cannot recurse into the undo stack.
public struct GameState: Codable, Equatable, Hashable, Sendable {
    public var piles: [Pile]
    public var moveCount: Int
    public var score: Int
    /// Seed passed to the deterministic shuffler. Equal seeds always deal the same cards.
    public var seed: UInt64
    /// Player-facing deal number. The default seed is this number.
    public var dealNumber: Int
    /// Stock pass, starting at 1. A recycle increments it.
    public var round: Int
    /// Maximum stock passes. Negative means unlimited. One means no recycle.
    public var maxRounds: Int
    /// Canfield foundation base. Nil for games that start foundations on the Ace.
    public var baseRank: Rank?
    public var won: Bool
    /// Current run length for games that score streaks (TriPeaks).
    public var sequence: Int

    public init(
        piles: [Pile],
        moveCount: Int = 0,
        score: Int = 0,
        seed: UInt64 = 1,
        dealNumber: Int = 1,
        round: Int = 1,
        maxRounds: Int = 1,
        baseRank: Rank? = nil,
        won: Bool = false,
        sequence: Int = 0
    ) {
        self.piles = piles
        self.moveCount = moveCount
        self.score = score
        self.seed = seed
        self.dealNumber = dealNumber
        self.round = round
        self.maxRounds = maxRounds
        self.baseRank = baseRank
        self.won = won
        self.sequence = sequence
    }

    public static let empty = GameState(piles: [])

    public var checkpoint: StateCheckpoint {
        StateCheckpoint(
            piles: piles,
            moveCount: moveCount,
            score: score,
            round: round,
            baseRank: baseRank,
            won: won,
            sequence: sequence
        )
    }

    public mutating func restore(_ checkpoint: StateCheckpoint) {
        piles = checkpoint.piles
        moveCount = checkpoint.moveCount
        score = checkpoint.score
        round = checkpoint.round
        baseRank = checkpoint.baseRank
        won = checkpoint.won
        sequence = checkpoint.sequence
    }

    public var allCards: [Card] {
        piles.flatMap(\.cards)
    }

    /// Number of cards across all piles, without allocating the flattened array.
    public var totalCardCount: Int {
        piles.reduce(0) { $0 + $1.cards.count }
    }

    public func pile(_ id: Int) -> Pile? {
        guard piles.indices.contains(id) else { return nil }
        return piles[id]
    }
}
