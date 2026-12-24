import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite(.serialized)
struct DealConfirmationTests {

    private func makeModel(name: String) -> (AppModel, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-confirm-\(name)-\(UUID().uuidString)", isDirectory: true)
        let model = AppModel(storeDirectory: dir)
        return (model, dir)
    }

    /// Makes a valid first move on Klondike deal 1 (deal from stock) so moveCount > 0.
    private func makeOneMove(_ model: AppModel) {
        model.selectGame("klondike")
        model.dealField = "1"
        model.commitDealField()
        #expect(model.game.state.moveCount == 0)
        model.dealStock()
        #expect(model.game.state.moveCount > 0)
    }

    @Test func zeroMoveDealDoesNotPrompt() {
        let (model, dir) = makeModel(name: "zero")
        defer { try? FileManager.default.removeItem(at: dir) }

        #expect(!model.shouldConfirmDealReplacement)
        let startDeal = model.game.state.dealNumber
        model.requestNewDeal()
        #expect(!model.confirmDealAction)
        #expect(model.pendingDealConfirmation == nil)
        #expect(model.game.state.dealNumber == startDeal + 1)
    }

    @Test func inProgressDealPromptsAndCancelPreservesState() {
        let (model, dir) = makeModel(name: "cancel")
        defer { try? FileManager.default.removeItem(at: dir) }

        makeOneMove(model)
        let dealBefore = model.game.state.dealNumber
        let movesBefore = model.game.state.moveCount
        let gameBefore = model.game.metadata.id

        // 1. New Deal
        model.requestNewDeal()
        #expect(model.confirmDealAction)
        #expect(model.pendingDealConfirmation == .newDeal)
        #expect(model.game.state.dealNumber == dealBefore)
        #expect(model.game.state.moveCount == movesBefore)
        model.cancelPendingDealAction()
        #expect(!model.confirmDealAction)
        #expect(model.pendingDealConfirmation == nil)
        #expect(model.game.state.dealNumber == dealBefore)

        // 2. New Solvable Deal
        if model.solvableDealsAvailable {
            model.requestNewSolvableDeal()
            #expect(model.confirmDealAction)
            #expect(model.pendingDealConfirmation == .newSolvableDeal)
            #expect(model.game.state.dealNumber == dealBefore)
            model.cancelPendingDealAction()
            #expect(!model.confirmDealAction)
        }

        // 3. Restart Deal
        model.requestRestartDeal()
        #expect(model.confirmDealAction)
        #expect(model.pendingDealConfirmation == .restartDeal)
        #expect(model.game.state.moveCount == movesBefore)
        model.cancelPendingDealAction()
        #expect(!model.confirmDealAction)
        #expect(model.game.state.moveCount == movesBefore)

        // 4. Random Game
        model.requestSurpriseMe()
        #expect(model.confirmDealAction)
        #expect(model.pendingDealConfirmation == .randomGame)
        #expect(model.game.metadata.id == gameBefore)
        model.cancelPendingDealAction()
        #expect(!model.confirmDealAction)
        #expect(model.game.metadata.id == gameBefore)
    }

    @Test func confirmingPendingActionsExecutesEachAction() {
        let (model, dir) = makeModel(name: "confirm")
        defer { try? FileManager.default.removeItem(at: dir) }

        // Confirm New Deal
        makeOneMove(model)
        let deal1 = model.game.state.dealNumber
        model.requestNewDeal()
        #expect(model.confirmDealAction)
        model.confirmPendingDealAction()
        #expect(!model.confirmDealAction)
        #expect(model.pendingDealConfirmation == nil)
        #expect(model.game.state.dealNumber == deal1 + 1)
        #expect(model.game.state.moveCount == 0)

        // Confirm Restart Deal
        makeOneMove(model)
        let deal2 = model.game.state.dealNumber
        model.requestRestartDeal()
        #expect(model.confirmDealAction)
        model.confirmPendingDealAction()
        #expect(!model.confirmDealAction)
        #expect(model.game.state.dealNumber == deal2)
        #expect(model.game.state.moveCount == 0)

        // Confirm New Solvable Deal
        if model.solvableDealsAvailable {
            makeOneMove(model)
            let deal3 = model.game.state.dealNumber
            model.requestNewSolvableDeal()
            #expect(model.confirmDealAction)
            model.confirmPendingDealAction()
            #expect(!model.confirmDealAction)
            #expect(model.game.state.dealNumber != deal3 || model.game.state.moveCount == 0)
        }

        // Confirm Random Game
        makeOneMove(model)
        let gameBefore = model.game.metadata.id
        model.requestSurpriseMe()
        #expect(model.confirmDealAction)
        model.confirmPendingDealAction()
        #expect(!model.confirmDealAction)
        #expect(model.game.metadata.id != gameBefore)
    }

    @Test func bypassShortcutSkipsConfirmationWhenInProgress() {
        let (model, dir) = makeModel(name: "bypass")
        defer { try? FileManager.default.removeItem(at: dir) }

        makeOneMove(model)
        let dealBefore = model.game.state.dealNumber
        model.newDeal()
        #expect(!model.confirmDealAction)
        #expect(model.pendingDealConfirmation == nil)
        #expect(model.game.state.dealNumber == dealBefore + 1)
        #expect(model.game.state.moveCount == 0)

        #expect(MenuCatalog.shortcut(for: .newDealImmediate)?.signature == "ctrl-cmd-n")
    }

    @Test func localizedConfirmationStringsExistInEnglishAndPortuguese() {
        let keys = [
            "menu.newDealImmediate",
            "deal.confirm.newDeal.title",
            "deal.confirm.newSolvableDeal.title",
            "deal.confirm.restartDeal.title",
            "deal.confirm.randomGame.title",
            "deal.confirm.message",
            "deal.confirm.newDeal.confirm",
            "deal.confirm.newSolvableDeal.confirm",
            "deal.confirm.restartDeal.confirm",
            "deal.confirm.randomGame.confirm",
            "deal.confirm.cancel",
        ]
        for key in keys {
            let en = StringCatalog.text(key, .en)
            let pt = StringCatalog.text(key, .ptBR)
            #expect(en != key && !en.isEmpty, "Missing EN for \(key)")
            #expect(pt != key && !pt.isEmpty, "Missing pt-BR for \(key)")
        }
        #expect(StringCatalog.text("deal.confirm.message", .en).contains("⌃⌘N"))
        #expect(StringCatalog.text("deal.confirm.message", .ptBR).contains("⌃⌘N"))
    }
}

