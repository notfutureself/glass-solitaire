import Foundation

/// Per-game record. A finished win updates the bests. A loss clears only the current streak.
public struct GameStats: Codable, Equatable, Sendable {
    public var played: Int
    public var won: Int
    public var bestTimeSeconds: Double?
    public var fewestMoves: Int?
    public var currentStreak: Int
    public var bestStreak: Int
    /// Moves and time of the most recent recorded win, used to pick the special win sound.
    public var lastWinMoves: Int?
    public var lastWinSeconds: Double?
    /// When this game's record last changed. Missing in profiles saved by v1.0.x; filled on the next save.
    public var modifiedAt: Date?

    public init(
        played: Int = 0,
        won: Int = 0,
        bestTimeSeconds: Double? = nil,
        fewestMoves: Int? = nil,
        currentStreak: Int = 0,
        bestStreak: Int = 0,
        lastWinMoves: Int? = nil,
        lastWinSeconds: Double? = nil,
        modifiedAt: Date? = nil
    ) {
        self.played = played
        self.won = won
        self.bestTimeSeconds = bestTimeSeconds.flatMap { SavedSession.isValidDuration($0) ? $0 : nil }
        self.fewestMoves = fewestMoves
        self.currentStreak = currentStreak
        self.bestStreak = bestStreak
        self.lastWinMoves = lastWinMoves
        self.lastWinSeconds = lastWinSeconds
        self.modifiedAt = modifiedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let played = try container.decode(Int.self, forKey: .played)
        let won = try container.decode(Int.self, forKey: .won)
        let rawBestTime = try container.decodeIfPresent(Double.self, forKey: .bestTimeSeconds)
        let fewestMoves = try container.decodeIfPresent(Int.self, forKey: .fewestMoves)
        let currentStreak = try container.decode(Int.self, forKey: .currentStreak)
        let bestStreak = try container.decode(Int.self, forKey: .bestStreak)
        let lastWinMoves = try? container.decodeIfPresent(Int.self, forKey: .lastWinMoves)
        let lastWinSeconds = (try? container.decodeIfPresent(Double.self, forKey: .lastWinSeconds)) ?? nil
        let modifiedAt = (try? container.decodeIfPresent(Date.self, forKey: .modifiedAt)) ?? nil
        self.init(
            played: played,
            won: won,
            bestTimeSeconds: rawBestTime,
            fewestMoves: fewestMoves,
            currentStreak: currentStreak,
            bestStreak: bestStreak,
            lastWinMoves: lastWinMoves ?? nil,
            lastWinSeconds: lastWinSeconds,
            modifiedAt: modifiedAt ?? nil
        )
    }

    /// Same recorded results, ignoring when the record last changed.
    public func hasSameResults(as other: GameStats) -> Bool {
        played == other.played
            && won == other.won
            && bestTimeSeconds == other.bestTimeSeconds
            && fewestMoves == other.fewestMoves
            && currentStreak == other.currentStreak
            && bestStreak == other.bestStreak
            && lastWinMoves == other.lastWinMoves
            && lastWinSeconds == other.lastWinSeconds
    }

    public var winRate: Double {
        guard played > 0 else { return 0 }
        return Double(won) / Double(played)
    }

    /// Whether a win with these moves and time earns the special win sound, compared with the
    /// previous recorded win of this game. Call before `recordWin`, which replaces the previous win.
    public func isSpecialWin(moves: Int, seconds: Double) -> Bool {
        VictorySounds.isSpecialWin(
            previousWins: won,
            lastWinMoves: lastWinMoves,
            lastWinSeconds: lastWinSeconds,
            moves: moves,
            seconds: seconds
        )
    }

    public mutating func recordWin(moves: Int, seconds: Double) {
        played = DealNumberLimits.incremented(played)
        won = DealNumberLimits.incremented(won)
        currentStreak = DealNumberLimits.incremented(currentStreak)
        bestStreak = max(bestStreak, currentStreak)
        if SavedSession.isValidDuration(seconds) {
            if let bestTimeSeconds {
                self.bestTimeSeconds = min(bestTimeSeconds, seconds)
            } else {
                bestTimeSeconds = seconds
            }
        }
        if let fewestMoves {
            self.fewestMoves = min(fewestMoves, moves)
        } else {
            fewestMoves = moves
        }
        lastWinMoves = moves
        if SavedSession.isValidDuration(seconds) {
            lastWinSeconds = seconds
        }
    }

    public mutating func recordLoss() {
        played = DealNumberLimits.incremented(played)
        currentStreak = 0
    }
}
