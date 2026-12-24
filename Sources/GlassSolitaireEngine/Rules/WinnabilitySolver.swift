import Foundation

/// The position the solver remembers. Move count, score, the deal number, and the
/// undo stack are left out: they do not change which moves are legal. Checkpoints
/// stored on a `Move` are left out for the same reason.
public struct SolverPositionKey: Hashable, Sendable {
    fileprivate var bytes: [UInt8]
    /// FNV-1a of `bytes`. Equal positions share it. A clash still compares `bytes`.
    fileprivate var fingerprint: UInt64

    public func hash(into hasher: inout Hasher) {
        hasher.combine(fingerprint)
    }

    public static func == (lhs: SolverPositionKey, rhs: SolverPositionKey) -> Bool {
        lhs.fingerprint == rhs.fingerprint && lhs.bytes == rhs.bytes
    }
}

public enum SolverPosition {
    /// Reusable working buffers so the solver hot path avoids intermediate array allocations per node.
    struct Scratch {
        var order: [Int] = []
        var used: [Bool] = []
        var indexes: [Int] = []
        var slots: [Int] = []
        var sources: [Int] = []
    }

    /// Piles, including which cards are face up, plus the round, the foundation
    /// base, and the sequence. Piles in a symmetry group are sorted first.
    public static func key(of game: some SolitaireGame) -> SolverPositionKey {
        var scratch = Scratch()
        return key(of: game, scratch: &scratch)
    }

    static func key(of game: some SolitaireGame, scratch: inout Scratch) -> SolverPositionKey {
        let piles = game.state.piles
        let pileCount = piles.count
        scratch.order.removeAll(keepingCapacity: true)
        scratch.order.reserveCapacity(pileCount)
        scratch.used.removeAll(keepingCapacity: true)
        scratch.used.reserveCapacity(pileCount)
        for i in 0..<pileCount {
            scratch.order.append(i)
            scratch.used.append(false)
        }
        for group in game.solverSymmetryGroups() {
            scratch.indexes.removeAll(keepingCapacity: true)
            for idx in group where idx >= 0 && idx < pileCount && !scratch.used[idx] {
                scratch.indexes.append(idx)
            }
            guard scratch.indexes.count > 1 else { continue }
            scratch.slots.removeAll(keepingCapacity: true)
            scratch.slots.append(contentsOf: scratch.indexes)
            scratch.slots.sort()
            scratch.sources.removeAll(keepingCapacity: true)
            scratch.sources.append(contentsOf: scratch.indexes)
            scratch.sources.sort { pilePrecedes(piles[$0], piles[$1]) }
            for i in 0..<scratch.slots.count {
                let slot = scratch.slots[i]
                scratch.order[slot] = scratch.sources[i]
                scratch.used[slot] = true
            }
        }

        var cardCount = 0
        for pile in piles { cardCount += pile.cards.count }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(pileCount * 3 + cardCount * 2 + 10)
        var fingerprint: UInt64 = 14_695_981_039_346_656_037
        @inline(__always) func emit(_ byte: UInt8) {
            bytes.append(byte)
            fingerprint ^= UInt64(byte)
            fingerprint &*= 1_099_511_628_211
        }
        @inline(__always) func emit16(_ value: UInt16) {
            emit(UInt8(value & 0xff))
            emit(UInt8((value >> 8) & 0xff))
        }
        @inline(__always) func emit32(_ value: UInt32) {
            emit(UInt8(value & 0xff))
            emit(UInt8((value >> 8) & 0xff))
            emit(UInt8((value >> 16) & 0xff))
            emit(UInt8((value >> 24) & 0xff))
        }

        for index in scratch.order {
            let pile = piles[index]
            emit(kindCode(pile.kind))
            emit(pile.suit.map { UInt8(clamping: $0.rawValue) } ?? 255)
            let count = pile.cards.count
            if count < 255 {
                emit(UInt8(count))
            } else {
                emit(255)
                emit32(UInt32(count))
            }
            for card in pile.cards {
                let enc = encode(card)
                if enc < 0xffff {
                    emit16(UInt16(enc))
                } else {
                    emit16(0xffff)
                    emit32(enc)
                }
            }
        }
        emit32(UInt32(bitPattern: Int32(clamping: game.state.round)))
        emit(game.state.baseRank.map { UInt8(clamping: $0.rawValue) } ?? 255)
        emit32(UInt32(bitPattern: Int32(clamping: game.state.sequence)))
        return SolverPositionKey(bytes: bytes, fingerprint: fingerprint)
    }

