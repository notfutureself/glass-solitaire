import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Test func clickedHintFollowsTheSolverRouteWhenTheOptionIsOn() async throws {
    let (model, directory) = try hintModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(try plantedHintDeal())
    #expect(model.solverAsHintAvailable == false)
    #expect(model.solverAsHint == false)

    try await solveCurrent(model)
    #expect(model.solverVerdict == .winnable)
    #expect(model.solverAsHintAvailable)
    #expect(model.solverAsHint == false)
    #expect(!model.hintRoute.isEmpty)

    let generic = model.game.hint()
    model.showHint()
    #expect(model.hintMove?.action == generic?.action)

    model.setSolverAsHint(true)
    #expect(model.solverAsHint)
    model.showHint()
    let first = try #require(model.hintRoute.first)
    #expect(model.hintMove?.action == first)

    try play(first, on: model)
    #expect(model.solverAsHint)
    #expect(model.hintRouteIndex == 1)
    model.showHint()
    if model.hintRoute.indices.contains(1) {
        #expect(model.hintMove?.action == model.hintRoute[1])
    }
}

@MainActor
@Test func leavingTheSolverRouteKeepsTheHintOptionOn() async throws {
    let (model, directory) = try hintModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(try plantedHintDeal())
    try await solveCurrent(model)
    model.setSolverAsHint(true)
    #expect(model.solverAsHint)

    let routeMove = try #require(model.hintRoute.first)
    let other = try #require(model.game.proposedMoves().first { $0.action != routeMove })
    try play(other.action, on: model)
    // The player's choice stays on; only the stored route is dropped.
    #expect(model.solverAsHint)
    #expect(model.solverAsHintAvailable)

    // With the option still on, the solver looks again for the new position.
    for _ in 0..<400 {
        if !model.solverRunning, !model.hintRoute.isEmpty { break }
        try await Task.sleep(for: .milliseconds(25))
    }
    if model.solverVerdict == .winnable, let next = model.hintRoute.first, !model.game.state.won {
        model.showHint()
        #expect(model.hintMove?.action == next)
    }
    #expect(model.solverAsHint)

    model.setSolverAsHint(false)
    #expect(model.solverAsHint == false)
}

@MainActor
@Test func aSolvableDealKeepsSolverHintsWhenTheOptionIsOn() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solvable-hint-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try SolvableDealStore.saveLocal(
        SolvableDealList(gameID: "russian-solitaire", deals: [8], nextDeal: 9),
        storeDirectory: directory
    )
    let model = AppModel(storeDirectory: directory)
    // A small planted position, so the manual check finishes quickly.
    model.installGame(try plantedHintDeal())
    try await solveCurrent(model)
    model.setSolverAsHint(true)
    // Use a bundled deal known to be winnable; the planted local entry 8 is not a winnable deal.
    let bundled = try #require(model.bundledSolvableDeals["russian-solitaire"])
    #expect(bundled.deals.contains(27))
    model.localSolvableDeals["russian-solitaire"] = nil
    model.bundledSolvableDeals["russian-solitaire"] = SolvableDealList(gameID: "russian-solitaire", deals: [27], nextDeal: 28)
    model.invalidateSolvableDealCache()
    #expect(model.solvableDealsAvailable)
    model.newSolvableDeal()
    #expect(model.game.state.dealNumber == 27)
    #expect(model.currentDealStartedSolvable)
    // A new deal keeps the player's choice, and the solver fills a route for it.
    #expect(model.solverAsHint)
    for _ in 0..<800 {
        if !model.solverRunning, !model.hintRoute.isEmpty { break }
        try await Task.sleep(for: .milliseconds(25))
    }
    #expect(model.solverAsHint)
    if !model.hintRoute.isEmpty {
        model.showHint()
        #expect(model.hintMove?.action == model.hintRoute.first)
    }
}

@MainActor
private func hintModel() throws -> (AppModel, URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solver-hint-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return (AppModel(storeDirectory: directory), directory)
}

@MainActor
private func solveCurrent(_ model: AppModel) async throws {
    model.startManualSolver()
    for _ in 0..<400 {
        if !model.solverRunning { break }
        try await Task.sleep(for: .milliseconds(25))
    }
    #expect(model.solverRunning == false)
    #expect(model.solverVerdict == .winnable)
}

/// Ace and two of hearts can go home. The ace can also sit on the two, which leaves that route.
private func plantedHintDeal() throws -> PlayableGame {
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
private func play(_ action: MoveAction, on model: AppModel) throws {
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)
    switch action {
    case .stockDeal:
        model.dealStock()
    case .transfer(let from, let to, let count):
        let geometry = model.layout(in: area)
        let moving = model.game.state.piles[from].cards.suffix(count)
        let first = try #require(moving.first)
        let frame = try #require(geometry.cards.first { $0.cardID == first.id })
        let destination = try #require(geometry.slots.first { $0.pile == to })
        model.updateDrag(frame: frame, translation: .zero)
        model.endDrag(at: CGPoint(x: destination.rect.midX, y: destination.rect.midY), area: area)
        #expect(model.game.state.piles[to].cards.contains { $0.id == first.id } || model.game.state.won || housed(first.id, in: model))
    default:
        Issue.record("unexpected action \(action)")
    }
}

@MainActor
private func housed(_ cardID: Int, in model: AppModel) -> Bool {
    model.game.layout.foundations.contains { pile in
        model.game.state.piles[pile].cards.contains { $0.id == cardID }
    }
}
