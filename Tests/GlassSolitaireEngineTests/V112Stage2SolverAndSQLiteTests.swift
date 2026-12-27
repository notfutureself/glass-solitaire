import Foundation
import Testing
@testable import GlassSolitaireEngine

private let generous = SolverBudget(maxNodes: 400_000, maxSeconds: 20, maxTableEntries: 250_000)

@Test func automaticStrategyPicksHeuristicOnlyForWideGames() {
    #expect(SolverStrategy.automatic.resolved(for: "spider-4") == .heuristic)
    #expect(SolverStrategy.automatic.resolved(for: "klondike") == .exact)
    #expect(SolverStrategy.automatic.resolved(for: "spider-1") == .exact)
    #expect(SolverStrategy.exact.resolved(for: "spider-4") == .exact)
    #expect(SolverStrategy.heuristic.resolved(for: "klondike") == .heuristic)
    #expect(SolverStrategy.allCases == [.automatic, .exact, .heuristic])
}

@Test func heuristicSolverSolvesKnownSolvableDealsAndReplaysTheRoute() throws {
    for (id, deal) in [("tripeaks", 2), ("golf", 35), ("klondike", 4), ("spider-4", 5519)] {
        let game = try #require(GameCatalog.make(id: id, dealNumber: deal))
        let result = WinnabilitySolver.solve(game: game, strategy: .heuristic, budget: generous, control: SolverControl())
        #expect(result.verdict == .winnable, "\(id) deal \(deal): \(result.verdict) \(result.stop)")
        #expect(SolverRoute.wins(result.route, from: game), "\(id) deal \(deal) route does not win")
    }
}

@Test func heuristicSolverNeverCallsAPositionUnwinnable() throws {
    let game = try #require(GameCatalog.make(id: "klondike", dealNumber: 4))
    let tiny = SolverBudget(maxNodes: 3, maxSeconds: 5, maxTableEntries: 1_000)
    let result = WinnabilitySolver.solve(game: game, strategy: .heuristic, budget: tiny, control: SolverControl())
    #expect(result.verdict == .undetermined)
    #expect(result.stop == .nodeBudget)
    let control = SolverControl()
    control.cancel()
    let cancelled = WinnabilitySolver.solve(game: game, strategy: .heuristic, budget: generous, control: control)
    #expect(cancelled.stop == .cancelled)
    #expect(cancelled.verdict == .undetermined)
}

@Test func exactStrategyKeepsTheDepthFirstSolver() throws {
    let game = try #require(GameCatalog.make(id: "tripeaks", dealNumber: 2))
    let exact = WinnabilitySolver.solve(game: game, strategy: .exact, budget: generous, control: SolverControl())
    let plain = WinnabilitySolver.solve(game: game, budget: generous, control: SolverControl())
    #expect(exact.verdict == plain.verdict)
    #expect(exact.verdict == .winnable)
}

@Test func solverStrategyPersistsAndDefaultsToAutomatic() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-strategy-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = GameStore(directory: dir)
    var profile = PlayerProfile()
    #expect(profile.solverStrategy == .automatic)
    profile.solverStrategy = .heuristic
    _ = try store.saveProfile(profile)
    #expect(try store.loadProfile().solverStrategy == .heuristic)
    profile.solverStrategy = .exact
    _ = try store.saveProfile(profile)
    #expect(try store.loadProfile().solverStrategy == .exact)

    // A profile saved before the key existed, and an unknown value, both read as Automatic.
    let url = dir.appendingPathComponent(GameStore.profileFileName)
    var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    json.removeValue(forKey: "solverStrategy")
    try JSONSerialization.data(withJSONObject: json).write(to: url)
    #expect(try store.loadProfile().solverStrategy == .automatic)
    json["solverStrategy"] = "something-else"
    try JSONSerialization.data(withJSONObject: json).write(to: url)
    #expect(try store.loadProfile().solverStrategy == .automatic)
}

private func tempDir() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("gs-sqlite-\(UUID().uuidString)")
}

private func deal(_ game: String, _ number: Int, moves: Int?, verified: Bool = true, mode: String = "exact") -> SolverDealRecord {
    SolverDealRecord(gameID: game, dealNumber: number, solverMode: mode, moveCount: moves, verified: verified,
                     discoveredAt: "2026-12-27T12:00:00Z", appVersion: "1.1.2")
}

