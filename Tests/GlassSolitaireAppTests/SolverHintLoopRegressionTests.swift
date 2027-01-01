import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

// Regression tests for the second TestFlight 2.1.4 (13) report on Double Russian Solitaire:
// with Automatic and Use Solver as Hint on and a Winnable result, following the solver hint
// (Move 10 of Spades, 4 cards, onto Jack of Spades) made the next hint send the same cards
// back onto the other Jack of Spades, and the hint looped forever.

@MainActor
private func loopModel() throws -> (AppModel, URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-hint-loop-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return (AppModel(storeDirectory: directory), directory)
}

private func reverses(_ a: MoveAction, _ b: MoveAction) -> Bool {
    guard case .transfer(let af, let at, let ac) = a, case .transfer(let bf, let bt, let bc) = b else { return false }
    return af == bt && at == bf && ac == bc
}

@MainActor
private func waitForSolver(_ model: AppModel) async throws {
    for _ in 0..<2400 {
        if !model.solverRunning, model.solverDebounceTask == nil { break }
        try await Task.sleep(for: .milliseconds(25))
    }
}

@MainActor
@Test func followingSolverHintsOnDoubleRussianNeverSendsTheSameCardsBack() async throws {
    let (model, directory) = try loopModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 3))
    model.installGame(game)
    model.startManualSolver()
    try await waitForSolver(model)
    #expect(model.solverVerdict == .winnable)
    #expect(!model.hintRoute.isEmpty)
    model.setAutomaticSolver(true)
    model.setSolverAsHint(true)
    #expect(model.solverAsHint)

    var previous: MoveAction?
    var steps = 0
    var reversals = 0
    var sawFourCardSpadeMove = false
    while steps < 400, !model.game.state.won {
        model.showHint()
        guard let hint = model.hintMove else {
            Issue.record("no solver hint at step \(steps)")
            break
        }
        let index = model.hintRouteIndex
        #expect(model.hintRoute.indices.contains(index) && model.hintRoute[index] == hint.action)
        if let previous, reverses(hint.action, previous) { reversals += 1 }
        if case .transfer(let from, _, let count) = hint.action, count == 4,
           let card = model.game.state.piles[from].cards.last, card.suit == .spades {
            sawFourCardSpadeMove = true
        }
        #expect(model.solverVerdict == .winnable)
        #expect(model.solverPathLostAlert == nil)
        let applied = model.game.apply(hint); #expect(applied)
        model.noteSolverPositionChanged(played: hint.action)
        previous = hint.action
        steps += 1
        try await waitForSolver(model)
    }
    #expect(reversals == 0)
    #expect(model.game.state.won)
    _ = sawFourCardSpadeMove
}

@MainActor
@Test func solverHintNeverFallsBackToTheGenericHintWhenTheRouteIsMissing() async throws {
    let (model, directory) = try loopModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 3))
    model.installGame(game)
    model.startManualSolver()
    try await waitForSolver(model)
    model.setAutomaticSolver(true)
    model.setSolverAsHint(true)
    model.clearHintRoute()
    model.languageOverride = .en

    model.showHint()
    #expect(model.hintMove == nil)
    let note = try #require(model.statusNote)
    #expect(note == model.text("status.solverHintSearching") || note == model.text("status.solverHintNoRoute"))
    #expect(note != model.game.hint().map { _ in "" })
}

@MainActor
@Test func theGenericHintDoesNotSuggestUndoingTheLastMove() async throws {
    let (model, directory) = try loopModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 3))
    model.installGame(game)
    let first = try #require(model.game.hints().first)
    let appliedFirst = model.game.apply(first); #expect(appliedFirst)
    #expect(model.reversesLastMove(first.action) == false)
    if case .transfer(let from, let to, let count) = first.action {
        #expect(model.reversesLastMove(.transfer(from: to, to: from, count: count)))
    }
    model.showHint()
    if let hint = model.hintMove {
        #expect(!model.reversesLastMove(hint.action))
    }
}
