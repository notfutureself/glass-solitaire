import Foundation

/// What the player (or the stock) asked to do. Undo does not replay the action:
/// each committed move stores a checkpoint of the position before and after it.
public enum MoveAction: Codable, Equatable, Hashable, Sendable {
    /// Move `count` top cards from one pile onto another.
    case transfer(from: Int, to: Int, count: Int)
    /// Draw from the talon, or recycle the waste when the talon is empty.
    case stockDeal
    /// Remove two cards that form a pair (Pyramid).
    case pairRemove(first: Int, second: Int)
    /// Remove a single card (a Pyramid king, or an Aces Up discard).
    case singleRemove(pile: Int)
    /// Accordion: move the card at `fromIndex` onto the card at `toIndex` in the row pile.
    case accordion(fromIndex: Int, toIndex: Int)
}

/// A reversible player action. Checkpoints are filled in when the move is committed.
public struct Move: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: Int
    public var action: MoveAction
    public var label: String
    /// Higher scores are better hints. Safe automatic foundation moves use 1000 and above.
    public var hintScore: Int
    public var checkpointBefore: StateCheckpoint?
    public var checkpointAfter: StateCheckpoint?

    public init(
        id: Int = 0,
        action: MoveAction,
        label: String,
        hintScore: Int = 0,
        checkpointBefore: StateCheckpoint? = nil,
        checkpointAfter: StateCheckpoint? = nil
    ) {
        self.id = id
        self.action = action
        self.label = label
        self.hintScore = hintScore
        self.checkpointBefore = checkpointBefore
        self.checkpointAfter = checkpointAfter
    }

    public var fromPile: Int? {
        switch action {
        case .transfer(let from, _, _): from
        case .pairRemove(let first, _): first
        case .singleRemove(let pile): pile
        case .stockDeal, .accordion: nil
        }
    }

    public var toPile: Int? {
        switch action {
        case .transfer(_, let to, _): to
        case .pairRemove, .singleRemove, .stockDeal, .accordion: nil
        }
    }

    public var count: Int {
        switch action {
        case .transfer(_, _, let count): count
        case .pairRemove: 2
        case .singleRemove, .accordion: 1
        case .stockDeal: 0
        }
    }
}
