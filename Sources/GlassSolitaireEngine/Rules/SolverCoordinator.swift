import Foundation

/// The handle for one search started by `SolverCoordinator`.
public struct SolverHandle: Sendable {
    public var task: Task<SolverResult, Never>

    public func value() async -> SolverResult {
        await task.value
    }
}

/// How many solver searches are inside `solve` at once. The coordinator is the
/// only type that starts a solver task, and it keeps this at one.
final class SolverOccupancy: @unchecked Sendable {
    private let lock = NSLock()
    private var current = 0
    private var peak = 0

    func enter() {
        lock.lock()
        current += 1
        peak = max(peak, current)
        lock.unlock()
    }

    func leave() {
        lock.lock()
        current -= 1
        lock.unlock()
    }

    func readPeak() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return peak
    }
}

/// The only place that creates a solver task. A new search waits until the
/// previous one has left `WinnabilitySolver.solve`, so the process runs one.
public actor SolverCoordinator {
    public static let shared = SolverCoordinator()

    private var tail: Task<Void, Never>?
    private let occupancy = SolverOccupancy()

    public init() {}

    public func start(
        game: PlayableGame,
        budget: SolverBudget,
        strategy: SolverStrategy = .exact,
        control: SolverControl,
        progress: @escaping @Sendable (SolverProgress) -> Void
    ) -> SolverHandle {
        let wait = tail
        let occupancy = occupancy
        let task = Task.detached(priority: .userInitiated) { () -> SolverResult in
            await wait?.value
            if control.isCancelled || Task.isCancelled {
                return SolverResult.make(verdict: .undetermined, stop: .cancelled, route: [], nodes: 0, seconds: 0)
            }
            occupancy.enter()
            defer { occupancy.leave() }
            if control.isCancelled || Task.isCancelled {
                return SolverResult.make(verdict: .undetermined, stop: .cancelled, route: [], nodes: 0, seconds: 0)
            }
            return WinnabilitySolver.solve(game: game, strategy: strategy, budget: budget, control: control, progress: progress)
        }
        tail = Task {
            _ = await task.value
        }
        return SolverHandle(task: task)
    }

    func peakConcurrency() -> Int {
        occupancy.readPeak()
    }
}
