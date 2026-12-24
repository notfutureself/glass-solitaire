import Foundation
import Testing
@testable import GlassSolitaireEngine

@Test func onlyProvenWinnableDealsEnterAList() {
    var list = SolvableDealList(gameID: "yukon")
    let keptWin = list.record(dealNumber: 2, verdict: .winnable)
    let keptUnknown = list.record(dealNumber: 1, verdict: .undetermined)
    let keptLoss = list.record(dealNumber: 3, verdict: .unwinnable)
    let keptAgain = list.record(dealNumber: 2, verdict: .winnable)
    #expect(keptWin)
    #expect(!keptUnknown)
    #expect(!keptLoss)
    #expect(!keptAgain)
    #expect(list.deals == [2])
    #expect(!list.contains(1))
    #expect(!list.contains(3))
}

@Test func theGeneratorKeepsOnlyWinnableDealsAndResumes() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-solvable-gen-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    let prover: SolvableDealSearch.Prover = { game, _, _ in
        let deal = game.state.dealNumber
        if deal == 2 || deal == 5 {
            return SolverResult.make(verdict: .winnable, stop: .solved, route: [], nodes: 1, seconds: 0)
        }
        if deal == 3 {
            return SolverResult.make(verdict: .unwinnable, stop: .exhausted, route: [], nodes: 1, seconds: 0)
        }
        return SolverResult.make(verdict: .undetermined, stop: .nodeBudget, route: [], nodes: 1, seconds: 0)
    }

    let first = SolvableDealSearch.run(
        gameID: "yukon",
        existing: SolvableDealList(gameID: "yukon"),
        limits: SolvableDealSearch.Limits(targetCount: 1, startDeal: 1),
        prover: prover,
        persist: { list in
            try? SolvableDealStore.save(list, to: directory)
        }
    )
    #expect(first.list.deals == [2])
    #expect(first.list.nextDeal == 3)
    #expect(first.stoppedForCount)

    let saved = SolvableDealStore.load(from: directory, gameID: "yukon")
    #expect(saved.deals == [2])
    #expect(saved.nextDeal == 3)

    let second = SolvableDealSearch.run(
        gameID: "yukon",
        existing: saved,
        limits: SolvableDealSearch.Limits(targetCount: 2, startDeal: 1),
        prover: prover,
        persist: { list in
            try? SolvableDealStore.save(list, to: directory)
        }
    )
    #expect(second.list.deals == [2, 5])
    #expect(second.list.nextDeal == 6)
    #expect(!second.list.contains(3))
    #expect(!second.list.contains(4))
}

@Test func localFindsAreMergedWithTheBundledList() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-solvable-merge-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let bundled = root.appendingPathComponent("SolvableDeals", isDirectory: true)
    let store = root.appendingPathComponent("store", isDirectory: true)
    try FileManager.default.createDirectory(at: bundled, withIntermediateDirectories: true)

    try SolvableDealStore.save(SolvableDealList(gameID: "klondike", deals: [4, 9], nextDeal: 12), to: bundled)
    try SolvableDealStore.saveLocal(
        SolvableDealList(gameID: "klondike", deals: [9, 15], nextDeal: 20),
        storeDirectory: store
    )

    let merged = SolvableDealStore.merged(
        gameID: "klondike",
        storeDirectory: store,
        bundleResources: nil,
        searchStarts: [root],
        includeSourceTree: false
    )
    #expect(merged.deals == [4, 9, 15])
    #expect(merged.nextDeal == 20)
}

@Test func aKnownSolvableDealIsRecognized() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-solvable-known-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let bundled = root.appendingPathComponent("SolvableDeals", isDirectory: true)
    let store = root.appendingPathComponent("store", isDirectory: true)
    try FileManager.default.createDirectory(at: bundled, withIntermediateDirectories: true)
    try SolvableDealStore.save(SolvableDealList(gameID: "freecell", deals: [7], nextDeal: 8), to: bundled)
    try SolvableDealStore.saveLocal(SolvableDealList(gameID: "freecell", deals: [11], nextDeal: 12), storeDirectory: store)

    #expect(SolvableDealStore.isKnownSolvable(
        gameID: "freecell",
        dealNumber: 7,
        storeDirectory: store,
        bundleResources: nil,
        searchStarts: [root],
        includeSourceTree: false
    ))
    #expect(SolvableDealStore.isKnownSolvable(
        gameID: "freecell",
        dealNumber: 11,
        storeDirectory: store,
        bundleResources: nil,
        searchStarts: [root],
        includeSourceTree: false
    ))
    #expect(!SolvableDealStore.isKnownSolvable(
        gameID: "freecell",
        dealNumber: 1,
        storeDirectory: store,
        bundleResources: nil,
        searchStarts: [root],
        includeSourceTree: false
    ))
    #expect(SolvableDealStore.nextDeal(after: 7, in: [7, 11]) == 11)
    #expect(SolvableDealStore.nextDeal(after: 11, in: [7, 11]) == 7)
}