    private static func encode(_ card: Card) -> UInt32 {
        let id = UInt32(truncatingIfNeeded: card.id)
        return (id << 1) | (card.faceUp ? 1 : 0)
    }

    /// Same order as the old pile stamp: kind, suit, length, then each card.
    private static func pilePrecedes(_ lhs: Pile, _ rhs: Pile) -> Bool {
        let leftKind = kindCode(lhs.kind)
        let rightKind = kindCode(rhs.kind)
        if leftKind != rightKind { return leftKind < rightKind }
        let leftSuit = lhs.suit.map { UInt8(clamping: $0.rawValue) } ?? 255
        let rightSuit = rhs.suit.map { UInt8(clamping: $0.rawValue) } ?? 255
        if leftSuit != rightSuit { return leftSuit < rightSuit }
        if lhs.cards.count != rhs.cards.count { return lhs.cards.count < rhs.cards.count }
        for index in lhs.cards.indices {
            let left = encode(lhs.cards[index])
            let right = encode(rhs.cards[index])
            if left != right { return left < right }
        }
        return false
    }

    private static func kindCode(_ kind: PileKind) -> UInt8 {
        switch kind {
        case .talon: 1
        case .waste: 2
        case .foundation: 3
        case .tableau: 4
        case .reserve: 5
        case .freeCell: 6
        }
    }
}

public enum SolverVerdict: String, Sendable, Equatable {
    case winnable
    case unwinnable
    case undetermined
}

public enum SolverStop: String, Sendable, Equatable {
    case solved
    case exhausted
    case nodeBudget
    case timeBudget
    case memoryBudget
    case cancelled
}

public struct SolverBudget: Sendable, Equatable {
    public var maxNodes: Int
    public var maxSeconds: Double
    public var maxTableEntries: Int

    public init(maxNodes: Int, maxSeconds: Double, maxTableEntries: Int) {
        self.maxNodes = maxNodes
        self.maxSeconds = maxSeconds
        self.maxTableEntries = maxTableEntries
    }
}

public struct SolverProgress: Sendable, Equatable {
    public var nodes: Int
    public var tableEntries: Int

    public init(nodes: Int, tableEntries: Int) {
        self.nodes = nodes
        self.tableEntries = tableEntries
    }
}

public struct SolverResult: Sendable, Equatable {
    public var verdict: SolverVerdict
    public var stop: SolverStop
    /// Moves that win from the position that was searched. Empty unless `verdict` is winnable.
    /// Kept so a later round can offer to play them. This round does not play them.
    public var route: [MoveAction]
    public var nodes: Int
    public var seconds: Double

    public static func make(verdict: SolverVerdict, stop: SolverStop, route: [MoveAction], nodes: Int, seconds: Double) -> SolverResult {
        SolverResult(verdict: verdict, stop: stop, route: route, nodes: nodes, seconds: seconds)
    }
}

/// Cooperative cancel flag. The search reads it on every position.
public final class SolverControl: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    public init() {}

    public func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    public var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

/// Depth-first search. One implementation serves every ruleset.
/// The concrete game is mutated and put back with `StateCheckpoint`. A budget
/// stop is undetermined, never unwinnable.
public enum WinnabilitySolver {
    public static func solve(
        game: PlayableGame,
        budget: SolverBudget,
        control: SolverControl,
        progress: (@Sendable (SolverProgress) -> Void)? = nil
    ) -> SolverResult {
        game.openedSolverSearch(budget: budget, control: control, progress: progress)
    }

