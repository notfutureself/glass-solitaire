import Foundation
import Testing
@testable import GlassSolitaireEngine

@Test func positionKeyIgnoresScoreAndMoveCountAndKeepsFaceRoundAndSymmetry() throws {
    var game = try #require(GameCatalog.make(id: "russian-solitaire", dealNumber: 3))
    let original = SolverPosition.key(of: game)
    game.state.moveCount = 40
    game.state.score = -15
    game.state.seed = 99
    game.state.dealNumber = 8
    game.state.won = true
    game.state.maxRounds = 7
    #expect(SolverPosition.key(of: game) == original)

    game.state.round = 4
    #expect(SolverPosition.key(of: game) != original)
    game.state.round = 1
    game.state.baseRank = .ace
    #expect(SolverPosition.key(of: game) != original)
    game.state.baseRank = nil
    game.state.sequence = 3
    #expect(SolverPosition.key(of: game) != original)
    game.state.sequence = 0

    let column = game.layout.tableau[0]
    let faceIndex = try #require(game.state.piles[column].cards.indices.first)
    game.state.piles[column].cards[faceIndex].faceUp.toggle()
    let flipped = SolverPosition.key(of: game)
    #expect(flipped != original)
    game.state.piles[column].cards[faceIndex].faceUp.toggle()
    #expect(SolverPosition.key(of: game) == original)

    var swapped = game
    let left = game.layout.tableau[1]
    let right = game.layout.tableau[4]
    swapped.state.piles[left].cards = game.state.piles[right].cards
    swapped.state.piles[right].cards = game.state.piles[left].cards
    #expect(SolverPosition.key(of: swapped) == SolverPosition.key(of: game))

    let move = Move(
        action: .transfer(from: left, to: right, count: 1),
        label: "ignored",
        checkpointBefore: game.state.checkpoint,
        checkpointAfter: game.state.checkpoint
    )
    #expect(move.checkpointBefore != nil)
    #expect(SolverPosition.key(of: game) == original)
}

@Test func russianSolitaireFindsAShortWinAndProvesAStuckDeal() throws {
    let won = try russian(columns: [
        [Card(id: 1, suit: .hearts, rank: .ace, faceUp: true)],
        [Card(id: 2, suit: .hearts, rank: .two, faceUp: true)]
    ])
    let result = WinnabilitySolver.solve(
        game: won,
        budget: SolverBudget(maxNodes: 100, maxSeconds: 2, maxTableEntries: 100),
        control: SolverControl()
    )
    #expect(result.verdict == .winnable)
    #expect(result.stop == .solved)
    #expect(SolverRoute.wins(result.route, from: won))

    let stuck = try russian(columns: [
        [Card(id: 3, suit: .spades, rank: .five, faceUp: true)]
    ])
    let loss = WinnabilitySolver.solve(
        game: stuck,
        budget: SolverBudget(maxNodes: 20, maxSeconds: 2, maxTableEntries: 20),
        control: SolverControl()
    )
    #expect(loss.verdict == .unwinnable)
    #expect(loss.stop == .exhausted)
    #expect(loss.route.isEmpty)
}

@Test func aShortBudgetIsUndeterminedRatherThanUnwinnable() throws {
    let game = try russian(columns: [
        [Card(id: 1, suit: .hearts, rank: .ace, faceUp: true)],
        [Card(id: 2, suit: .hearts, rank: .two, faceUp: true)]
    ])
    let result = WinnabilitySolver.solve(
        game: game,
        budget: SolverBudget(maxNodes: 1, maxSeconds: 2, maxTableEntries: 10),
        control: SolverControl()
    )
    #expect(result.verdict == .undetermined)
    #expect(result.verdict != .unwinnable)
    #expect(result.stop == .nodeBudget)
}

@Test func cancellingTheSearchIsUndetermined() throws {
    let game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
    let control = SolverControl()
    control.cancel()
    let result = WinnabilitySolver.solve(
        game: game,
        budget: SolverBudget(maxNodes: 100_000, maxSeconds: 5, maxTableEntries: 10_000),
        control: control
    )
    #expect(result.verdict == .undetermined)
    #expect(result.stop == .cancelled)
    #expect(result.verdict != .unwinnable)
}

