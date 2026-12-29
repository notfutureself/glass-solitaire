
/// What the small search indicator beside the solvable-deal status line should show.
enum SolvableSearchIndicatorState: Equatable, Sendable {
    case idle
    case searching
    case finishedFound
    case finishedEmpty
    case cancelled

    static func resolve(
        running: Bool,
        finished: Bool,
        cancelled: Bool,
        foundDuringSearch: Int
    ) -> SolvableSearchIndicatorState {
        if running { return .searching }
        guard finished else { return .idle }
        if cancelled { return .cancelled }
        return foundDuringSearch > 0 ? .finishedFound : .finishedEmpty
    }
}

import Foundation
import GlassSolitaireEngine

extension AppModel {
    var solvableDealsAvailable: Bool {
        SolvableDealGames.includes(game.metadata.id) && !mergedSolvableDeals.isEmpty
    }

    var currentDealStartedSolvable: Bool {
        knownSolvableDealSet(for: game.metadata.id).contains(game.state.dealNumber)
    }

    var mergedSolvableDeals: [Int] {
        knownSolvableDeals(for: game.metadata.id)
    }

    func invalidateSolvableDealCache() {
        cachedMergedSolvableDeals.removeAll(keepingCapacity: true)
        cachedMergedSolvableSets.removeAll(keepingCapacity: true)
    }

    func knownSolvableDeals(for gameID: String) -> [Int] {
        if let cached = cachedMergedSolvableDeals[gameID] {
            return cached
        }
        let merged = SolvableDealList.merged(
            [bundledSolvableDeals[gameID] ?? SolvableDealList(gameID: gameID),
             localSolvableDeals[gameID] ?? SolvableDealList(gameID: gameID)],
            gameID: gameID
        ).deals
        solvableDealMergeCount += 1
        cachedMergedSolvableDeals[gameID] = merged
        cachedMergedSolvableSets[gameID] = Set(merged)
        return merged
    }

    func knownSolvableDealSet(for gameID: String) -> Set<Int> {
        if let cached = cachedMergedSolvableSets[gameID] {
            return cached
        }
        _ = knownSolvableDeals(for: gameID)
        return cachedMergedSolvableSets[gameID] ?? []
    }

    func knownSolvableCount(for gameID: String) -> Int {
        knownSolvableDeals(for: gameID).count
    }

    func solvableStartedText() -> String? {
        guard currentDealStartedSolvable else { return nil }
        return text("solvable.started")
    }

    func solvableSearchStatusText() -> String? {
        if solvableSearchRunning {
            return StringCatalog.format(
                "solvable.searching",
                catalogLanguage,
                solvableSearchDeal,
                solvableSearchFound
            )
        }
        if solvableSearchFound > 0, solvableSearchStopped {
            return StringCatalog.format("solvable.stopped", catalogLanguage, solvableSearchFound)
        }
        return nil
    }

    func loadSolvableDeals() {
        var bundled: [String: SolvableDealList] = [:]
        var local: [String: SolvableDealList] = [:]
        for id in SolvableDealGames.ids {
            bundled[id] = SolvableDealStore.loadBundled(gameID: id)
            local[id] = SolvableDealStore.loadLocal(gameID: id, storeDirectory: store.directory)
        }
        bundledSolvableDeals = bundled
        localSolvableDeals = local
        seedSolverDealDatabase()
    }

    func requestNewSolvableDeal() {
        guard !isReplaying, solvableDealsAvailable else { return }
        if shouldConfirmDealReplacement {
            pendingDealConfirmation = .newSolvableDeal
            confirmDealAction = true
            return
        }
        newSolvableDeal()
    }

    func newSolvableDeal() {
        guard !isReplaying, solvableDealsAvailable else { return }
        guard solverAllows(.solvableDeal) else { return }
        performNewSolvableDeal()
    }

    func performNewSolvableDeal() {
        guard solvableDealsAvailable else { return }
        guard let number = nextUnwonSolvableDeal(after: game.state.dealNumber, for: game.metadata.id) else { return }
        dealField = String(number)
        performCommitDealField(number)
        enableSolverHintForSolvableDeal()
    }

    /// Solvable-pool deals start with "Use Solver as Hint" (and Automatic) enabled from move 0
    /// so the solver tracks the solution path before the player diverges.
    func enableSolverHintForSolvableDeal() {
        guard !game.state.won else { return }
        solverAsHint = true
        lastPredictableUndoDepth = game.history.undoCount
        holdAutomatic = false
        if automaticSolverAvailable && !profile.automaticSolver {
            profile.automaticSolver = true
            persist()
        }
        if !solverRunning {
            scheduleAutomaticSolver()
        }
    }

