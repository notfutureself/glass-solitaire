import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

// Regression tests for the TestFlight 2.1.4 (13) report on Double Russian Solitaire:
// with Automatic on and a Winnable result, turning on Use Solver as Hint showed
// "Left the Solution Path" without any move, and turning Automatic on replaced the
// Winnable result found by Keep Mining with "Could not determine".

@MainActor
private func regressionModel() throws -> (AppModel, URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-hint-path-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return (AppModel(storeDirectory: directory), directory)
}

/// Ace and two of hearts can go home. The ace can also sit on the two, which leaves that route.
@MainActor
private func regressionDeal() throws -> PlayableGame {
    var game = try #require(GameCatalog.make(id: "russian-solitaire", dealNumber: 1))
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let tableau = game.layout.tableau
    game.state.piles[tableau[0]].cards = [Card(id: 1, suit: .hearts, rank: .ace, faceUp: true)]
    game.state.piles[tableau[1]].cards = [Card(id: 2, suit: .hearts, rank: .two, faceUp: true)]
    game.state.won = false
    game.state.moveCount = 0
    game.state.score = 0
    return game
}

@MainActor
private func solveByHand(_ model: AppModel) async throws {
    model.startManualSolver()
    for _ in 0..<400 {
        if !model.solverRunning { break }
        try await Task.sleep(for: .milliseconds(25))
    }
    #expect(model.solverRunning == false)
    #expect(model.solverVerdict == .winnable)
    #expect(!model.hintRoute.isEmpty)
}

@MainActor
private func settle(_ model: AppModel) async throws {
    for _ in 0..<40 {
        try await Task.sleep(for: .milliseconds(25))
        if !model.solverRunning, model.solverDebounceTask == nil { break }
    }
    try await Task.sleep(for: .milliseconds(150))
}

@MainActor
@Test func turningOnSolverHintKeepsTheWinnableResultAndShowsNoPathAlert() async throws {
    let (model, directory) = try regressionModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(try regressionDeal())
    try await solveByHand(model)
    model.setAutomaticSolver(true)
    try await settle(model)
    #expect(model.solverVerdict == .winnable)
    let route = model.hintRoute

    // Moves already played on this deal, as in the report (15 moves, no card touched since).
    model.game.state.moveCount = 15
    model.setSolverAsHint(true)
    #expect(model.solverAsHint)
    // Right after the toggle: no new search may start and hide the result already found.
    #expect(model.solverRunning == false)
    #expect(model.solverVerdict == .winnable)
    try await settle(model)

    #expect(model.solverPathLostAlert == nil)
    #expect(model.solverAsHint)
    #expect(model.automaticSolverSwitchOn)
    #expect(model.solverVerdict == .winnable)
    #expect(model.hintRoute == route)
}

@MainActor
@Test func turningAutomaticOnKeepsAWinnableResultAlreadyFoundForThisPosition() async throws {
    let (model, directory) = try regressionModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(try regressionDeal())
    model.setAutomaticSolver(false)
    try await solveByHand(model)

    model.setAutomaticSolver(true)
    #expect(model.solverRunning == false)
    #expect(model.solverVerdict == .winnable)
    try await settle(model)
    #expect(model.solverVerdict == .winnable)
    #expect(model.solverAsHintAvailable)

    model.setAutomaticSolver(false)
    try await settle(model)
    #expect(model.solverVerdict == .winnable)
}

@MainActor
@Test func anInconclusiveRecheckOfTheSameSolvedPositionKeepsTheProvenResult() async throws {
    let (model, directory) = try regressionModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(try regressionDeal())
    try await solveByHand(model)
    model.game.state.moveCount = 15
    model.profile.automaticSolver = true
    model.solverAsHint = true
    let route = model.hintRoute

    // A manual recheck of the same position stops at a limit.
    model.solverRunID += 1
    model.solverRunning = true
    model.finishSolver(
        SolverResult.make(verdict: .undetermined, stop: .timeBudget, route: [], nodes: 500, seconds: 0.35),
        run: model.solverRunID
    )

    #expect(model.solverVerdict == .winnable)
    #expect(model.hintRoute == route)
    #expect(model.solverAsHint)
    #expect(model.solverPathLostAlert == nil)
}

@MainActor
@Test func anInconclusiveSearchAfterAMoveAlongTheStoredRouteShowsNoPathAlert() async throws {
    let (model, directory) = try regressionModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(try regressionDeal())
    try await solveByHand(model)
    model.profile.automaticSolver = true
    model.solverAsHint = true
    let first = try #require(model.hintRoute.first)
    guard case .transfer(let from, let to, let count) = first else {
        Issue.record("unexpected first route move")
        return
    }
    let moving = Array(model.game.state.piles[from].cards.suffix(count))
    _ = model.game.apply(Move(action: first, label: ""))
    _ = (to, moving)
    model.noteSolverPositionChanged(played: first)
    #expect(model.hintRouteIndex == 1 || model.hintRoute.isEmpty)
    model.cancelSolverSearch()
    guard !model.hintRoute.isEmpty else { return }

    model.solverRunID += 1
    model.solverRunning = true
    model.finishSolver(
        SolverResult.make(verdict: .undetermined, stop: .timeBudget, route: [], nodes: 500, seconds: 0.35),
        run: model.solverRunID
    )
    #expect(model.solverPathLostAlert == nil)
    #expect(model.solverAsHint)
    #expect(!model.hintRoute.isEmpty)
}

@MainActor
@Test func leavingTheStoredRouteStillShowsThePathAlert() async throws {
    let (model, directory) = try regressionModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(try regressionDeal())
    try await solveByHand(model)
    model.profile.automaticSolver = true
    model.solverAsHint = true
    let routeMove = try #require(model.hintRoute.first)
    let other = try #require(model.game.proposedMoves().first { $0.action != routeMove })
    _ = model.game.apply(other)
    model.noteSolverPositionChanged(played: other.action)
    #expect(model.hintRoute.isEmpty)
    model.cancelSolverSearch()

    model.solverRunID += 1
    model.solverRunning = true
    model.finishSolver(
        SolverResult.make(verdict: .undetermined, stop: .timeBudget, route: [], nodes: 500, seconds: 0.35),
        run: model.solverRunID
    )
    #expect(model.solverPathLostAlert?.verdict == .undetermined)
    #expect(!model.solverAsHint)
}

@MainActor
@Test func theAutomaticToggleLabelFollowsTheAppLanguageInBothStates() throws {
    let (model, directory) = try regressionModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.languageOverride = .en
    #expect(model.text("solver.automatic") == "Automatic")
    model.setAutomaticSolver(true)
    #expect(model.text("solver.automatic") == "Automatic")
    model.languageOverride = .ptBR
    #expect(model.text("solver.automatic") == "Automático")
    model.setAutomaticSolver(false)
    #expect(model.text("solver.automatic") == "Automático")
}
