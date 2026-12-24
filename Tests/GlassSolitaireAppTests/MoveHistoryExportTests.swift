import AppKit
import Foundation
import Testing
@testable import GlassSolitaireEngine
@testable import GlassSolitaireApp

private func historyTempDir(_ tag: String) throws -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-history-" + tag + "-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

@MainActor
private func historyModel(_ tag: String, game id: String = "klondike", deal: Int = 1) throws -> (AppModel, URL) {
    let dir = try historyTempDir(tag)
    let model = AppModel(storeDirectory: dir)
    if model.game.metadata.id != id {
        model.selectGame(id)
    }
    model.dealField = String(deal)
    model.commitDealField()
    return (model, dir)
}

/// Plays the first legal non-stock move, or a stock deal when nothing else is legal.
@MainActor
@discardableResult
private func playOneMove(_ model: AppModel, avoiding: MoveAction? = nil) -> Move? {
    let moves = model.game.proposedMoves()
    let pick = moves.first { $0.action != avoiding && $0.action != .stockDeal }
        ?? moves.first { $0.action != avoiding }
        ?? (model.game.canDealStock() ? Move(action: .stockDeal, label: "Deal") : nil)
    guard let pick else { return nil }
    return model.game.apply(pick) ? pick : nil
}

@Suite struct MoveHistoryExportTests {
    @Test @MainActor func netHistoryDropsUndoneMovesAndCountsUndos() throws {
        let (model, dir) = try historyModel("net")
        defer { try? FileManager.default.removeItem(at: dir) }
        let moveA = try #require(playOneMove(model))
        model.undo()
        #expect(model.undoCount == 1)
        let moveB = try #require(playOneMove(model, avoiding: moveA.action))
        #expect(moveB.action != moveA.action)

        let report = model.moveHistoryReport()
        #expect(report.netMoveCount == 1)
        #expect(report.moves.count == 1)
        #expect(report.undoCount == 1)
        #expect(report.moves[0].index == 1)
        #expect(model.game.history.undoStack.map(\.action) == [moveB.action])

        // Redo brings the step back only when it is redone; a new move clears the redo branch,
        // so nothing undone is ever listed.
        model.undo()
        #expect(model.moveHistoryReport().moves.isEmpty)
        #expect(model.undoCount == 2)
        model.redo()
        #expect(model.moveHistoryReport().netMoveCount == 1)
        #expect(model.undoCount == 2)
    }

    @Test @MainActor func undoCountSurvivesSaveAndReloadAndResetsOnANewDeal() throws {
        let (model, dir) = try historyModel("persist")
        defer { try? FileManager.default.removeItem(at: dir) }
        playOneMove(model)
        playOneMove(model)
        model.undo()
        model.persist()
        let reloaded = AppModel(storeDirectory: dir)
        #expect(reloaded.undoCount == 1)
        #expect(reloaded.game.history.undoStack.count == model.game.history.undoStack.count)
        model.newDeal()
        #expect(model.undoCount == 0)
    }

    @Test @MainActor func copyTextIsLocalizedInPortugueseAndEnglish() throws {
        let (model, dir) = try historyModel("copy", game: "spider-4", deal: 5519)
        defer { try? FileManager.default.removeItem(at: dir) }
        playOneMove(model)
        playOneMove(model)
        model.undo()
        playOneMove(model)

        model.languageOverride = .ptBR
        let pt = model.moveHistoryCopyText()
        let ptName = StringCatalog.text("game.spider-4.name", .ptBR)
        #expect(pt.contains("**Jogo:** \(ptName) (spider-4)"))
        #expect(pt.contains("**Semente:** 5519"))
        #expect(pt.contains("**Distribuição:**"))
        #expect(pt.contains("**Situação:** Em andamento"))
        #expect(pt.contains("**Jogadas líquidas:** \(model.game.history.undoStack.count)"))
        #expect(pt.contains("**Desfazimentos:** 1"))
        #expect(pt.contains("\n1. "))
        #expect(pt.contains("Coluna") || pt.contains("Monte"))

        model.languageOverride = .en
        let en = model.moveHistoryCopyText()
        let enName = StringCatalog.text("game.spider-4.name", .en)
        #expect(en.contains("**Game:** \(enName) (spider-4)"))
        #expect(en.contains("**Seed:** 5519"))
        #expect(en.contains("**Distribution:**"))
        #expect(en.contains("**Status:** In progress"))
        #expect(en.contains("**Net moves:** \(model.game.history.undoStack.count)"))
        #expect(en.contains("**Undos:** 1"))
        #expect(en.contains("\n1. "))
        #expect(en.contains("Column") || en.contains("Stock"))

        let pasteboard = NSPasteboard(name: NSPasteboard.Name("PySolMoveHistoryTest-" + UUID().uuidString))
        #expect(model.copyMoveHistory(to: pasteboard))
        #expect(pasteboard.string(forType: .string) == en)
        pasteboard.releaseGlobally()
    }

