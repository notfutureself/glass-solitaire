import Foundation
import Testing
@testable import GlassSolitaireEngine

@Suite struct V112ReviewFixTests {
    @Test func updateStringsRenderTheVersionAndNeverLeaveAPlaceholder() {
        for language in [CatalogLanguage.en, CatalogLanguage.ptBR] {
            for key in ["update.upToDate.message", "update.available.title", "update.notice.title"] {
                let rendered = StringCatalog.updateText(key, language, version: "1.1.2")
                #expect(rendered.contains("1.1.2"), "\(key) \(language) -> \(rendered)")
                #expect(!rendered.contains("%@"), "\(key) \(language) -> \(rendered)")
            }
        }
    }

    @Test func findSolvableDealsLabelHasNoEllipsis() {
        #expect(StringCatalog.text("solvable.find", .en) == "Find Solvable Deals")
        #expect(StringCatalog.text("solvable.find", .ptBR) == "Buscar distribuições solucionáveis")
    }

    @Test func sqliteExportIsNonEmptyAndImportsBack() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gs-review-\(UUID().uuidString)", isDirectory: true)
        let sourceDir = root.appendingPathComponent("source", isDirectory: true)
        let destDir = root.appendingPathComponent("dest", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let db = SolverDealDatabase(directory: sourceDir)
        for deal in [4, 12, 5519] {
            _ = try db.record(SolverDealRecord(
                gameID: "klondike",
                dealNumber: deal,
                solverMode: "exact",
                moveCount: 100,
                verified: true,
                discoveredAt: SolverDealDatabase.timestamp(),
                appVersion: "1.1.2"
            ))
        }
        let export = destDir.appendingPathComponent("Glass-Solitaire-Solver-Deals.sqlite")
        // A save panel can leave an empty file at the chosen name before the export writes.
        FileManager.default.createFile(atPath: export.path, contents: Data())
        try db.export(to: export)
        let size = try #require(FileManager.default.attributesOfItem(atPath: export.path)[.size] as? NSNumber)
        #expect(size.intValue > 0)
        let exported = try SolverDealDatabase.readExport(export)
        #expect(exported.count == 3)

        let receiver = SolverDealDatabase(directory: destDir)
        let summary = try receiver.importAndReconcile(from: export)
        #expect(summary.added == 3)
        #expect(summary.total == 3)
        let again = try receiver.importAndReconcile(from: export)
        #expect(again.added == 0)
        #expect(again.unchanged == 3)

        // The receiver's own database may keep WAL siblings. The exported file must not.
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: destDir.path)
        #expect(!leftovers.contains("Glass-Solitaire-Solver-Deals.sqlite-journal"))
        #expect(!leftovers.contains("Glass-Solitaire-Solver-Deals.sqlite-wal"))
        #expect(!leftovers.contains("Glass-Solitaire-Solver-Deals.sqlite-shm"))
    }
}