@Test func sqliteStoreRecordsExportsAndReconcilesWithoutDuplicates() throws {
    let a = tempDir()
    let b = tempDir()
    defer {
        try? FileManager.default.removeItem(at: a)
        try? FileManager.default.removeItem(at: b)
    }
    let local = SolverDealDatabase(directory: a)
    #expect(local.count() == 0)
    #expect(try local.record(deal("klondike", 4, moves: 120)))
    #expect(try local.record(deal("klondike", 5, moves: 90)))
    #expect(try local.record(deal("spider-4", 5519, moves: nil, mode: "heuristic")))
    // Same record again changes nothing.
    #expect(try local.record(deal("klondike", 4, moves: 120)) == false)
    #expect(local.count() == 3)

    // The destination folder exists, as it does when the save panel returns a location.
    try FileManager.default.createDirectory(at: b, withIntermediateDirectories: true)
    let export = b.appendingPathComponent("shared.sqlite")
    try local.export(to: export)
    #expect(FileManager.default.fileExists(atPath: export.path))
    #expect(!FileManager.default.fileExists(atPath: export.path + "-wal"))
    let exported = try SolverDealDatabase.readExport(export)
    #expect(exported.count == 3)

    let other = SolverDealDatabase(directory: b.appendingPathComponent("other"))
    #expect(try other.record(deal("klondike", 4, moves: 100)))          // shorter: updates
    #expect(try other.record(deal("klondike", 5, moves: 95)))           // longer: unchanged
    #expect(try other.record(deal("spider-4", 5519, moves: 300, mode: "heuristic"))) // fills missing count: updates
    #expect(try other.record(deal("freecell", 1, moves: 80)))           // new: added
    let otherExport = b.appendingPathComponent("other.sqlite")
    try other.export(to: otherExport)

    let summary = try local.importAndReconcile(from: otherExport)
    #expect(summary == ReconciliationSummary(added: 1, updated: 2, unchanged: 1, total: 4))
    let again = try local.importAndReconcile(from: otherExport)
    #expect(again == ReconciliationSummary(added: 0, updated: 0, unchanged: 4, total: 4))
    let records = local.records()
    #expect(Set(records.map { "\($0.gameID)#\($0.dealNumber)" }).count == records.count)
    #expect(records.first { $0.gameID == "klondike" && $0.dealNumber == 4 }?.moveCount == 100)
    #expect(records.first { $0.gameID == "klondike" && $0.dealNumber == 5 }?.moveCount == 90)
    #expect(local.lastImportSummary() == again)

    // Reopen from disk.
    local.close()
    #expect(SolverDealDatabase(directory: a).count() == 4)
}

@Test func sqliteImportRejectsInvalidFilesWithClearErrors() throws {
    let dir = tempDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    let local = SolverDealDatabase(directory: dir)
    try local.record(deal("klondike", 4, moves: 10))

    let text = dir.appendingPathComponent("notes.sqlite")
    try Data("not a database".utf8).write(to: text)
    #expect(throws: SolverDealStoreError.notADatabase) { try local.importAndReconcile(from: text) }

    let missing = dir.appendingPathComponent("missing.sqlite")
    #expect(throws: SolverDealStoreError.notADatabase) { try local.importAndReconcile(from: missing) }

    let corrupt = dir.appendingPathComponent("corrupt.sqlite")
    var bytes = Array("SQLite format 3\0".utf8) + [UInt8](repeating: 0x5a, count: 400)
    bytes[16] = 0xff
    try Data(bytes).write(to: corrupt)
    #expect(throws: SolverDealStoreError.self) { try local.importAndReconcile(from: corrupt) }

    let foreign = SolverDealDatabase(directory: dir.appendingPathComponent("foreign"))
    try foreign.record(deal("golf", 35, moves: 20))
    // Strip the format marker so it is a SQLite database but not a solver-deal export.
    foreign.close()
    let stripped = dir.appendingPathComponent("foreign.sqlite")
    // Export a standalone copy: the live database keeps recent rows in its WAL file,
    // so copying the main file alone can yield an empty database.
    try foreign.export(to: stripped)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
    process.arguments = [stripped.path, "DELETE FROM meta WHERE key = 'format'"]
    try process.run()
    process.waitUntilExit()
    #expect(throws: SolverDealStoreError.notSolverDeals) { try local.importAndReconcile(from: stripped) }
    #expect(local.count() == 1)
}

@Test func eraseLocalDataRemovesTheSolverDealDatabase() throws {
    let dir = tempDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = GameStore(directory: dir)
    let database = SolverDealDatabase(directory: dir)
    try database.record(deal("klondike", 4, moves: 10))
    #expect(database.count() == 1)
    database.close()
    try store.eraseAllLocalData()
    for name in SolverDealDatabase.sidecarNames() {
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path), "\(name) stayed")
    }
    #expect(SolverDealDatabase(directory: dir).count() == 0)
}

@Test func solverStrategyAndSolverDealStringsHaveEnglishAndPortuguese() {
    let keys = [
        "solver.strategy", "solver.strategy.automatic", "solver.strategy.exact", "solver.strategy.heuristic",
        "solver.strategy.note.automatic", "solver.strategy.note.exact", "solver.strategy.note.heuristic",
        "settings.data.solverDeals.section", "settings.data.solverDeals.caption", "settings.data.solverDeals.saved",
        "settings.data.solverDeals.export", "settings.data.solverDeals.import", "settings.data.solverDeals.lastImport",
        "settings.data.solverDeals.exportFailed", "settings.data.solverDeals.invalid",
        "settings.data.solverDeals.notSolverDeals", "settings.data.solverDeals.newerSchema",
        "about.algo.heuristic.heading", "about.algo.heuristic.p1", "about.algo.future"
    ]
    let en = StringCatalog.table(.en)
    let pt = StringCatalog.table(.ptBR)
    for key in keys {
        let english = en[key] ?? ""
        let portuguese = pt[key] ?? ""
        #expect(!english.isEmpty, "missing en \(key)")
        #expect(!portuguese.isEmpty, "missing pt \(key)")
    }
    #expect(en["solver.strategy.heuristic"] != pt["solver.strategy.heuristic"])
    #expect(pt["settings.data.solverDeals.import"]?.contains("reconciliar") == true)
    #expect(en["about.algo.heuristic.p1"]?.contains("not in the app") == false)
}
