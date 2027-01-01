import Foundation
import GlassSolitaireEngine

/// The two sides of the current-game page.
enum CurrentSection: Hashable {
    case actions
    case solver
}

enum InterruptChoice {
    case proceed
    case cancel
}

/// A winnable or unwinnable verdict proven for one position of the current deal.
struct ProvenSolverResult: Equatable, Sendable {
    var verdict: SolverVerdict
    var stop: SolverStop?
    var route: [MoveAction]
    var hintRoute: [MoveAction]
    var hintRouteIndex: Int
}

enum DealChange: Equatable {
    case newDeal
    case restart
    case commitField(Int)
    case select(String)
    case returnToPrevious
    case solvableDeal
}

struct SolverPathLostAlert: Equatable, Sendable {
    var verdict: SolverVerdict
    /// Undo depth to rewind to so the player returns to the last predictable position, if behind current depth.
    var rewindUndoDepth: Int?
}

extension AppModel {
    var automaticSolverAvailable: Bool {
        AutomaticSolverPolicy.isAvailable(gameID: game.metadata.id)
    }

    var automaticSolverSwitchOn: Bool {
        (automaticSolverAvailable && profile.automaticSolver) || solverAsHint
    }

    func solverVerdictText() -> String? {
        switch solverVerdict {
        case .winnable: text("solver.winnable")
        case .unwinnable: text("solver.unwinnable")
        case .undetermined: text("solver.undetermined")
        case nil: nil
        }
    }

    func solverProgressText() -> String {
        StringCatalog.format("solver.running", catalogLanguage, solverNodes)
    }

    /// The search the player picked. Automatic resolves per game.
    var solverStrategy: SolverStrategy {
        profile.solverStrategy
    }

    /// The search that runs for the current game.
    var resolvedSolverStrategy: SolverStrategy {
        profile.solverStrategy.resolved(for: game.metadata.id)
    }

    func solverStrategyNoteKey() -> String {
        switch profile.solverStrategy {
        case .automatic: "solver.strategy.note.automatic"
        case .exact: "solver.strategy.note.exact"
        case .heuristic: "solver.strategy.note.heuristic"
        }
    }

    func setSolverStrategy(_ strategy: SolverStrategy) {
        guard profile.solverStrategy != strategy else { return }
        profile.solverStrategy = strategy
        persist()
        // A running search used the previous choice. Stop it, and let the automatic
        // check start again with the new one.
        if solverRunning {
            let manual = solverManual
            cancelSolverSearch()
            if manual {
                beginSolver(budget: AutomaticSolverPolicy.manualBudget, manual: true)
            } else {
                scheduleAutomaticSolver()
            }
        } else {
            scheduleAutomaticSolver()
        }
    }

    func setAutomaticSolver(_ enabled: Bool) {
        guard automaticSolverAvailable else { return }
        profile.automaticSolver = enabled
        if !enabled && solverAsHint {
            solverAsHint = false
        }
        persist()
        if enabled {
            holdAutomatic = false
            if !solverRunning {
                scheduleAutomaticSolver()
            }
        } else if solverRunning, !solverManual {
            stopSolver()
        }
    }

    func startManualSolver() {
        guard !isReplaying else { return }
        holdAutomatic = false
        beginSolver(budget: AutomaticSolverPolicy.manualBudget, manual: true)
    }

    /// Offered after a search that stopped on a budget. The longer search still ends at `miningBudget`.
    var solverMiningOffered: Bool {
        guard !solverRunning, !isReplaying, !game.state.won else { return false }
        guard let verdict = solverVerdict, let stop = solverStop else { return false }
        return AutomaticSolverPolicy.offersMining(verdict: verdict, stop: stop)
    }

    /// Player-started long search. Never starts on its own.
    func startMiningSolver() {
        guard solverMiningOffered else { return }
        holdAutomatic = false
        beginSolver(budget: AutomaticSolverPolicy.miningBudget, manual: true)
    }

    /// Menu and sidebar hard stop. The search ends on the next position it checks.
    func stopSolver() {
        holdAutomatic = true
        cancelSolverSearch()
    }

    func solverAllows(_ change: DealChange) -> Bool {
        guard solverRunning else { return true }
        // Solver hints run automatically in the background, including on every solvable-pool deal.
        // Changing the deal discards that background search without another confirmation.
        if !solverManual && solverAsHint {
            cancelSolverSearch()
            return true
        }
        pendingDealChange = change
        interruptChoice = .cancel
        confirmSolverCancel = true
        return false
    }

