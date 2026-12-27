import Foundation

/// Walks numbered deals and keeps only those `WinnabilitySolver` proves winnable.
public enum SolvableDealSearch {
    /// Long enough to catch a short proof, short enough that a hard deal is skipped.
    /// Yukon deal 1 and Klondike deal 1 still stop at the manual node cap, so a
    /// candidate the solver cannot prove is left out rather than waited on.
    public static let generationBudget = SolverBudget(
        maxNodes: 400_000,
        maxSeconds: 2.5,
        maxTableEntries: 250_000
    )

    public struct Limits: Sendable, Equatable {
        public var timeLimit: TimeInterval?
        public var targetCount: Int?
        public var startDeal: Int

        public init(timeLimit: TimeInterval? = nil, targetCount: Int? = nil, startDeal: Int = 1) {
            self.timeLimit = timeLimit
            self.targetCount = targetCount
            self.startDeal = max(0, startDeal)
        }
    }

    public struct Progress: Sendable, Equatable {
        public var gameID: String
        public var dealNumber: Int
        public var found: Int
        public var checked: Int
        public var verdict: SolverVerdict?

        public init(gameID: String, dealNumber: Int, found: Int, checked: Int, verdict: SolverVerdict?) {
            self.gameID = gameID
            self.dealNumber = dealNumber
            self.found = found
            self.checked = checked
            self.verdict = verdict
        }
    }

    public struct Outcome: Sendable, Equatable {
        public var list: SolvableDealList
        public var checked: Int
        public var seconds: Double
        public var stoppedForTime: Bool
        public var stoppedForCount: Bool
        public var cancelled: Bool

        public init(
            list: SolvableDealList,
            checked: Int,
            seconds: Double,
            stoppedForTime: Bool,
            stoppedForCount: Bool,
            cancelled: Bool
        ) {
            self.list = list
            self.checked = checked
            self.seconds = seconds
            self.stoppedForTime = stoppedForTime
            self.stoppedForCount = stoppedForCount
            self.cancelled = cancelled
        }
    }

    public typealias Prover = @Sendable (PlayableGame, SolverBudget, SolverControl) -> SolverResult

    public static let solverProver: Prover = prover(strategy: .exact)

    /// A prover that uses the search the strategy resolves to for each game.
    public static func prover(strategy: SolverStrategy) -> Prover {
        { game, budget, control in
            WinnabilitySolver.solve(game: game, strategy: strategy, budget: budget, control: control)
        }
    }

    /// Continues from `existing.nextDeal` when that is ahead of `limits.startDeal`.
    /// Each finished candidate is written through `persist` so a later run can resume.
    @discardableResult
    public static func run(
        gameID: String,
        existing: SolvableDealList,
        limits: Limits,
        budget: SolverBudget = generationBudget,
        control: SolverControl = SolverControl(),
        known: Set<Int> = [],
        prover: Prover = solverProver,
        persist: ((SolvableDealList) -> Void)? = nil,
        progress: ((Progress) -> Void)? = nil
    ) -> Outcome {
        let clock = ContinuousClock()
        let started = clock.now
        func elapsed() -> Double {
            let parts = started.duration(to: clock.now).components
            return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
        }

        var list = existing
        if list.gameID != gameID {
            list = SolvableDealList(gameID: gameID)
        }
        var deal = max(limits.startDeal, list.nextDeal)
        var checked = 0
        var stoppedForTime = false
        var stoppedForCount = false
        var cancelled = false
        let already = known.union(list.deals)

        while true {
            if control.isCancelled || Task.isCancelled {
                cancelled = true
                break
            }
            if let timeLimit = limits.timeLimit, elapsed() >= timeLimit {
                stoppedForTime = true
                break
            }
            if let target = limits.targetCount, list.deals.count >= target {
                stoppedForCount = true
                break
            }

            if already.contains(deal) || list.contains(deal) {
                list.advance(past: deal)
                persist?(list)
                deal += 1
                continue
            }

            guard let game = GameCatalog.make(id: gameID, dealNumber: deal) else {
                list.advance(past: deal)
                persist?(list)
                deal += 1
                continue
            }

            let result = prover(game, budget, control)
            if result.stop == .cancelled || control.isCancelled {
                cancelled = true
                break
            }

            checked += 1
            list.record(dealNumber: deal, verdict: result.verdict)
            list.advance(past: deal)
            persist?(list)
            progress?(Progress(
                gameID: gameID,
                dealNumber: deal,
                found: list.deals.count,
                checked: checked,
                verdict: result.verdict
            ))
            deal += 1
        }

        persist?(list)
        return Outcome(
            list: list,
            checked: checked,
            seconds: elapsed(),
            stoppedForTime: stoppedForTime,
            stoppedForCount: stoppedForCount,
            cancelled: cancelled
        )
    }
}
