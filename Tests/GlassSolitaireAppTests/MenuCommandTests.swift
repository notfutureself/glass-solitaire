import Foundation
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@Test func menuShortcutsMatchTheMacList() {
    let expected: [MenuAction: String] = [
        .newDeal: "cmd-n",
        .newDealImmediate: "ctrl-cmd-n",
        .newSolvableDeal: "opt-cmd-n",
        .previousDeal: "opt-cmd-[",
        .nextDeal: "opt-cmd-]",
        .checkDeal: "opt-cmd-c",
        .restartDeal: "cmd-r",
        .surprise: "shift-cmd-n",
        .back: "cmd-[",
        .undo: "cmd-z",
        .redo: "shift-cmd-z",
        .hint: "h",
        .autoComplete: "shift-cmd-a",
        .dealStock: "space",
        .rules: "opt-cmd-r",
        .find: "cmd-f",
        .showGame: "shift-cmd-0",
        .toggleSidebar: "ctrl-cmd-s",
        .gamesPage: "cmd-1",
        .currentPage: "cmd-2",
        .settings: "cmd-,",
        .stopSolver: "cmd-.",
        .toggleFPSHUD: "opt-cmd-f",
    ]
    let bare: [MenuAction] = [.statistics, .dealNumber, .favorites, .toggleFavorite]
    for action in MenuAction.allCases {
        let signature = MenuCatalog.shortcut(for: action)?.signature
        if bare.contains(action) {
            #expect(signature == nil, "\(action) should have no shortcut")
        } else {
            #expect(signature == expected[action], "\(action) is \(signature ?? "none")")
        }
    }
    var seen: [String: MenuAction] = [:]
    for action in MenuAction.allCases {
        guard let signature = MenuCatalog.shortcut(for: action)?.signature else { continue }
        #expect(seen[signature] == nil, "\(signature) is shared by \(String(describing: seen[signature])) and \(action)")
        seen[signature] = action
    }
    #expect(GameMenuSections.all.flatMap(\.games).count == GameCatalog.allMetadata.count)
}

@MainActor
@Test func aNewGameOrDealOpensTheCurrentPage() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-page-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    #expect(model.sidebarPage == SidebarPage.games)

    model.newDeal()
    #expect(model.sidebarPage == SidebarPage.current)
    model.showSidebarPage(.games)
    model.restartDeal()
    #expect(model.sidebarPage == SidebarPage.current)

    model.showSidebarPage(.games)
    model.dealField = "4"
    model.commitDealField()
    #expect(model.sidebarPage == SidebarPage.current)
    #expect(model.game.state.dealNumber == 4)

    model.showSidebarPage(.games)
    model.selectGame("freecell")
    #expect(model.sidebarPage == SidebarPage.current)
    #expect(model.game.metadata.id == "freecell")

    model.showSidebarPage(.games)
    model.returnToPreviousGame()
    #expect(model.sidebarPage == SidebarPage.current)
    #expect(model.game.metadata.id != "freecell")

    model.showSidebarPage(.games)
    model.undo()
    #expect(model.sidebarPage == SidebarPage.games)

    model.surpriseMe()
    #expect(model.sidebarPage == SidebarPage.current)

    model.focusGameSearch()
    #expect(model.sidebarPage == SidebarPage.games)
    #expect(model.columnVisibility == .all)
    #expect(model.searchFocusID == 1)

    model.columnVisibility = .detailOnly
    model.openSettings()
    #expect(model.sidebarPage == SidebarPage.games)
    #expect(model.columnVisibility == .all)

    model.columnVisibility = .detailOnly
    model.focusDealNumber()
    #expect(model.sidebarPage == SidebarPage.current)
    #expect(model.dealFocusID == 1)
    #expect(model.sidebarIsHidden == false)

    model.toggleSidebar()
    #expect(model.sidebarIsHidden)
    #expect(model.sidebarToggleTitle() == model.text("sidebar.show"))
    model.toggleSidebar()
    #expect(model.sidebarToggleTitle() == model.text("sidebar.hide"))
}

@MainActor
@Test func steppingTheDealLoadsTheNeighborAndStopsAtZero() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-deal-step-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    #expect(model.game.state.dealNumber == 1)
    #expect(model.canStepToPreviousDeal)
    #expect(model.canStepToNextDeal)
    #expect(StringCatalog.text("deal.previous", .en) == "Previous Deal")
    #expect(StringCatalog.text("deal.next", .en) == "Next Deal")
    #expect(StringCatalog.text("deal.previous", .ptBR) == "Distribuição anterior")
    #expect(StringCatalog.text("deal.next", .ptBR) == "Próxima distribuição")

    model.dealField = "4"
    model.commitDealField()
    let dealFour = model.game.state.seed
    let fourCards = model.game.state.piles.flatMap(\.cards).map(\.id)

    model.dealField = "3"
    model.commitDealField()
    #expect(model.game.state.dealNumber == 3)
    model.showSidebarPage(.games)
    model.stepDeal(by: 1)
    #expect(model.sidebarPage == SidebarPage.current)
    #expect(model.game.state.dealNumber == 4)
    #expect(model.dealField == "4")
    #expect(model.game.state.seed == dealFour)
    #expect(model.game.state.piles.flatMap(\.cards).map(\.id) == fourCards)

    model.stepDeal(by: -1)
    #expect(model.game.state.dealNumber == 3)
    #expect(model.dealField == "3")

    model.dealField = "0"
    model.commitDealField()
    #expect(model.game.state.dealNumber == AppModel.minimumDealNumber)
    #expect(model.canStepToPreviousDeal == false)
    #expect(model.canStepToNextDeal)
    let floorSeed = model.game.state.seed
    model.stepDeal(by: -1)
    #expect(model.game.state.dealNumber == 0)
    #expect(model.game.state.seed == floorSeed)
    #expect(model.dealField == "0")

    model.isReplaying = true
    #expect(model.canStepToNextDeal == false)
    #expect(model.canStepToPreviousDeal == false)
    model.stepDeal(by: 1)
    #expect(model.game.state.dealNumber == 0)
    model.isReplaying = false
    model.stepDeal(by: 1)
    #expect(model.game.state.dealNumber == 1)
    #expect(model.dealField == "1")
}