    func solverDialogDismissed() {
        let proceed = interruptChoice == .proceed
        let change = pendingDealChange
        guard change != nil || proceed else { return }
        interruptChoice = .cancel
        pendingDealChange = nil
        guard proceed, let change else {
            dealField = String(game.state.dealNumber)
            return
        }
        holdAutomatic = false
        cancelSolverSearch()
        switch change {
        case .newDeal:
            performNewDeal()
        case .restart:
            performRestartDeal()
        case .commitField(let number):
            performCommitDealField(number)
        case .select(let id):
            performSelectGame(id)
        case .returnToPrevious:
            performReturnToPreviousGame()
        case .solvableDeal:
            performNewSolvableDeal()
        }
    }

    func noteSolverPositionChanged(played action: MoveAction? = nil, debounce: Bool = false) {
        provenSolverResult = nil
        if !isReplaying {
            holdAutomatic = false
        }
        noteHintRoute(played: action)
        // A move that followed the stored route reaches another position on the same proven
        // solution. The rest of that route still wins, so keep it and the Winnable verdict
        // instead of searching again: a fresh route for the new position can begin by moving
        // the same cards back, which sends the hint into a loop between identical cards.
        let stayedOnProvenRoute = action != nil && hintRoute.indices.contains(hintRouteIndex)
        cancelSolverSearch()
        if stayedOnProvenRoute {
            solverVerdict = .winnable
            solverRoute = Array(hintRoute[hintRouteIndex...])
            provenSolverResult = ProvenSolverResult(
                verdict: .winnable,
                stop: nil,
                route: solverRoute,
                hintRoute: hintRoute,
                hintRouteIndex: hintRouteIndex
            )
        }
        if !isReplaying {
            if debounce {
                let delay = solverUndoDebounce
                solverDebounceTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: delay)
                    guard let self, !Task.isCancelled else { return }
                    self.solverDebounceTask = nil
                    self.scheduleAutomaticSolver()
                }
            } else {
                scheduleAutomaticSolver()
            }
        }
    }

    /// A move that follows the stored route keeps the route. Any other change drops the stored
    /// route only. The player's "Use the solver as hint" choice stays as the player left it, and
    /// the solver looks for a new route for the new position.
    func noteHintRoute(played action: MoveAction?) {
        guard !hintRoute.isEmpty else { return }
        if let action, hintRoute.indices.contains(hintRouteIndex), action == hintRoute[hintRouteIndex] {
            hintRouteIndex += 1
            lastPredictableUndoDepth = game.history.undoCount
            if !hintRoute.indices.contains(hintRouteIndex) {
                clearHintRoute()
            }
            return
        }
        clearHintRoute()
    }

    func clearHintRoute() {
        hintRoute = []
        hintRouteIndex = 0
    }

    /// The background solver also runs while the player wants solver hints and no route is stored,
    /// so hints can follow a fresh solution even when Automatic is off.
    var solverHintsWantRoute: Bool {
        solverAsHint && hintRoute.isEmpty && solverVerdict != .unwinnable
    }

    /// The current position already has a proven win and a stored route for the hint.
    /// Searching it again in the background cannot add anything, and a shorter search
    /// that stops at a limit would only hide the result already found.
    var currentPositionAlreadySolved: Bool {
        solverVerdict == .winnable && hintRoute.indices.contains(hintRouteIndex)
    }

    func scheduleAutomaticSolver() {
        let automatic = profile.automaticSolver && automaticSolverAvailable
        guard automatic || solverHintsWantRoute, !holdAutomatic else { return }
        guard !currentPositionAlreadySolved else { return }
        guard !solverRunning, !isReplaying, !game.state.won else { return }
        beginSolver(budget: automatic ? AutomaticSolverPolicy.automaticBudget : AutomaticSolverPolicy.manualBudget, manual: false)
    }

    func beginSolver(budget: SolverBudget, manual: Bool) {
        solverTask?.cancel()
        solverTask = nil
        solverControl?.cancel()
        let control = SolverControl()
        solverControl = control
        solverRunID += 1
        let run = solverRunID
        solverManual = manual
        solverRunning = true
        if let proven = provenSolverResult {
            // Same position: keep showing the verdict already proven while the new search runs.
            solverVerdict = proven.verdict
            solverStop = proven.stop
            solverRoute = proven.route
        } else {
            solverVerdict = nil
            solverStop = nil
            solverRoute = []
        }
        solverNodes = 0
        let snapshot = game
        let strategy = profile.solverStrategy
        solverTask = Task { [weak self] in
            let handle = await SolverCoordinator.shared.start(
                game: snapshot,
                budget: budget,
                strategy: strategy,
                control: control,
                progress: { progress in
                    let nodes = progress.nodes
                    Task { @MainActor in
                        self?.noteSolverNodes(nodes, run: run)
                    }
                }
            )
            let result = await handle.value()
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.finishSolver(result, run: run)
            }
        }
    }

    func cancelSolverSearch() {
        solverDebounceTask?.cancel()
        solverDebounceTask = nil
        solverTask?.cancel()
        solverTask = nil
        solverControl?.cancel()
        solverControl = nil
        solverRunID += 1
        if solverRunning { solverRunning = false }
        if solverVerdict != nil { solverVerdict = nil }
        if solverStop != nil { solverStop = nil }
        if !solverRoute.isEmpty { solverRoute = [] }
        if solverNodes != 0 { solverNodes = 0 }
    }

    /// Stops background automatic search when the game window closes (Cmd+W).
    func stopAutomaticSolverOnWindowClose() {
        guard !solverManual else { return }
        cancelSolverSearch()
    }

    func noteSolverNodes(_ nodes: Int, run: UInt64) {
        guard run == solverRunID, solverRunning else { return }
        solverNodes = nodes
    }

    func finishSolver(_ result: SolverResult, run: UInt64) {
        guard run == solverRunID else { return }
        solverTask = nil
        solverControl = nil
        solverRunning = false
        solverNodes = result.nodes
        guard result.stop != .cancelled else {
            solverVerdict = nil
            solverStop = nil
            solverRoute = []
            return
        }
        // The stored hint route still describes this position when the player has not moved
        // off it: a diverging move, undo, or redo clears it in `noteHintRoute`.
        let stillOnStoredRoute = hintRoute.indices.contains(hintRouteIndex)
        if result.verdict == .undetermined, let proven = provenSolverResult {
            // A shorter search of the same position hit a limit. The earlier proof stands.
            solverVerdict = proven.verdict
            solverStop = proven.stop
            solverRoute = proven.route
            if hintRoute.isEmpty, !proven.hintRoute.isEmpty {
                hintRoute = proven.hintRoute
                hintRouteIndex = proven.hintRouteIndex
            }
            return
        }
        solverVerdict = result.verdict
        solverStop = result.stop
        solverRoute = result.verdict == .winnable ? result.route : []
        if result.verdict == .winnable {
            recordSolvedDeal(routeLength: result.route.count, strategy: profile.solverStrategy)
            lastPredictableUndoDepth = game.history.undoCount
        }
        if result.verdict == .winnable, !result.route.isEmpty {
            // Keep a stored route the player is still following; a new route for the same
            // position is also a win, but it may start by undoing the previous move.
            if !hintRoute.indices.contains(hintRouteIndex) {
                hintRoute = result.route
                hintRouteIndex = 0
            }
        }
        if result.verdict == .winnable || result.verdict == .unwinnable {
            provenSolverResult = ProvenSolverResult(
                verdict: result.verdict,
                stop: result.stop,
                route: solverRoute,
                hintRoute: hintRoute,
                hintRouteIndex: hintRouteIndex
            )
        }
        if result.verdict == .undetermined || result.verdict == .unwinnable {
            // An inconclusive search of a position the player reached along the stored route,
            // or never left, does not mean the player left the solution path. Keep the route
            // and the hints on; the solver checks again after the next move.
            let inconclusiveOnStoredRoute = result.verdict == .undetermined && stillOnStoredRoute
            if inconclusiveOnStoredRoute {
                return
            }
            clearHintRoute()
            // An inconclusive short search at the start of a deal does not mean the player left
            // the solution path. Keep hints on; the solver checks again after the next move.
            let initialSearchInconclusive = result.verdict == .undetermined
                && game.state.moveCount == 0 && game.history.undoCount == 0
            if solverAsHint, !initialSearchInconclusive, !isReplaying, !game.state.won {
                solverAsHint = false
                if profile.automaticSolver {
                    profile.automaticSolver = false
                    persist()
                }
                holdAutomatic = true
                let currentDepth = game.history.undoCount
                let rewindTarget: Int? = if let saved = lastPredictableUndoDepth, saved < currentDepth {
                    saved
                } else {
                    nil
                }
                solverPathLostAlert = SolverPathLostAlert(
                    verdict: result.verdict,
                    rewindUndoDepth: rewindTarget
                )
            }
        }
    }

    func dismissSolverPathLostAlert() {
        solverPathLostAlert = nil
    }

    func rewindToLastPredictableMove() {
        guard let alert = solverPathLostAlert else { return }
        solverPathLostAlert = nil
        guard let target = alert.rewindUndoDepth else { return }
        while game.history.undoCount > target, canUndo {
            undo()
        }
        solverAsHint = true
        if automaticSolverAvailable && !profile.automaticSolver {
            profile.automaticSolver = true
            persist()
        }
        holdAutomatic = false
        cancelSolverSearch()
        scheduleAutomaticSolver()
    }
}
