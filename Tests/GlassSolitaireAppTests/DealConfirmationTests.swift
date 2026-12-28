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
            "deal.confirm.newDeal.message",
            "deal.confirm.newSolvableDeal.message",
            "deal.confirm.restartDeal.message",
            "deal.confirm.randomGame.message",
            "deal.confirm.dealNumber.title",
            "deal.confirm.dealNumber.message",
            "deal.confirm.dealNumber.confirm",
            "deal.confirm.returnToPrevious.title",
            "deal.confirm.returnToPrevious.message",
            "deal.confirm.returnToPrevious.confirm",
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
        #expect(StringCatalog.text("deal.confirm.newDeal.message", .en).contains("⌃⌘N"))
        #expect(StringCatalog.text("deal.confirm.newDeal.message", .ptBR).contains("⌃⌘N"))
    }

    /// Opens each confirmation on an in-progress Klondike deal and returns its title and message.
    private func confirmation(for request: (AppModel) -> Void, language: AppLanguage, name: String) -> (String, String, AppModel, URL) {
        let (model, dir) = makeModel(name: name)
        makeOneMove(model)
        model.setLanguage(language)
        request(model)
        #expect(model.confirmDealAction)
        return (model.dealConfirmationTitle, model.dealConfirmationMessage, model, dir)
    }

    @Test func eachDealReplacementHasItsOwnAccurateMessage() {
        for language in [AppLanguage.en, .ptBR] {
            let suffix = "\(language)"
            let (newTitle, newMessage, m1, d1) = confirmation(for: { $0.requestNewDeal() }, language: language, name: "msg-new-\(suffix)")
            defer { try? FileManager.default.removeItem(at: d1) }
            let (_, restartMessage, m2, d2) = confirmation(for: { $0.requestRestartDeal() }, language: language, name: "msg-restart-\(suffix)")
            defer { try? FileManager.default.removeItem(at: d2) }
            let (_, solvableMessage, m3, d3) = confirmation(for: { $0.requestNewSolvableDeal() }, language: language, name: "msg-solvable-\(suffix)")
            defer { try? FileManager.default.removeItem(at: d3) }
            let (_, randomMessage, m4, d4) = confirmation(for: { $0.requestSurpriseMe() }, language: language, name: "msg-random-\(suffix)")
            defer { try? FileManager.default.removeItem(at: d4) }
            let (numberTitle, numberMessage, m5, d5) = confirmation(for: { $0.stepDeal(by: 1) }, language: language, name: "msg-number-\(suffix)")
            defer { try? FileManager.default.removeItem(at: d5) }

            // Only New Deal mentions ⌃⌘N, the one shortcut that skips the confirmation.
            #expect(newMessage.contains("⌃⌘N"))
            for other in [restartMessage, solvableMessage, randomMessage, numberMessage] {
                #expect(!other.contains("⌃⌘N"), "\(language): \(other)")
                #expect(!other.contains("⌘"), "\(language): \(other)")
                #expect(other != newMessage)
            }
            let all = [newMessage, restartMessage, solvableMessage, randomMessage, numberMessage]
            #expect(Set(all).count == all.count, "\(language): messages repeat: \(all)")
            #expect(m1.pendingDealConfirmation == .newDeal)
            #expect(m2.pendingDealConfirmation == .restartDeal)
            #expect(m3.pendingDealConfirmation == .newSolvableDeal)
            #expect(m4.pendingDealConfirmation == .randomGame)
            #expect(m5.pendingDealConfirmation == .dealNumber(2))
            #expect(!newTitle.isEmpty && numberTitle.contains("2"))
            if language == .en {
                #expect(restartMessage.contains("from the beginning"))
            } else {
                #expect(restartMessage.contains("desde o início"))
            }
        }
        // Restart Deal (⌘R) and the other actions still ask, so none of them is a "without asking" shortcut.
        #expect(MenuCatalog.shortcut(for: .restartDeal)?.signature == "cmd-r")
        #expect(MenuCatalog.shortcut(for: .newDealImmediate)?.signature == "ctrl-cmd-n")
    }

    @Test func dealNumberConfirmationLoadsTheNumberOrRestoresTheField() {
        let (model, dir) = makeModel(name: "number-confirm")
        defer { try? FileManager.default.removeItem(at: dir) }
        makeOneMove(model)
        model.dealField = "7"
        model.commitDealField()
        #expect(model.confirmDealAction)
        #expect(model.game.state.dealNumber == 1)
        model.cancelPendingDealAction()
        #expect(!model.confirmDealAction)
        #expect(model.dealField == "1")
        #expect(model.game.state.dealNumber == 1)
        #expect(model.game.state.moveCount > 0)

        model.stepDeal(by: 1)
        #expect(model.confirmDealAction)
        model.confirmPendingDealAction()
        #expect(!model.confirmDealAction)
        #expect(model.game.state.dealNumber == 2)
        #expect(model.game.state.moveCount == 0)
    }

    @Test func dealNumberDoesNotPromptWithoutProgress() {
        let (model, dir) = makeModel(name: "number-zero")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        model.stepDeal(by: 1)
        #expect(!model.confirmDealAction)
    }

    @Test func switchingGamesMidGameParksTheCurrentDealForBack() {
        let (model, dir) = makeModel(name: "switch")
        defer { try? FileManager.default.removeItem(at: dir) }
        makeOneMove(model)
        let moves = model.game.state.moveCount
        model.selectGame("spider-1")
        // Switching does not ask, because the Klondike deal is parked, not discarded.
        #expect(!model.confirmDealAction)
        #expect(model.game.metadata.id == "spider-1")
        #expect(model.canReturnToPreviousGame)
        #expect(model.parkedSession?.gameID == "klondike")
        #expect(model.parkedSession?.state.moveCount == moves)

        // Going back with no progress in FreeCell restores Klondike with its moves, without asking.
        model.returnToPreviousGame()
        #expect(!model.confirmDealAction)
        #expect(model.game.metadata.id == "klondike")
        #expect(model.game.state.dealNumber == 1)
        #expect(model.game.state.moveCount == moves)
    }

    @Test func goingBackMidGameAsksBeforeEndingTheCurrentDeal() {
        let (model, dir) = makeModel(name: "back")
        defer { try? FileManager.default.removeItem(at: dir) }
        makeOneMove(model)
        let moves = model.game.state.moveCount
        model.selectGame("spider-1")
        model.dealStock()
        #expect(model.game.state.moveCount > 0)
        let spiderMoves = model.game.state.moveCount

        model.setLanguage(.en)
        model.returnToPreviousGame()
        #expect(model.confirmDealAction)
        #expect(model.pendingDealConfirmation == .returnToPrevious)
        #expect(model.dealConfirmationTitle.hasPrefix("Back to "))
        #expect(model.game.metadata.id == "spider-1")
        model.cancelPendingDealAction()
        #expect(model.game.metadata.id == "spider-1")
        #expect(model.game.state.moveCount == spiderMoves)

        // Picking the parked game in the list is the same Back action.
        model.selectGame("klondike")
        #expect(model.confirmDealAction)
        #expect(model.pendingDealConfirmation == .returnToPrevious)
        model.setLanguage(.ptBR)
        #expect(model.dealConfirmationTitle.hasPrefix("Voltar para "))
        model.confirmPendingDealAction()
        #expect(!model.confirmDealAction)
        #expect(model.game.metadata.id == "klondike")
        #expect(model.game.state.moveCount == moves)
    }
}