@Test func sameSuitGamesDoNotCommitKlondikeFoundationMoves() throws {
    for id in ["russian-solitaire", "yukon", "klondike"] {
        let game = try #require(GameCatalog.make(id: id, dealNumber: 1))
        #expect(game.solverCommittedMoves().isEmpty, "\(id) committed a shortcut")
    }
    let russian = try #require(GameCatalog.make(id: "russian-solitaire", dealNumber: 1))
    #expect(russian.solverSymmetryGroups().contains(russian.layout.tableau))
}

@Test func oneCoordinatorRunsOneSearchAtATime() async throws {
    let coordinator = SolverCoordinator()
    let game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
    let budget = SolverBudget(maxNodes: 5_000_000, maxSeconds: 30, maxTableEntries: 200_000)
    let firstControl = SolverControl()
    let first = await coordinator.start(game: game, budget: budget, control: firstControl) { _ in }
    try await Task.sleep(for: .milliseconds(150))
    let entered = await coordinator.peakConcurrency()
    #expect(entered == 1)
    let secondControl = SolverControl()
    let second = await coordinator.start(game: game, budget: budget, control: secondControl) { _ in }
    firstControl.cancel()
    let firstResult = await first.value()
    #expect(firstResult.verdict == .undetermined)
    #expect(firstResult.stop == .cancelled)
    secondControl.cancel()
    let secondResult = await second.value()
    #expect(secondResult.verdict == .undetermined)
    #expect(secondResult.stop == .cancelled)
    let peak = await coordinator.peakConcurrency()
    #expect(peak == 1)
}

@Test func everyRegisteredGameAnswersTheSolver() throws {
    let budget = SolverBudget(maxNodes: 60, maxSeconds: 0.05, maxTableEntries: 60)
    #expect(!GameCatalog.allMetadata.isEmpty)
    for meta in GameCatalog.allMetadata {
        let game = try #require(GameCatalog.make(id: meta.id, dealNumber: 1), "\(meta.id) did not deal")
        let result = WinnabilitySolver.solve(game: game, budget: budget, control: SolverControl())
        switch result.verdict {
        case .winnable:
            #expect(SolverRoute.wins(result.route, from: game), "\(meta.id) route did not win")
        case .unwinnable, .undetermined:
            #expect(result.route.isEmpty, "\(meta.id) kept a route without a win")
        }
    }
}

@Test func automaticModeIsAvailableForEveryCatalogGame() {
    #expect(GameCatalog.allMetadata.count == 220)
    #expect(AutomaticSolverPolicy.availableGameIDs.count == 220)
    for meta in GameCatalog.allMetadata {
        #expect(AutomaticSolverPolicy.isAvailable(gameID: meta.id), "\(meta.id) should offer automatic mode")
    }
    for id in AutomaticSolverPolicy.measuredGameIDs {
        #expect(AutomaticSolverPolicy.availableGameIDs.contains(id), "\(id) is a measured favorite")
    }
    for id in ["forty-thieves", "double-russian-solitaire", "double-russian-spider"] {
        #expect(AutomaticSolverPolicy.isAvailable(gameID: id), "\(id) should offer automatic mode")
    }
    #expect(!AutomaticSolverPolicy.isAvailable(gameID: "not-a-game"))
}

@Test func remainingBenchmarkGamesAreTheUnmeasuredCatalog() {
    let remaining = AutomaticSolverPolicy.remainingBenchmarkGameIDs
    #expect(remaining.count == 210)
    #expect(Set(remaining).isDisjoint(with: Set(AutomaticSolverPolicy.measuredGameIDs)))
    #expect(Set(remaining).union(AutomaticSolverPolicy.measuredGameIDs) == AutomaticSolverPolicy.availableGameIDs)
    #expect(remaining.contains("forty-thieves"))
    #expect(remaining.contains("double-russian-solitaire"))
    if ProcessInfo.processInfo.environment["GLASS_SOLITAIRE_BENCHMARK_LIST"] == "1" {
        print("BEGIN_REMAINING_IDS")
        for id in remaining {
            print(id)
        }
        print("END_REMAINING_IDS")
    }
}

