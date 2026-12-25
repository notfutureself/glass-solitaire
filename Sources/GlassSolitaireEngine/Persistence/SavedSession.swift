import Foundation

/// One in-progress deal. `elapsedSeconds` is a duration, not a clock time.
public struct SavedSession: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public static let maxValidSeconds: Double = 1e9

    public static func isValidDuration(_ seconds: Double) -> Bool {
        seconds.isFinite && seconds >= 0 && seconds <= maxValidSeconds
    }

    public var version: Int
    public var gameID: String
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public var elapsedSeconds: Double
    public var resultRecorded: Bool
    /// How many times the player pressed Undo in this deal. Older saves do not have it and load as 0.
    public var undoCount: Int
    /// When this saved deal was last written. Missing in saves from v1.0.x.
    public var modifiedAt: Date?

    public init(
        version: Int = SavedSession.currentVersion,
        gameID: String,
        state: GameState,
        history: UndoRedoStack<Move>,
        nextMoveID: Int,
        elapsedSeconds: Double,
        resultRecorded: Bool,
        undoCount: Int = 0,
        modifiedAt: Date? = nil
    ) {
        self.version = version
        self.gameID = gameID
        self.state = state
        self.history = history
        self.nextMoveID = nextMoveID
        self.elapsedSeconds = elapsedSeconds
        self.resultRecorded = resultRecorded
        self.undoCount = max(0, undoCount)
        self.modifiedAt = modifiedAt
    }

    public init(game: PlayableGame, elapsedSeconds: Double, resultRecorded: Bool = false, undoCount: Int = 0) {
        self.init(
            gameID: game.metadata.id,
            state: game.state,
            history: game.history,
            nextMoveID: game.nextMoveID,
            elapsedSeconds: elapsedSeconds,
            resultRecorded: resultRecorded,
            undoCount: undoCount
        )
    }

    private enum CodingKeys: String, CodingKey {
        case version, gameID, state, history, nextMoveID, elapsedSeconds, resultRecorded, undoCount, modifiedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        gameID = try container.decode(String.self, forKey: .gameID)
        state = try container.decode(GameState.self, forKey: .state)
        history = try container.decode(UndoRedoStack<Move>.self, forKey: .history)
        nextMoveID = try container.decode(Int.self, forKey: .nextMoveID)
        elapsedSeconds = try container.decode(Double.self, forKey: .elapsedSeconds)
        resultRecorded = try container.decode(Bool.self, forKey: .resultRecorded)
        undoCount = max(0, (try? container.decodeIfPresent(Int.self, forKey: .undoCount)) ?? 0)
        modifiedAt = (try? container.decodeIfPresent(Date.self, forKey: .modifiedAt)) ?? nil
    }

    /// True when no card id appears twice across the piles.
    static func hasUniqueCardIDs(_ piles: [Pile]) -> Bool {
        var seen = Set<Int>()
        for pile in piles {
            for card in pile.cards where !seen.insert(card.id).inserted {
                return false
            }
        }
        return true
    }

    /// Copies the saved position onto a game of the same id after validating pile counts,
    /// undo/redo checkpoints, and elapsed duration so corrupt files cannot crash-loop on launch.
    @discardableResult
    public func apply(to game: inout PlayableGame) -> Bool {
        guard game.metadata.id == gameID else { return false }
        guard Self.isValidDuration(elapsedSeconds) else { return false }
        let expectedPiles = game.state.piles.count
        guard state.piles.count == expectedPiles,
              game.layout.isConsistent(pileCount: state.piles.count) else {
            return false
        }
        // A card id names one card. Drawing code keys frames by card id, so a file that repeats
        // an id (in the position or in any undo/redo checkpoint) is rejected instead of restored.
        guard Self.hasUniqueCardIDs(state.piles) else { return false }
        for move in history.undoStack + history.redoStack {
            for checkpoint in [move.checkpointBefore, move.checkpointAfter].compactMap({ $0 }) {
                guard checkpoint.piles.count == expectedPiles,
                      Self.hasUniqueCardIDs(checkpoint.piles) else { return false }
            }
        }
        var restoredState = state
        restoredState.dealNumber = DealNumberLimits.clamp(restoredState.dealNumber)
        game.state = restoredState
        game.history = history
        game.nextMoveID = max(1, nextMoveID)
        return true
    }
}

/// Counts a finished deal once. Browsing a deal with no moves is not a played game.
public enum SessionBookkeeping {
    public static func recordIfNeeded(
        profile: inout PlayerProfile,
        session: inout SavedSession,
        won: Bool
    ) {
        guard !session.resultRecorded else { return }
        let finished = won || session.state.moveCount > 0
        guard finished else { return }
        profile.noteResult(
            gameID: session.gameID,
            won: won,
            moves: session.state.moveCount,
            seconds: session.elapsedSeconds
        )
        profile.noteDeal(session.state.dealNumber, for: session.gameID)
        session.resultRecorded = true
    }
}
