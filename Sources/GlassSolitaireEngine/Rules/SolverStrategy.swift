import Foundation

/// Which search the solver uses. Stored in `profile.json` as `solverStrategy`.
/// A profile saved before this key existed reads as `.automatic`.
public enum SolverStrategy: String, Codable, Sendable, CaseIterable, Hashable {
    /// Picks the search per game: the heuristic search for wide games such as Spider (4 suits),
    /// and the exact search for the other games.
    case automatic
    /// Bounded depth-first search with a table of visited positions.
    case exact
    /// Priority-guided best-first search. Finds wins, never proves a loss.
    case heuristic

    /// Games whose branching is wide enough that the exact search often runs out of budget.
    public static let wideGameIDs: Set<String> = ["spider-4"]

    /// The search that actually runs for `gameID`. Never returns `.automatic`.
    public func resolved(for gameID: String) -> SolverStrategy {
        switch self {
        case .exact: return .exact
        case .heuristic: return .heuristic
        case .automatic: return Self.wideGameIDs.contains(gameID) ? .heuristic : .exact
        }
    }
}

extension WinnabilitySolver {
    /// Runs the search the strategy resolves to for this game.
    /// The heuristic search only reports a win it replayed with the game's own rules.
    /// When it finds none, the answer is `undetermined`, never `unwinnable`.
    public static func solve(
        game: PlayableGame,
        strategy: SolverStrategy,
        budget: SolverBudget,
        control: SolverControl,
        progress: (@Sendable (SolverProgress) -> Void)? = nil
    ) -> SolverResult {
        switch strategy.resolved(for: game.metadata.id) {
        case .heuristic:
            return game.openedHeuristicSearch(budget: budget, control: control, progress: progress)
        case .exact, .automatic:
            return solve(game: game, budget: budget, control: control, progress: progress)
        }
    }
}

/// Best-first search guided by a score of how close a position looks to a win.
///
/// The open list is ordered by score, then by depth. When the open list grows past
/// `beamWidth`, the worst positions are dropped, which keeps memory bounded and makes
/// the search incomplete: a win that needs a move that looks worse at first can be
/// dropped. Positions are copied, so no checkpoint restore is needed.
enum HeuristicSolver {
    /// Most open positions kept at once.
    static let beamWidth = 4_000

    /// Parent link of one generated position. The position itself is kept only while it is open.
    struct Link {
        var parent: Int32
        var action: MoveAction?
    }

    struct OpenPosition<G: SolitaireGame> {
        var game: G
        var link: Int32
    }

    /// Higher is closer to a win.
    static func score<G: SolitaireGame>(of game: G) -> Int {
        let piles = game.state.piles
        var faceDown = 0
        var revealed = 0
        var buried = 0
        var foundation = 0
        var stock = 0
        var emptyColumns = 0
        var suitRuns = 0
        var breaks = 0
        for pile in piles {
            switch pile.kind {
            case .foundation:
                foundation += pile.cards.count
            case .talon:
                stock += pile.cards.count
            case .tableau:
                if pile.cards.isEmpty { emptyColumns += 1 }
            default:
                break
            }
            for card in pile.cards where !card.faceUp { faceDown += 1 }
            if pile.kind == .tableau {
                let up = pile.cards.filter(\.faceUp).count
                revealed += up
                // Face-up cards sitting on a face-down card are buried under the run above them.
                if pile.cards.contains(where: { !$0.faceUp }) { buried += max(0, up - 1) }
            }
            guard pile.kind == .tableau || pile.kind == .reserve || pile.kind == .freeCell else { continue }
            let cards = pile.cards
            guard cards.count >= 2 else { continue }
            for index in 1..<cards.count {
                let lower = cards[index - 1]
                let upper = cards[index]
                guard lower.faceUp, upper.faceUp else { continue }
                if lower.suit == upper.suit, lower.rank.rawValue == upper.rank.rawValue + 1 {
                    suitRuns += 1
                } else {
                    breaks += 1
                }
            }
        }
        // Cards still waiting to be cleared: columns, pyramids and peaks, reserves, and free cells.
        // Golf and TriPeaks move cards to the waste, so the waste is not counted as progress lost.
        var uncleared = 0
        for pile in piles where pile.kind == .tableau || pile.kind == .reserve || pile.kind == .freeCell {
            uncleared += pile.cards.count
        }
        for index in game.layout.special where piles.indices.contains(index) {
            uncleared += piles[index].cards.count
        }
        return foundation * 60
            - uncleared * 20
            - faceDown * 10
            + revealed * 2
            - buried * 4
            + suitRuns * 60
            - breaks * 3
            + emptyColumns * 12
            - stock * 2
    }

    static func search<G: SolitaireGame>(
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
            return SolverResult.make(verdict: verdict, stop: stop, route: verdict == .winnable ? route : [], nodes: nodes, seconds: seconds())
        }

        if game.isWonState() {
            return finish(.winnable, .solved, route: [], nodes: 0, table: 0)
        }
        guard budget.maxNodes > 0, budget.maxSeconds > 0, budget.maxTableEntries > 0 else {
            return finish(.undetermined, .nodeBudget, route: [], nodes: 0, table: 0)
        }
        let deadline = started + .milliseconds(max(1, Int(budget.maxSeconds * 1000)))