@Test func keepMiningIsOfferedOnlyAfterABudgetStop() {
    #expect(AutomaticSolverPolicy.offersMining(verdict: .undetermined, stop: .timeBudget))
    #expect(AutomaticSolverPolicy.offersMining(verdict: .undetermined, stop: .nodeBudget))
    #expect(AutomaticSolverPolicy.offersMining(verdict: .undetermined, stop: .memoryBudget))
    #expect(!AutomaticSolverPolicy.offersMining(verdict: .undetermined, stop: .exhausted))
    #expect(!AutomaticSolverPolicy.offersMining(verdict: .undetermined, stop: .cancelled))
    #expect(!AutomaticSolverPolicy.offersMining(verdict: .winnable, stop: .solved))
    #expect(!AutomaticSolverPolicy.offersMining(verdict: .unwinnable, stop: .exhausted))
    #expect(AutomaticSolverPolicy.miningBudget.maxNodes > AutomaticSolverPolicy.manualBudget.maxNodes)
    #expect(AutomaticSolverPolicy.miningBudget.maxSeconds > AutomaticSolverPolicy.manualBudget.maxSeconds)
    #expect(AutomaticSolverPolicy.miningBudget.maxTableEntries > AutomaticSolverPolicy.manualBudget.maxTableEntries)
}

@Test func sampledDealsKeepTheProvedVerdicts() throws {
    let budget = SolverBudget(maxNodes: 200_000, maxSeconds: 5, maxTableEntries: 200_000)
    for deal in [1, 2] {
        let game = try #require(GameCatalog.make(id: "russian-solitaire", dealNumber: deal))
        let result = WinnabilitySolver.solve(game: game, budget: budget, control: SolverControl())
        #expect(result.verdict == .unwinnable, "russian \(deal) \(result.verdict) \(result.stop)")
        #expect(result.stop == .exhausted)
        #expect(result.route.isEmpty)
    }
    for deal in [27, 38] {
        let game = try #require(GameCatalog.make(id: "russian-solitaire", dealNumber: deal))
        let result = WinnabilitySolver.solve(game: game, budget: budget, control: SolverControl())
        #expect(result.verdict == .winnable, "russian \(deal) \(result.verdict) \(result.stop)")
        #expect(result.stop == .solved)
        #expect(SolverRoute.wins(result.route, from: game))
    }
    let yukon = try #require(GameCatalog.make(id: "yukon", dealNumber: 2))
    let yukonResult = WinnabilitySolver.solve(game: yukon, budget: budget, control: SolverControl())
    #expect(yukonResult.verdict == .winnable, "yukon 2 \(yukonResult.verdict) \(yukonResult.stop)")
    #expect(SolverRoute.wins(yukonResult.route, from: yukon))
}

@Test func alternateColorRunsCommitSafeFoundationMovesAndSameSuitDoesNot() throws {
    let russian = try planted("russian-solitaire", columns: [
        [Card(id: 1, suit: .hearts, rank: .ace, faceUp: true)],
        [Card(id: 2, suit: .hearts, rank: .two, faceUp: true)]
    ])
    let russianMoves = russian.solverSearchMoves()
    #expect(russianMoves.contains { isFoundation($0) })
    #expect(russianMoves.contains { isTableau($0, in: russian) })

    let klondike = try planted("klondike", columns: [
        [Card(id: 1, suit: .hearts, rank: .ace, faceUp: true)],
        [Card(id: 2, suit: .hearts, rank: .two, faceUp: true)]
    ])
    let klondikeMoves = klondike.solverSearchMoves()
    #expect(!klondikeMoves.isEmpty)
    #expect(klondikeMoves.allSatisfy { isFoundation($0) })
    let klondikeResult = WinnabilitySolver.solve(
        game: klondike,
        budget: SolverBudget(maxNodes: 100, maxSeconds: 2, maxTableEntries: 100),
        control: SolverControl()
    )
    #expect(klondikeResult.verdict == .winnable)
    #expect(SolverRoute.wins(klondikeResult.route, from: klondike))

    let yukon = try planted("yukon", columns: [
        [Card(id: 1, suit: .hearts, rank: .ace, faceUp: true)],
        [Card(id: 2, suit: .spades, rank: .two, faceUp: true)]
    ])
    #expect(yukon.solverSearchMoves().contains { isTableau($0, in: yukon) })
}

@Test func restoringACheckpointPutsThePositionKeyBack() throws {
    var game = try #require(GameCatalog.make(id: "freecell", dealNumber: 1))
    let before = SolverPosition.key(of: game)
    let move = try #require(game.solverSearchMoves().first)
    let checkpoint = game.state.checkpoint
    game.performProposed(move)
    game.normalizeAfterMove()
    #expect(SolverPosition.key(of: game) != before)
    game.state.restore(checkpoint)
    #expect(SolverPosition.key(of: game) == before)
}

