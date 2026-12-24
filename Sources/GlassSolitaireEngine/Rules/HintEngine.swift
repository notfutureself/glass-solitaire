import Foundation

/// Orders already-scored legal moves. Scoring itself stays with each game, because
/// "a good move" depends on the rules. The engine only sorts and filters.
public enum HintEngine {
    public static let safeFoundationScore = 1_000

    /// Stable sort: higher hint score first, original order for ties.
    public static func rank(_ moves: [Move]) -> [Move] {
        moves.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.hintScore != rhs.element.hintScore {
                    return lhs.element.hintScore > rhs.element.hintScore
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    /// Moves worth showing to a player. Reversible bookkeeping stays in `legalMoves`.
    public static func playerHints(_ moves: [Move]) -> [Move] {
        rank(moves.filter { $0.hintScore > 0 })
    }

    public static func best(_ moves: [Move]) -> Move? {
        playerHints(moves).first
    }
}
