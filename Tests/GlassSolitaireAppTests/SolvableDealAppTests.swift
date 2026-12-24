import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Test func aKnownSolvableDealIsRecognizedInTheApp() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solvable-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try SolvableDealStore.saveLocal(
        SolvableDealList(gameID: "klondike", deals: [8], nextDeal: 9),
        storeDirectory: directory
    )
    let model = AppModel(storeDirectory: directory)
    model.selectGame("klondike")
    model.dealField = "8"
    model.commitDealField()
    #expect(model.game.state.dealNumber == 8)
    #expect(model.currentDealStartedSolvable)
    #expect(model.solvableStartedText() == model.text("solvable.started"))
    #expect(model.solvableDealsAvailable)

    model.dealField = "3"
    model.commitDealField()
    #expect(model.game.state.dealNumber == 3)
    #expect(!model.currentDealStartedSolvable)
}

@MainActor
@Test func aSolvableDealControlLoadsTheNextKnownDeal() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-solvable-next-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try SolvableDealStore.saveLocal(
        SolvableDealList(gameID: "yukon", deals: [2, 6], nextDeal: 7),
        storeDirectory: directory
    )
    let model = AppModel(storeDirectory: directory)
    model.selectGame("yukon")
    #expect(model.solvableDealsAvailable)
    model.newSolvableDeal()
    #expect(model.currentDealStartedSolvable)
    let first = model.game.state.dealNumber
    if model.mergedSolvableDeals.count > 1 {
        model.newSolvableDeal()
        #expect(model.game.state.dealNumber != first)
        #expect(model.currentDealStartedSolvable)
    }
}