        var root = game
        root.history.clear()
        var links: [Link] = [Link(parent: -1, action: nil)]
        var open: [Int: OpenPosition<G>] = [0: OpenPosition(game: root, link: 0)]
        var visited: Set<SolverPositionKey> = [SolverPosition.key(of: root)]
        var heap = ScoreHeap()
        heap.push(HeapEntry(index: 0, score: score(of: root), depth: 0, order: 0))
        var expanded = 0
        var counter = 0
        var lastProgress = started

        func route(to index: Int) -> [MoveAction] {
            var actions: [MoveAction] = []
            var cursor = index
            while cursor > 0 {
                if let action = links[cursor].action { actions.append(action) }
                cursor = Int(links[cursor].parent)
            }
            return actions.reversed()
        }

        while let entry = heap.pop() {
            if control.isCancelled || Task.isCancelled {
                return finish(.undetermined, .cancelled, route: [], nodes: expanded, table: visited.count)
            }
            if clock.now >= deadline {
                return finish(.undetermined, .timeBudget, route: [], nodes: expanded, table: visited.count)
            }
            if expanded >= budget.maxNodes {
                return finish(.undetermined, .nodeBudget, route: [], nodes: expanded, table: visited.count)
            }
            expanded += 1
            if (expanded & 0xff) == 0 {
                let now = clock.now
                if lastProgress.duration(to: now) >= .milliseconds(80) {
                    lastProgress = now
                    progress?(SolverProgress(nodes: expanded, tableEntries: visited.count))
                }
            }
            guard let parent = open.removeValue(forKey: entry.index) else { continue }
            let moves = parent.game.solverSearchMoves()
            for move in moves {
                var child = parent.game
                child.performProposed(move)
                child.normalizeAfterMove()
                if child.isWonState() {
                    var actions = route(to: Int(parent.link))
                    actions.append(move.action)
                    var replay = game
                    var replayed = true
                    for action in actions {
                        guard replay.apply(Move(action: action, label: "")) else { replayed = false; break }
                    }
                    if replayed, replay.isWonState() {
                        return finish(.winnable, .solved, route: actions, nodes: expanded, table: visited.count)
                    }
                    continue
                }
                let key = SolverPosition.key(of: child)
                guard visited.insert(key).inserted else { continue }
                if visited.count > budget.maxTableEntries {
                    return finish(.undetermined, .memoryBudget, route: [], nodes: expanded, table: visited.count)
                }
                counter += 1
                let childScore = score(of: child)
                let depth = entry.depth + 1
                links.append(Link(parent: parent.link, action: move.action))
                let link = links.count - 1
                open[link] = OpenPosition(game: child, link: Int32(link))
                // Best-first on the score; equal scores prefer the shallower position.
                heap.push(HeapEntry(index: link, score: childScore, depth: depth, order: counter))
            }
            if heap.count > beamWidth {
                for dropped in heap.keepBest(beamWidth) {
                    open.removeValue(forKey: dropped)
                }
            }
        }
        // The open list ran dry without a win. Positions may have been dropped by the beam,
        // so this is not a proof of a loss.
        return finish(.undetermined, .exhausted, route: [], nodes: expanded, table: visited.count)
    }
}

struct HeapEntry {
    var index: Int
    var score: Int
    var depth: Int
    var order: Int

    /// True when `self` should leave the heap before `other`.
    func precedes(_ other: HeapEntry) -> Bool {
        if score != other.score { return score > other.score }
        if depth != other.depth { return depth < other.depth }
        return order < other.order
    }
}

/// Binary max-heap on the heuristic score.
struct ScoreHeap {
    private var items: [HeapEntry] = []

    var count: Int { items.count }

    mutating func push(_ entry: HeapEntry) {
        items.append(entry)
        var child = items.count - 1
        while child > 0 {
            let parent = (child - 1) / 2
            guard items[child].precedes(items[parent]) else { break }
            items.swapAt(child, parent)
            child = parent
        }
    }

    mutating func pop() -> HeapEntry? {
        guard !items.isEmpty else { return nil }
        let top = items[0]
        let last = items.removeLast()
        if !items.isEmpty {
            items[0] = last
            var parent = 0
            while true {
                let left = parent * 2 + 1
                let right = left + 1
                var best = parent
                if left < items.count, items[left].precedes(items[best]) { best = left }
                if right < items.count, items[right].precedes(items[best]) { best = right }
                if best == parent { break }
                items.swapAt(parent, best)
                parent = best
            }
        }
        return top
    }

    /// Drops the worst entries, keeping the `limit` best. Returns the dropped indexes.
    mutating func keepBest(_ limit: Int) -> [Int] {
        guard items.count > limit else { return [] }
        items.sort { $0.precedes($1) }
        let dropped = items[limit...].map(\.index)
        items.removeSubrange(limit..<items.count)
        // Rebuild the heap bottom-up.
        let kept = items
        items.removeAll(keepingCapacity: true)
        for entry in kept { push(entry) }
        return dropped
    }
}
