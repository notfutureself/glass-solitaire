import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Test func changingTheDealWhileTheSolverRunsAsksBeforeCancelling() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solver-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    let deal = model.game.state.dealNumber
    model.startManualSolver()
    #expect(model.solverRunning)
    model.newDeal()
    #expect(model.confirmSolverCancel)
    #expect(model.game.state.dealNumber == deal)
    model.interruptChoice = .cancel
    model.confirmSolverCancel = false
    model.solverDialogDismissed()
    #expect(model.solverRunning)
    #expect(model.game.state.dealNumber == deal)

    model.newDeal()
    #expect(model.confirmSolverCancel)
    model.interruptChoice = .proceed
    model.confirmSolverCancel = false
    model.solverDialogDismissed()
    #expect(model.game.state.dealNumber == deal + 1)
    #expect(model.solverRunning == false)
    model.stopSolver()
}

@MainActor
@Test func aCardMoveCancelsTheRunningSolver() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solver-move-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.startManualSolver()
    #expect(model.solverRunning)
    model.dealStock()
    #expect(model.solverRunning == false)
    #expect(model.solverRoute.isEmpty)
    model.stopSolver()
}

@MainActor
@Test func automaticSwitchRunsForRussianSolitaire() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solver-russian-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.selectGame("russian-solitaire")
    #expect(model.automaticSolverAvailable)
    model.setAutomaticSolver(true)
    #expect(model.profile.automaticSolver)
    #expect(model.solverRunning)
    model.stopSolver()
    #expect(model.solverRunning == false)
    #expect(model.profile.automaticSolver)
}

@MainActor
@Test func automaticSwitchRunsForFortyThieves() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solver-auto-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.selectGame("forty-thieves")
    #expect(model.automaticSolverAvailable)
    model.setAutomaticSolver(true)
    #expect(model.profile.automaticSolver)
    #expect(model.solverRunning)
    model.stopSolver()
    #expect(model.solverRunning == false)
    #expect(model.profile.automaticSolver)
}

@MainActor
@Test func automaticSwitchRunsForDoubleRussianSolitaire() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solver-double-russian-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.selectGame("double-russian-solitaire")
    #expect(model.automaticSolverAvailable)
    model.setAutomaticSolver(true)
    #expect(model.profile.automaticSolver)
    #expect(model.solverRunning)
    model.stopSolver()
    #expect(model.solverRunning == false)
    #expect(model.profile.automaticSolver)
}

@MainActor
@Test func automaticModeRechecksKlondikeAfterAMoveAndCanBeTurnedOff() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solver-klondike-auto-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.selectGame("klondike")
    #expect(model.automaticSolverAvailable)
    #expect(model.profile.automaticSolver == false)
    model.setAutomaticSolver(true)
    #expect(model.profile.automaticSolver)
    #expect(model.solverRunning)
    try await waitUntilSolverSettles(model)
    #expect(model.solverVerdict != nil)

    model.dealStock()
    #expect(model.solverRunning)
    try await waitUntilSolverSettles(model)
    #expect(model.solverVerdict != nil)

    model.setAutomaticSolver(false)
    #expect(model.profile.automaticSolver == false)
    model.dealStock()
    #expect(model.solverRunning == false)
    model.stopSolver()
}

@MainActor
private func waitUntilSolverSettles(_ model: AppModel) async throws {
    for _ in 0..<80 {
        if !model.solverRunning { return }
        try await Task.sleep(for: .milliseconds(50))
    }
    Issue.record("automatic solver did not finish")
}
