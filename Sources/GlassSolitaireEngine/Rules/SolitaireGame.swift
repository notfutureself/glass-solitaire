import Foundation

/// One solitaire ruleset. Implementations are value types so a move can be
/// simulated by copying the game. The interface stores a `PlayableGame`.
///
/// Adding a game means conforming to this protocol, registering metadata in
/// `GameCatalog`, and describing a `LayoutMap`. Rule predicates live in
/// `RulePrimitives` so new games reuse the same building blocks.
///
/// Every new game also has to work with `WinnabilitySolver`. The solver copies
/// the game and uses `proposedMoves()`, `performProposed`, `normalizeAfterMove`,
/// and `isWonState()`. It does not keep a second description of the rules.
public protocol SolitaireGame: Sendable {
    var metadata: GameMetadata { get }
    var state: GameState { get set }
    var history: UndoRedoStack<Move> { get set }
    var nextMoveID: Int { get set }
    var layout: LayoutMap { get }
    /// The table shows the stock. Games with no talon, and tableau games that only reserve the pile, return false.
    var presentsStock: Bool { get }
    /// The table shows the waste pile.
    var presentsWaste: Bool { get }
    /// Cards turned from the stock onto the waste in one stock click. 1 when the game draws one at a time.
    var wasteDrawCount: Int { get }

    /// Replace the position with a fresh shuffle. Implementations do not touch history;
    /// `newDeal` clears it.
    mutating func dealFresh(seed: UInt64, number: Int)

    func canDealStock() -> Bool
    mutating func performStockDeal()

    /// Every legal action except the ones the game performs by itself (flips, Spider
    /// suit removal, Canfield reserve fills). Checkpoints are nil.
    func proposedMoves() -> [Move]

    /// Whether the player may lift the suffix that starts at `index`.
    /// True even when no pile can take those cards. Face-down cards, the stock,
    /// and a run the rules will not let you lift return false.
    func canPickUp(pile: Int, at index: Int) -> Bool

    /// Apply `move` to `state`. History, move count, and the won flag are filled by `apply`.
    mutating func performProposed(_ move: Move)

    func isWonState() -> Bool

    /// Safe automatic moves. The default plays hint scores of 1000 and above.
    mutating func autoComplete() -> [Move]

    /// Flips, completed-suit removal, and reserve fills that follow a player move.
    /// The current games do this inside `performProposed`. The solver calls this
    /// afterward so a game that keeps those steps separate still lands on the
    /// position the player would see. A second call must be harmless.
    mutating func normalizeAfterMove()

    /// Pile indexes that follow the same rules. The solver sorts each group before
    /// it hashes a position. The default is the free cells. Columns belong here
    /// only when swapping them cannot change what a later move is allowed to do.
    func solverSymmetryGroups() -> [[Int]]

    /// Moves the solver may play while ignoring every other move, because a win
    /// that exists is still reachable after one of them. The default is none.
    /// Klondike's opposite-color foundation shortcut is not the default: it is
    /// wrong for a game that builds down by suit, including Russian Solitaire.
    func solverCommittedMoves() -> [Move]

    /// Moves the search tries, best hint score first, with duplicate actions removed.
    /// A game may override this to skip work that cannot change the verdict.
    func solverSearchMoves() -> [Move]
}

extension SolitaireGame {
    public var presentsStock: Bool { !layout.talon.isEmpty }
    public var presentsWaste: Bool { !layout.waste.isEmpty }
    public var wasteDrawCount: Int { 1 }

    public mutating func newDeal(number: Int) {
        newDeal(seed: UInt64(max(0, number)), number: number)
    }

    public mutating func newDeal(seed: UInt64, number: Int) {
        dealFresh(seed: seed, number: number)
        history.clear()
        nextMoveID = 1
        state.won = isWonState()
    }

    public mutating func restartDeal() {
        newDeal(seed: state.seed, number: state.dealNumber)
    }

    public func legalMoves() -> [Move] {
        HintEngine.rank(proposedMoves())
    }

    public func hints() -> [Move] {
        HintEngine.playerHints(proposedMoves())
    }

    public func hint() -> Move? {
        hints().first
    }

    public func isLegal(_ move: Move) -> Bool {
        if state.won {
            return false
        }
        switch move.action {
        case .stockDeal:
            return canDealStock()
        default:
            return proposedMoves().contains { $0.action == move.action }
        }
    }

    /// Commit a move if it is legal. One call is one undo step.
    @discardableResult
    public mutating func apply(_ move: Move) -> Bool {
        guard isLegal(move) else { return false }
        let before = state.checkpoint
        var committed = move
        committed.id = nextMoveID
        nextMoveID = DealNumberLimits.incremented(nextMoveID)
        committed.checkpointBefore = before
        performProposed(committed)
        state.moveCount = DealNumberLimits.incremented(state.moveCount)
        state.won = isWonState()
        committed.checkpointAfter = state.checkpoint
        history.push(committed)
        return true
    }

    @discardableResult
    public mutating func undo() -> Bool {
        guard let move = history.undo(), let before = move.checkpointBefore else { return false }
        state.restore(before)
        return true
    }

    @discardableResult
    public mutating func redo() -> Bool {
        guard let move = history.redo(), let after = move.checkpointAfter else { return false }
        state.restore(after)
        return true
    }

    public mutating func autoComplete() -> [Move] {
        AutoComplete.collect {
            guard !state.won, let move = proposedMoves().first(where: { $0.hintScore >= HintEngine.safeFoundationScore }) else {
                return nil
            }
            return apply(move) ? move : nil
        }
    }

    /// Top card of `pile` to a foundation, preferring a safe build. Used by double-click.
    public func quickFoundationMove(from pile: Int) -> Move? {
        proposedMoves().filter { move in
            guard case .transfer(let from, let to, let count) = move.action else { return false }
            return from == pile && count == 1 && layout.foundations.contains(to)
        }
        .max { $0.hintScore < $1.hintScore }
    }

    /// Top face-up card of a pile the player can move, other than the stock or a foundation.
    /// Games that lift a run, a buried face-up card, or a covered card override this.
    public func canPickUp(pile: Int, at index: Int) -> Bool {
        guard state.piles.indices.contains(pile) else { return false }
        let model = state.piles[pile]
        guard model.kind != .talon, model.kind != .foundation else { return false }
        guard model.cards.indices.contains(index), index == model.cards.count - 1 else { return false }
        return model.cards[index].faceUp
    }

    public mutating func normalizeAfterMove() {}

    public func solverSymmetryGroups() -> [[Int]] {
        let cells = layout.freeCells
        return cells.count > 1 ? [cells] : []
    }

    public func solverCommittedMoves() -> [Move] { [] }

    public func solverSearchMoves() -> [Move] {
        let committed = solverCommittedMoves()
        var moves = committed.isEmpty ? proposedMoves() : committed
        moves.sort { $0.hintScore > $1.hintScore }
        var seen: Set<MoveAction> = []
        moves.removeAll { !seen.insert($0.action).inserted }
        return moves
    }

    public func destinations(from pile: Int, count: Int) -> [Int] {
        proposedMoves().compactMap { move in
            guard case .transfer(let from, let to, let cards) = move.action else { return nil }
            return (from == pile && cards == count) ? to : nil
        }
    }
}
