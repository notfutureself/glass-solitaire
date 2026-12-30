import Foundation
import AppKit
import UniformTypeIdentifiers
import GlassSolitaireEngine

extension AppModel {
    static var solverDealAppVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? WhatsNewRelease.currentID
    }

    /// Records a deal the solver just proved winnable, with the search that actually ran.
    func recordSolvedDeal(routeLength: Int, strategy: SolverStrategy) {
        let id = game.metadata.id
        let deal = game.state.dealNumber
        recordSolvableDeal(gameID: id, dealNumber: deal, routeLength: routeLength, strategy: strategy)
    }

    func recordSolvableDeal(gameID: String, dealNumber: Int, routeLength: Int?, strategy: SolverStrategy) {
        let resolved = strategy.resolved(for: gameID)
        let record = SolverDealRecord(
            gameID: gameID,
            dealNumber: dealNumber,
            solverMode: resolved == .heuristic ? "heuristic" : "exact",
            moveCount: routeLength,
            verified: true,
            discoveredAt: SolverDealDatabase.timestamp(),
            appVersion: Self.solverDealAppVersion
        )
        let database = solverDealDatabase
        do {
            try database.record(record)
        } catch {
            return
        }
        solverDealCount = database.count()
    }

    /// Copies deals already found by earlier searches into the database, without replacing records.
    func seedSolverDealDatabase() {
        let database = solverDealDatabase
        let version = Self.solverDealAppVersion
        let stamp = SolverDealDatabase.timestamp()
        for id in SolvableDealGames.ids {
            let local = localSolvableDeals[id] ?? SolvableDealStore.loadLocal(gameID: id, storeDirectory: store.directory)
            for deal in local.deals {
                _ = try? database.record(SolverDealRecord(
                    gameID: id,
                    dealNumber: deal,
                    solverMode: "exact",
                    moveCount: nil,
                    verified: true,
                    discoveredAt: stamp,
                    appVersion: version
                ))
            }
        }
        refreshSolverDealSummary()
    }

    func refreshSolverDealSummary() {
        solverDealCount = solverDealDatabase.count()
        if lastSolverDealImport == nil {
            lastSolverDealImport = solverDealDatabase.lastImportSummary()
        }
    }

    func solverDealCountText() -> String {
        StringCatalog.format("settings.data.solverDeals.count", catalogLanguage, solverDealCount)
    }

    func solverDealImportSummaryText() -> String? {
        guard let summary = lastSolverDealImport else { return nil }
        return StringCatalog.format(
            "settings.data.solverDeals.lastImport",
            catalogLanguage,
            summary.added,
            summary.updated,
            summary.unchanged,
            summary.total
        )
    }

    @discardableResult
    func exportSolverDeals(to url: URL) -> Bool {
        do {
            try solverDealDatabase.export(to: url)
            solverDealMessage = nil
            return true
        } catch {
            solverDealMessage = text("settings.data.solverDeals.exportFailed")
            return false
        }
    }

    @discardableResult
    func importSolverDeals(from url: URL) -> ReconciliationSummary? {
        do {
            let summary = try solverDealDatabase.importAndReconcile(from: url)
            adoptImportedSolverDeals()
            lastSolverDealImport = summary
            solverDealCount = summary.total
            solverDealMessage = nil
            return summary
        } catch let error as SolverDealStoreError {
            switch error {
            case .unsupportedSchema:
                solverDealMessage = text("settings.data.solverDeals.newerSchema")
            case .notSolverDeals:
                solverDealMessage = text("settings.data.solverDeals.notSolverDeals")
            case .notADatabase, .cannotWrite:
                solverDealMessage = text("settings.data.solverDeals.invalid")
            }
            return nil
        } catch {
            solverDealMessage = text("settings.data.solverDeals.invalid")
            return nil
        }
    }

    /// Imported verified deals join this Mac's solvable-deal lists, so New Solvable Deal can use them.
    private func adoptImportedSolverDeals() {
        var changed = false
        for record in solverDealDatabase.records() where record.verified {
            guard SolvableDealGames.includes(record.gameID) else { continue }
            var local = localSolvableDeals[record.gameID]
                ?? SolvableDealStore.loadLocal(gameID: record.gameID, storeDirectory: store.directory)
            if local.contains(record.dealNumber) { continue }
            local.deals = SolvableDealList.normalized(local.deals + [record.dealNumber])
            localSolvableDeals[record.gameID] = local
            try? SolvableDealStore.saveLocal(local, storeDirectory: store.directory)
            changed = true
        }
        if changed {
            invalidateSolvableDealCache()
        }
    }

    func presentSolverDealExportPanel() {
        let panel = NSSavePanel()
        if let type = UTType(filenameExtension: "sqlite") {
            panel.allowedContentTypes = [type]
        }
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = "Glass-Solitaire-Solver-Deals.sqlite"
        panel.title = text("settings.data.solverDeals.export")
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            self.exportSolverDeals(to: url)
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(panel.runModal())
        }
    }

    func presentSolverDealImportPanel() {
        let panel = NSOpenPanel()
        if let type = UTType(filenameExtension: "sqlite") {
            panel.allowedContentTypes = [type]
        }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.title = text("settings.data.solverDeals.import")
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            self.importSolverDeals(from: url)
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(panel.runModal())
        }
    }
}
