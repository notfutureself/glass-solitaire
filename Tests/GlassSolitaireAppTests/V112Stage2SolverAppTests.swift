import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
private func stage2SolverFixture(_ tag: String) -> (dir: URL, defaults: UserDefaults, suite: String) {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-v112-stage2-\(tag)-\(UUID().uuidString)", isDirectory: true)
    let suite = "io.glasssolitaire.tests.v112stage2.\(tag).\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return (dir, defaults, suite)
}

@Suite("v1.1.2 Stage 2 solver choice and solver-deal database")
@MainActor
struct V112Stage2SolverAppTests {
    @Test("The solver choice is saved in profile.json and read back, defaulting to Automatic")
    func solverChoicePersists() throws {
        let f = stage2SolverFixture("choice")
        defer {
            try? FileManager.default.removeItem(at: f.dir)
            f.defaults.removePersistentDomain(forName: f.suite)
        }
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        #expect(model.solverStrategy == .automatic)
        model.setSolverStrategy(.heuristic)
        #expect(model.solverStrategy == .heuristic)
        let again = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        #expect(again.solverStrategy == .heuristic)
        again.setSolverStrategy(.exact)
        #expect(AppModel(storeDirectory: f.dir, defaults: f.defaults).solverStrategy == .exact)
    }

    @Test("Each solver choice has its own limitation note in English and pt-BR")
    func strategyNotesAreLocalized() throws {
        let f = stage2SolverFixture("notes")
        defer {
            try? FileManager.default.removeItem(at: f.dir)
            f.defaults.removePersistentDomain(forName: f.suite)
        }
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        var keys: Set<String> = []
        for strategy in SolverStrategy.allCases {
            model.profile.solverStrategy = strategy
            keys.insert(model.solverStrategyNoteKey())
        }
        #expect(keys.count == 3)
        for key in keys {
            #expect(StringCatalog.text(key, .en) != key)
            #expect(StringCatalog.text(key, .ptBR) != key)
            #expect(StringCatalog.text(key, .en) != StringCatalog.text(key, .ptBR))
        }
    }

    @Test("A deal the solver proves winnable is saved, exported, imported without duplicates, and erased")
    func solverDealsRoundTripAndErase() throws {
        let f = stage2SolverFixture("deals")
        let other = stage2SolverFixture("other")
        defer {
            try? FileManager.default.removeItem(at: f.dir)
            try? FileManager.default.removeItem(at: other.dir)
            f.defaults.removePersistentDomain(forName: f.suite)
            other.defaults.removePersistentDomain(forName: other.suite)
        }
        let model = AppModel(storeDirectory: f.dir, defaults: f.defaults)
        model.recordSolvableDeal(gameID: "klondike", dealNumber: 4, routeLength: 120, strategy: .exact)
        model.recordSolvableDeal(gameID: "spider-4", dealNumber: 5519, routeLength: 300, strategy: .automatic)
        #expect(model.solverDealCount == 2)
        let saved = model.solverDealDatabase.records()
        #expect(saved.first { $0.gameID == "spider-4" }?.solverMode == "heuristic")
        #expect(saved.first { $0.gameID == "klondike" }?.solverMode == "exact")

        // Since the sandbox-safe export writes straight into the chosen file, the destination folder
        // must exist, as it always does when the save panel returns a location.
        try FileManager.default.createDirectory(at: other.dir, withIntermediateDirectories: true)
        let export = other.dir.appendingPathComponent("shared.sqlite")
        #expect(model.exportSolverDeals(to: export))

        let receiver = AppModel(storeDirectory: other.dir, defaults: other.defaults)
        receiver.recordSolvableDeal(gameID: "klondike", dealNumber: 4, routeLength: 140, strategy: .exact)
        let summary = try #require(receiver.importSolverDeals(from: export))
        #expect(summary.added == 1)
        #expect(summary.updated == 1)
        #expect(summary.total == 2)
        let repeatSummary = try #require(receiver.importSolverDeals(from: export))
        #expect(repeatSummary == ReconciliationSummary(added: 0, updated: 0, unchanged: 2, total: 2))
        #expect(receiver.solverDealImportSummaryText() != nil)
        // Imported solvable deals join the known solvable list.
        #expect(receiver.knownSolvableDealSet(for: "spider-4").contains(5519))

        let bad = other.dir.appendingPathComponent("bad.sqlite")
        try Data("nope".utf8).write(to: bad)
        #expect(receiver.importSolverDeals(from: bad) == nil)
        #expect(receiver.solverDealMessage != nil)
        #expect(receiver.solverDealCount == 2)

        receiver.eraseLocalData()
        #expect(receiver.solverDealCount == 0)
        #expect(receiver.solverStrategy == .automatic)
        #expect(!FileManager.default.fileExists(atPath: other.dir.appendingPathComponent(SolverDealDatabase.fileName).path))
    }
}