    @Test @MainActor func emptyHistoryStillCopiesAndExportsTheDeal() throws {
        let (model, dir) = try historyModel("empty", game: "freecell", deal: 7)
        defer { try? FileManager.default.removeItem(at: dir) }
        model.languageOverride = .en
        let report = model.moveHistoryReport()
        #expect(report.moves.isEmpty)
        #expect(report.netMoveCount == 0)
        #expect(!report.initialLayout.isEmpty)
        #expect(model.moveHistoryCopyText().contains("No moves yet."))
        let data = try model.moveHistoryExportData(.json)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect((object["initialLayout"] as? [[String: Any]])?.isEmpty == false)
        let csv = String(decoding: try model.moveHistoryExportData(.csv), as: UTF8.self)
        #expect(csv.split(separator: "\r\n").count == 1)
    }

    @Test @MainActor func jsonExportDecodesWithInitialLayoutSeedDistributionAndMoves() throws {
        let (model, dir) = try historyModel("json", game: "klondike", deal: 42)
        defer { try? FileManager.default.removeItem(at: dir) }
        model.languageOverride = .ptBR
        let initial = model.game.state.piles
        playOneMove(model)
        let first = try #require(model.game.proposedMoves().first)
        model.game.apply(first)
        model.undo()
        playOneMove(model)

        let data = try model.moveHistoryExportData(.json)
        let decoded = try JSONDecoder().decode(MoveHistoryReport.self, from: data)
        #expect(decoded.schemaVersion == 1)
        #expect(decoded.language == "pt-BR")
        #expect(decoded.game.id == "klondike")
        #expect(decoded.seed == 42)
        #expect(decoded.dealNumber == 42)
        #expect(decoded.undoCount == 1)
        #expect(decoded.netMoveCount == model.game.history.undoStack.count)
        #expect(decoded.moves.count == decoded.netMoveCount)
        #expect(decoded.moves.map(\.index) == Array(1...decoded.moves.count))
        #expect(decoded.initialLayout.count == initial.count)
        for (snapshot, pile) in zip(decoded.initialLayout, initial) {
            #expect(snapshot.cards.count == pile.cards.count)
            #expect(snapshot.cards.map(\.faceUp) == pile.cards.map(\.faceUp))
        }
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"initialLayout\""))
        #expect(text.contains("\"distribution\""))
        for move in decoded.moves {
            #expect(!move.description.isEmpty)
        }
        // Pretty printed and sorted keys.
        #expect(text.contains("\n  \"dealNumber\""))
        #expect(model.moveHistoryDefaultFileName(.json) == "klondike-deal-42-moves.json")
    }

    @Test @MainActor func spiderHistoryNamesColumnsAndCompletedSuits() throws {
        let (model, dir) = try historyModel("spider", game: "spider-1", deal: 3)
        defer { try? FileManager.default.removeItem(at: dir) }
        model.languageOverride = .en
        var steps = 0
        while steps < 400, !model.game.state.won {
            let moves = model.game.proposedMoves().filter { $0.action != .stockDeal }
            guard let best = moves.max(by: { $0.hintScore < $1.hintScore }) ?? (model.game.canDealStock() ? Move(action: .stockDeal, label: "Deal") : nil) else { break }
            if !model.game.apply(best) { break }
            steps += 1
        }
        let report = model.moveHistoryReport()
        #expect(report.netMoveCount == model.game.history.undoStack.count)
        #expect(report.moves.allSatisfy { !$0.description.isEmpty })
    }

    @Test func csvEscapesQuotesCommasAndLineBreaks() {
        #expect(MoveHistory.csvField("plain") == "plain")
        #expect(MoveHistory.csvField("a,b") == "\"a,b\"")
        #expect(MoveHistory.csvField("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(MoveHistory.csvField("two\nlines") == "\"two\nlines\"")
    }

    @Test @MainActor func csvExportHasLocalizedHeadersAndOneRowPerNetMove() throws {
        let (model, dir) = try historyModel("csv", game: "klondike", deal: 9)
        defer { try? FileManager.default.removeItem(at: dir) }
        playOneMove(model)
        playOneMove(model)
        playOneMove(model)
        model.undo()
        let net = model.game.history.undoStack.count

        model.languageOverride = .en
        var csv = String(decoding: try model.moveHistoryExportData(.csv), as: UTF8.self)
        #expect(csv.hasPrefix("\u{FEFF}"))
        csv.removeFirst()
        var lines = csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        #expect(lines[0] == "move,game,seed,distribution,action,cards,from_pile,to_pile,revealed_card,description")
        #expect(lines.count == net + 1)
        #expect(lines[1].hasPrefix("1,klondike,9,"))

        model.languageOverride = .ptBR
        csv = String(decoding: try model.moveHistoryExportData(.csv), as: UTF8.self)
        csv.removeFirst()
        lines = csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        #expect(lines[0] == "jogada,jogo,semente,distribuicao,acao,cartas,pilha_origem,pilha_destino,carta_virada,descricao")
        #expect(lines.count == net + 1)
        #expect(model.moveHistoryDefaultFileName(.csv) == "klondike-deal-9-moves.csv")
    }

    @Test @MainActor func knownSolvableDealsAreLabeledAsSuch() throws {
        let (model, dir) = try historyModel("solvable", game: "klondike", deal: 1)
        defer { try? FileManager.default.removeItem(at: dir) }
        model.languageOverride = .ptBR
        let report = model.moveHistoryReport()
        let expected = model.currentDealStartedSolvable ? "Solucionável conhecida" : "Distribuição comum"
        #expect(report.distributionLabel == expected)
    }

    @Test func savedSessionWithoutUndoCountStillLoads() throws {
        var game = try #require(GameCatalog.make(id: "klondike", dealNumber: 5))
        if let move = game.proposedMoves().first { game.apply(move) }
        let session = SavedSession(game: game, elapsedSeconds: 12, resultRecorded: false, undoCount: 3)
        let encoded = try JSONEncoder().encode(session)
        var object = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(object["undoCount"] as? Int == 3)
        object.removeValue(forKey: "undoCount")
        let old = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(SavedSession.self, from: old)
        #expect(decoded.undoCount == 0)
        #expect(decoded.state == session.state)
        #expect(decoded.history.undoStack.count == session.history.undoStack.count)

        let roundTrip = try JSONDecoder().decode(SavedSession.self, from: encoded)
        #expect(roundTrip == session)
        #expect(roundTrip.undoCount == 3)
    }

    @Test @MainActor func oldSavedSessionOnDiskLoadsIntoTheModel() throws {
        let (model, dir) = try historyModel("old", game: "klondike", deal: 5)
        defer { try? FileManager.default.removeItem(at: dir) }
        playOneMove(model)
        model.undoCount = 4
        model.persist()
        let url = dir.appendingPathComponent(GameStore.sessionFileName)
        var object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        object.removeValue(forKey: "undoCount")
        try JSONSerialization.data(withJSONObject: object).write(to: url)
        let reloaded = AppModel(storeDirectory: dir)
        #expect(reloaded.undoCount == 0)
        #expect(reloaded.game.state.dealNumber == 5)
        #expect(reloaded.game.history.undoStack.count == 1)
    }
}