    static func searchConcrete<G: SolitaireGame>(
        _ game: G,
        budget: SolverBudget,
        control: SolverControl,
        progress: (@Sendable (SolverProgress) -> Void)?
    ) -> SolverResult {
        let clock = ContinuousClock()
        let started = clock.now
        func seconds() -> Double {
            let parts = started.duration(to: clock.now).components
            return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
        }
        func finish(_ verdict: SolverVerdict, _ stop: SolverStop, route: [MoveAction], nodes: Int, table: Int) -> SolverResult {
            progress?(SolverProgress(nodes: nodes, tableEntries: table))
            let kept = verdict == .winnable ? route : []
            return SolverResult.make(verdict: verdict, stop: stop, route: kept, nodes: nodes, seconds: seconds())
        }

        if game.isWonState() {
            return finish(.winnable, .solved, route: [], nodes: 0, table: 0)
        }
        guard budget.maxNodes > 0, budget.maxSeconds > 0, budget.maxTableEntries > 0 else {
            return finish(.undetermined, .nodeBudget, route: [], nodes: 0, table: 0)
        }

        var working = game
        working.history.clear()
        let root = working.state.checkpoint
        let deadline = started + .milliseconds(max(1, Int(budget.maxSeconds * 1000)))
        var nodes = 0
        var lastProgressTime = started
        var keyScratch = SolverPosition.Scratch()

        func globalStop() -> SolverStop? {
            if control.isCancelled || Task.isCancelled { return .cancelled }
            if clock.now >= deadline { return .timeBudget }
            return nil
        }

        func explore(movePrefix: Int?, nodeCeiling: Int, timeLimit: ContinuousClock.Instant) -> SolverExploration {
            var visited: Set<SolverPositionKey> = []
            var stack: [SolverFrame] = []
            var route: [MoveAction] = []
            var truncated = false
            let quickTime = timeLimit < deadline
            var checkCounter = 0

            func note() {
                if nodes == 1 {
                    lastProgressTime = clock.now
                    progress?(SolverProgress(nodes: nodes, tableEntries: visited.count))
                } else if (nodes & 0xff) == 0 {
                    let now = clock.now
                    if lastProgressTime.duration(to: now) >= .milliseconds(80) {
                        lastProgressTime = now
                        progress?(SolverProgress(nodes: nodes, tableEntries: visited.count))
                    }
                }
            }

            func periodicGlobalStop() -> SolverStop? {
                checkCounter &+= 1
                guard (checkCounter & 0x3f) == 0 else { return nil }
                return globalStop()
            }

            func locallyCapped(checkClock: Bool) -> Bool {
                if nodes > nodeCeiling { return true }
                if checkClock, quickTime, clock.now >= timeLimit { return true }
                return false
            }

            func open(edge: MoveAction?) -> Open {
                if let stop = periodicGlobalStop() { return .halt(stop) }
                nodes += 1
                if nodes > budget.maxNodes { return .halt(.nodeBudget) }
                note()
                if working.isWonState() {
                    if let edge { route.append(edge) }
                    return .win
                }
                if locallyCapped(checkClock: (checkCounter & 0x3f) == 0) { return .cap }
                let key = SolverPosition.key(of: working, scratch: &keyScratch)
                if visited.count >= budget.maxTableEntries {
                    if visited.contains(key) { return .dead }
                    return .halt(.memoryBudget)
                }
                guard visited.insert(key).inserted else { return .dead }
                var moves = working.solverSearchMoves()
                if let movePrefix, moves.count > movePrefix {
                    truncated = true
                    moves.removeSubrange(movePrefix..<moves.count)
                }
                if moves.isEmpty { return .dead }
                if let edge { route.append(edge) }
                stack.append(SolverFrame(checkpoint: working.state.checkpoint, moves: moves, cursor: 0))
                return .descend
            }

            if let stop = globalStop() {
                return .halted(stop, visited.count)
            }
            switch open(edge: nil) {
            case .win:
                return .won(route, visited.count)
            case .dead:
                return truncated ? .capped(visited.count) : .exhausted(visited.count)
            case .halt(let stop):
                return .halted(stop, visited.count)
            case .cap:
                return .capped(visited.count)
            case .descend:
                break
            }

            while !stack.isEmpty {
                if let stop = periodicGlobalStop() {
                    return .halted(stop, visited.count)
                }
                if locallyCapped(checkClock: (checkCounter & 0x3f) == 0) {
                    return .capped(visited.count)
                }
                let index = stack.count - 1
                if stack[index].cursor >= stack[index].moves.count {
                    let finishingRoot = stack.count == 1
                    stack.removeLast()
                    if !finishingRoot {
                        if !route.isEmpty { route.removeLast() }
                        if let parent = stack.last {
                            working.state.restore(parent.checkpoint)
                        }
                    }
                    continue
                }
                let move = stack[index].moves[stack[index].cursor]
                stack[index].cursor += 1
                working.performProposed(move)
                working.normalizeAfterMove()
                switch open(edge: move.action) {
                case .win:
                    return .won(route, visited.count)
                case .dead:
                    working.state.restore(stack[stack.count - 1].checkpoint)
                case .halt(let stop):
                    return .halted(stop, visited.count)
                case .cap:
                    return .capped(visited.count)
                case .descend:
                    break
                }
            }
            return truncated ? .capped(visited.count) : .exhausted(visited.count)
        }

        // A short pass tries the two best moves at each position. It can find a win,
        // or prove a loss when every position had at most two moves. It keeps a slice
        // of the budget so the full search still runs when the slice is not enough.
        // A capped or abandoned pass is not a loss.
        let quickNodes = min(2_000, budget.maxNodes / 5)
        let quickMillis = min(50, Int(budget.maxSeconds * 1000) / 5)
        if quickNodes >= 64, quickMillis >= 5 {
            let quickLimit = min(deadline, started + .milliseconds(quickMillis))
            switch explore(movePrefix: 2, nodeCeiling: nodes + quickNodes, timeLimit: quickLimit) {
            case .won(let route, let table):
                return finish(.winnable, .solved, route: route, nodes: nodes, table: table)
            case .exhausted(let table):
                return finish(.unwinnable, .exhausted, route: [], nodes: nodes, table: table)
            case .halted(let stop, let table):
                return finish(.undetermined, stop, route: [], nodes: nodes, table: table)
            case .capped:
                working.state.restore(root)
            }
        }

        switch explore(movePrefix: nil, nodeCeiling: budget.maxNodes, timeLimit: deadline) {
        case .won(let route, let table):
            return finish(.winnable, .solved, route: route, nodes: nodes, table: table)
        case .exhausted(let table):
            return finish(.unwinnable, .exhausted, route: [], nodes: nodes, table: table)
        case .halted(let stop, let table):
            return finish(.undetermined, stop, route: [], nodes: nodes, table: table)
        case .capped(let table):
            return finish(.undetermined, .nodeBudget, route: [], nodes: nodes, table: table)
        }
    }
}

/// Plays a route with the game's own rules. True when the last position is won.
public enum SolverRoute {
    public static func wins(_ route: [MoveAction], from game: PlayableGame) -> Bool {
        var copy = game
        for action in route {
            guard copy.apply(Move(action: action, label: "")) else { return false }
        }
        return copy.isWonState()
    }
}

private struct SolverFrame {
    var checkpoint: StateCheckpoint
    var moves: [Move]
    var cursor: Int
}

/// `.won` keeps the route. `.exhausted` finished a tree. That is a loss only when
/// no move was ignored. `.capped` hit the quick pass's own limit.
private enum SolverExploration {
    case won([MoveAction], Int)
    case exhausted(Int)
    case halted(SolverStop, Int)
    case capped(Int)
}

private enum Open {
    case win
    case dead
    case descend
    case halt(SolverStop)
    case cap
}