@Test func remainingCatalogSolveTimes() throws {
    guard ProcessInfo.processInfo.environment["GLASS_SOLITAIRE_SOLVER_BENCHMARK"] == "1" else { return }
    let deals = [1, 2]
    var budgets: [(String, SolverBudget)] = [
        ("automatic", AutomaticSolverPolicy.automaticBudget)
    ]
    if ProcessInfo.processInfo.environment["GLASS_SOLITAIRE_SOLVER_BENCHMARK_MANUAL"] == "1" {
        budgets.append(("manual", AutomaticSolverPolicy.manualBudget))
    }
    var lines = ["game,deal,budget,verdict,stop,nodes,seconds"]
    for id in AutomaticSolverPolicy.remainingBenchmarkGameIDs {
        for deal in deals {
            for (name, budget) in budgets {
                let game = try #require(GameCatalog.make(id: id, dealNumber: deal))
                let result = WinnabilitySolver.solve(
                    game: game,
                    strategy: SolverStrategy.automatic.resolved(for: id),
                    budget: budget,
                    control: SolverControl()
                )
                let line = "\(id),\(deal),\(name),\(result.verdict.rawValue),\(result.stop.rawValue),\(result.nodes),\(String(format: "%.3f", result.seconds))"
                lines.append(line)
                print(line)
            }
        }
    }
    let directory = ProcessInfo.processInfo.environment["GLASS_SOLITAIRE_BENCHMARK_DIR"]
        ?? FileManager.default.temporaryDirectory.appendingPathComponent("glass-solitaire-solver-benchmark", isDirectory: true).path
    let folder = URL(fileURLWithPath: directory, isDirectory: true).standardizedFileURL
    let repoMarker = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        .appendingPathComponent("docs/tech/_index.md")
    if FileManager.default.fileExists(atPath: repoMarker.path) {
        let repoRoot = repoMarker.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().standardizedFileURL.path
        if folder.path == repoRoot || folder.path.hasPrefix(repoRoot + "/") {
            Issue.record("Benchmark logs must stay outside the repository.")
            return
        }
    }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent("remaining-catalog.csv")
    try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
}

@Test func favoriteSolveTimes() throws {
    guard ProcessInfo.processInfo.environment["PYSOL_SOLVER_BENCHMARK"] == "1" else { return }
    let deals = [1, 2]
    let budgets = [
        ("automatic", AutomaticSolverPolicy.automaticBudget),
        ("patient", SolverBudget(maxNodes: 200_000, maxSeconds: 3, maxTableEntries: 200_000))
    ]
    var lines = ["game,deal,budget,verdict,stop,nodes,seconds"]
    for id in AutomaticSolverPolicy.measuredGameIDs {
        for deal in deals where budgets.contains(where: { _ in true }) {
            for (name, budget) in budgets {
                let game = try #require(GameCatalog.make(id: id, dealNumber: deal))
                let result = WinnabilitySolver.solve(game: game, budget: budget, control: SolverControl())
                let line = "\(id),\(deal),\(name),\(result.verdict.rawValue),\(result.stop.rawValue),\(result.nodes),\(String(format: "%.3f", result.seconds))"
                lines.append(line)
                print(line)
            }
        }
    }
    let url = URL(fileURLWithPath: "/tmp/solver-benchmark.csv")
    try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
}

private func isFoundation(_ move: Move) -> Bool {
    guard case .transfer(_, _, let count) = move.action else { return false }
    return count == 1 && move.hintScore >= HintEngine.safeFoundationScore
}

private func isTableau(_ move: Move, in game: PlayableGame) -> Bool {
    guard case .transfer(_, let to, _) = move.action else { return false }
    return game.layout.tableau.contains(to)
}

private func planted(_ id: String, columns: [[Card]]) throws -> PlayableGame {
    var game = try #require(GameCatalog.make(id: id, dealNumber: 1))
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    for (offset, cards) in columns.enumerated() {
        let pile = game.layout.tableau[offset]
        game.state.piles[pile].cards = cards
    }
    game.state.won = false
    game.state.moveCount = 0
    game.state.score = 0
    return game
}

private func russian(columns: [[Card]]) throws -> PlayableGame {
    var game = try #require(GameCatalog.make(id: "russian-solitaire", dealNumber: 1))
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    for (offset, cards) in columns.enumerated() {
        let pile = game.layout.tableau[offset]
        game.state.piles[pile].cards = cards
    }
    game.state.won = false
    game.state.moveCount = 0
    game.state.score = 0
    return game
}
