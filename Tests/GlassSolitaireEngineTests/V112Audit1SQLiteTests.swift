import Foundation
import Testing
@testable import GlassSolitaireEngine

/// Pre-release audit 1 for v1.1.2: solver-deal database gaps.
/// Exporting an empty database (the case that failed in the sandbox review), the sandbox-safe
/// temporary copies, and the reconciliation rule that a verified deal beats an unverified one.
@Suite struct V112Audit1SQLiteTests {
    static func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-audit1-sqlite-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func deal(_ game: String, _ number: Int, moves: Int?, verified: Bool) -> SolverDealRecord {
        SolverDealRecord(gameID: game, dealNumber: number, solverMode: "exact", moveCount: moves, verified: verified,
                         discoveredAt: "2026-12-27T12:00:00Z", appVersion: "1.1.2")
    }

    @Test func exportingAnEmptyDatabaseWritesAValidNonEmptyFile() throws {
        let dir = try Self.tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let db = SolverDealDatabase(directory: dir.appendingPathComponent("store"))
        #expect(db.count() == 0)
        let export = dir.appendingPathComponent("Glass-Solitaire-Solver-Deals.sqlite")
        // The save panel can leave an empty placeholder at the chosen name.
        FileManager.default.createFile(atPath: export.path, contents: Data())
        try db.export(to: export)
        let data = try Data(contentsOf: export)
        #expect(data.count > 0)
        #expect(data.prefix(15).elementsEqual(Array("SQLite format 3".utf8)))
        #expect(try SolverDealDatabase.readExport(export).isEmpty)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        for suffix in ["-journal", "-wal", "-shm"] {
            #expect(!leftovers.contains("Glass-Solitaire-Solver-Deals.sqlite" + suffix))
        }

        let receiver = SolverDealDatabase(directory: dir.appendingPathComponent("receiver"))
        let summary = try receiver.importAndReconcile(from: export)
        #expect(summary == ReconciliationSummary(added: 0, updated: 0, unchanged: 0, total: 0))
    }

    @Test func importReadsATemporaryCopyAndCleansItUp() throws {
        let dir = try Self.tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = SolverDealDatabase(directory: dir.appendingPathComponent("source"))
        try source.record(Self.deal("klondike", 4, moves: 120, verified: true))
        let export = dir.appendingPathComponent("shared.sqlite")
        try source.export(to: export)
        let records = try SolverDealDatabase.readExportCopyingIntoTemporaryDirectory(export)
        #expect(records.count == 1)
        let siblings = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        for suffix in ["-journal", "-wal", "-shm"] {
            #expect(!siblings.contains("shared.sqlite" + suffix), "import created shared.sqlite\(suffix) beside the chosen file")
        }
    }

    @Test func verifiedDealBeatsUnverifiedEvenWithMoreMoves() throws {
        #expect(SolverDealDatabase.isBetter(Self.deal("klondike", 4, moves: 200, verified: true), than: Self.deal("klondike", 4, moves: 90, verified: false)))
        #expect(!SolverDealDatabase.isBetter(Self.deal("klondike", 4, moves: 50, verified: false), than: Self.deal("klondike", 4, moves: 90, verified: true)))

        let dir = try Self.tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let local = SolverDealDatabase(directory: dir.appendingPathComponent("local"))
        try local.record(Self.deal("klondike", 4, moves: 90, verified: false))
        try local.record(Self.deal("golf", 35, moves: 40, verified: true))
        let incoming = SolverDealDatabase(directory: dir.appendingPathComponent("incoming"))
        try incoming.record(Self.deal("klondike", 4, moves: 200, verified: true))
        try incoming.record(Self.deal("golf", 35, moves: 10, verified: false))
        let export = dir.appendingPathComponent("incoming.sqlite")
        try incoming.export(to: export)
        let summary = try local.importAndReconcile(from: export)
        #expect(summary.updated == 1)
        #expect(summary.unchanged == 1)
        let records = local.records()
        let klondike = try #require(records.first { $0.gameID == "klondike" && $0.dealNumber == 4 })
        #expect(klondike.verified && klondike.moveCount == 200)
        let golf = try #require(records.first { $0.gameID == "golf" && $0.dealNumber == 35 })
        #expect(golf.verified && golf.moveCount == 40)
    }

    @Test func importRefusesAnOversizedFileBeforeReadingIt() throws {
        let dir = try Self.tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = SolverDealDatabase(directory: dir.appendingPathComponent("source"))
        try source.record(Self.deal("klondike", 4, moves: 120, verified: true))
        let export = dir.appendingPathComponent("shared.sqlite")
        try source.export(to: export)
        // A normal export still imports.
        #expect(try SolverDealDatabase.readExportCopyingIntoTemporaryDirectory(export).count == 1)
        // Pad a copy past the import limit: it is refused as unreadable.
        let big = dir.appendingPathComponent("big.sqlite")
        var data = try Data(contentsOf: export)
        data.append(Data(count: SolverDealDatabase.maxImportBytes + 1 - data.count))
        try data.write(to: big)
        #expect(throws: SolverDealStoreError.notADatabase) {
            try SolverDealDatabase.readExportCopyingIntoTemporaryDirectory(big)
        }
        // A folder is not a database either.
        #expect(throws: SolverDealStoreError.notADatabase) {
            try SolverDealDatabase.readExportCopyingIntoTemporaryDirectory(dir)
        }
    }
}