    /// Next known solvable deal after current, skipping deals already won in this game.
    /// When every known solvable deal was already won, falls back to the plain next solvable deal.
    func nextUnwonSolvableDeal(after current: Int, for gameID: String) -> Int? {
        let deals = knownSolvableDeals(for: gameID)
        guard let first = SolvableDealStore.nextDeal(after: current, in: deals) else { return nil }
        let won = profile.wonDeals(for: gameID)
        guard !won.isEmpty else { return first }
        let ordered = deals.sorted()
        let startIndex = ordered.firstIndex(of: first) ?? 0
        for offset in 0..<ordered.count {
            let candidate = ordered[(startIndex + offset) % ordered.count]
            if !won.contains(candidate) { return candidate }
        }
        return first
    }

    /// Opens the Find Solvable Deals sheet, bringing the game window back first if it was closed.
    func presentSolvableSearch() {
        GameWindows.reopen()
        sidebarPage = .current
        currentSection = .solver
        showSolvableSearch = true
    }

    func startSolvableSearch() {
        guard SolvableDealGames.includes(game.metadata.id) else { return }
        guard !solvableSearchRunning else { return }
        let minutes = min(30, max(1, solvableSearchMinutes))
        solvableSearchMinutes = minutes
        let gameID = game.metadata.id
        let storeDirectory = store.directory
        var local = localSolvableDeals[gameID] ?? SolvableDealStore.loadLocal(gameID: gameID, storeDirectory: storeDirectory)
        let bundled = bundledSolvableDeals[gameID] ?? SolvableDealStore.loadBundled(gameID: gameID)
        // Continue after deals the bundled list already checked, and after this Mac's own search.
        local.nextDeal = max(local.nextDeal, bundled.nextDeal, 1)
        let known = Set(bundled.deals)
        let control = SolverControl()
        solvableSearchControl = control
        solvableSearchRunning = true
        solvableSearchStopped = false
        solvableSearchCancelled = false
        solvableSearchFound = SolvableDealList.merged([bundled, local], gameID: gameID).deals.count
        solvableSearchBaseline = solvableSearchFound
        solvableSearchDeal = local.nextDeal
        solvableSearchGameID = gameID
        let search = local
        let strategy = profile.solverStrategy
        solvableSearchTask = Task { [weak self] in
            let outcome = await Task.detached(priority: .utility) {
                SolvableDealSearch.run(
                    gameID: gameID,
                    existing: search,
                    limits: SolvableDealSearch.Limits(timeLimit: TimeInterval(minutes * 60), startDeal: 1),
                    budget: SolvableDealSearch.generationBudget,
                    control: control,
                    known: known,
                    prover: SolvableDealSearch.prover(strategy: strategy),
                    persist: { list in
                        try? SolvableDealStore.saveLocal(list, storeDirectory: storeDirectory)
                    },
                    progress: { progress in
                        Task { @MainActor in
                            self?.noteSolvableSearch(progress)
                        }
                    }
                )
            }.value
            try? SolvableDealStore.saveLocal(outcome.list, storeDirectory: storeDirectory)
            self?.finishSolvableSearch(outcome, gameID: gameID)
        }
    }

    func stopSolvableSearch() {
        solvableSearchControl?.cancel()
        solvableSearchTask?.cancel()
    }

    /// Called when the app is quitting so a search in flight keeps what it already wrote.
    func stopSolvableSearchForQuit() {
        stopSolvableSearch()
    }

    func noteSolvableSearch(_ progress: SolvableDealSearch.Progress) {
        guard solvableSearchRunning, progress.gameID == solvableSearchGameID else { return }
        solvableSearchDeal = progress.dealNumber
        if progress.verdict == .winnable {
            localSolvableDeals[progress.gameID] = SolvableDealStore.loadLocal(
                gameID: progress.gameID,
                storeDirectory: store.directory
            )
            recordSolvableDeal(
                gameID: progress.gameID,
                dealNumber: progress.dealNumber,
                routeLength: nil,
                strategy: profile.solverStrategy
            )
        }
        solvableSearchFound = knownSolvableCount(for: progress.gameID)
    }

    func finishSolvableSearch(_ outcome: SolvableDealSearch.Outcome, gameID: String) {
        localSolvableDeals[gameID] = outcome.list
        solvableSearchRunning = false
        solvableSearchStopped = true
        solvableSearchCancelled = outcome.cancelled
        solvableSearchFound = knownSolvableCount(for: gameID)
        solvableSearchControl = nil
        solvableSearchTask = nil
    }
}

extension AppModel {
    var solvableSearchIndicatorState: SolvableSearchIndicatorState {
        SolvableSearchIndicatorState.resolve(
            running: solvableSearchRunning,
            finished: solvableSearchStopped,
            cancelled: solvableSearchCancelled,
            foundDuringSearch: max(0, solvableSearchFound - solvableSearchBaseline)
        )
    }
}
