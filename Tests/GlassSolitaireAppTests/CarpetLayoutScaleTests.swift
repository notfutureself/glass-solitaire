import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// The scene the table actually drew, compared with the board fitted to the current area.
@MainActor
private struct DrawnScale {
    var sceneWidth: CGFloat
    var fittedWidth: CGFloat
    var sceneBottom: CGFloat
    var fittedBottom: CGFloat
    var sceneRight: CGFloat
    var fittedRight: CGFloat

    var matchesFit: Bool {
        abs(sceneWidth - fittedWidth) < 0.75
            && abs(sceneBottom - fittedBottom) < 1.5
            && abs(sceneRight - fittedRight) < 1.5
    }
}

@MainActor
private func drawnScale(_ model: AppModel) -> DrawnScale {
    let fitted = TableGeometry.fitted(
        game: model.game,
        area: model.tableArea,
        spacing: model.profile.cardSpacing
    )
    let sceneCards = model.metalBridge.scene.cards.filter { $0.cardID >= 0 }
    let sceneWidth = CGFloat(sceneCards.map(\.size.x).max() ?? 0)
    let sceneBottom = CGFloat(sceneCards.map { $0.center.y + $0.size.y / 2 }.max() ?? 0)
    let sceneRight = CGFloat(sceneCards.map { $0.center.x + $0.size.x / 2 }.max() ?? 0)
    let fittedBottom = fitted.cards.map(\.rect.maxY).max() ?? 0
    let fittedRight = fitted.cards.map(\.rect.maxX).max() ?? 0
    return DrawnScale(
        sceneWidth: sceneWidth,
        fittedWidth: fitted.metrics.width,
        sceneBottom: sceneBottom,
        fittedBottom: fittedBottom,
        sceneRight: sceneRight,
        fittedRight: fittedRight
    )
}

@MainActor
private func hostTable(_ model: AppModel) -> NSWindow {
    let window = NSWindow(
        contentRect: NSRect(x: 40, y: 60, width: 1280, height: 832),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
    window.setContentSize(NSSize(width: 1280, height: 832))
    window.orderFrontRegardless()
    return window
}

@MainActor
private func settle(_ ms: Int = 700) async throws {
    try await Task.sleep(for: .milliseconds(ms))
}

@MainActor
@Suite(.serialized)
struct CarpetLayoutScaleTests {
    @Test func carpetOpensFittedAfterLittleFortyAndStaysFittedThroughNewDealAndReturn() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("glass-solitaire-carpet-scale-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        let window = hostTable(model)
        defer { window.orderOut(nil) }
        try await settle(1200)

        model.selectGame("little-forty")
        try await settle(900)

        model.selectGame("carpet")
        #expect(model.game.metadata.id == "carpet")
        let opened = drawnScale(model)
        try await settle(900)
        let openedSettled = drawnScale(model)
        #expect(openedSettled.matchesFit, "carpet opened at card width \(openedSettled.sceneWidth), fit \(openedSettled.fittedWidth); immediate \(opened.sceneWidth)")
        #expect(openedSettled.sceneBottom <= model.tableArea.height + 1, "carpet opened cropped at the bottom")
        #expect(openedSettled.sceneRight <= model.tableArea.width + 1, "carpet opened cropped at the right")

        for _ in 0..<3 {
            model.newDeal()
            try await settle(900)
            let dealt = drawnScale(model)
            #expect(dealt.matchesFit, "carpet new deal card width \(dealt.sceneWidth), fit \(dealt.fittedWidth)")
            #expect(abs(dealt.sceneWidth - openedSettled.sceneWidth) < 0.75)
        }

        model.showHint()
        try await settle(400)
        let afterHint = drawnScale(model)
        #expect(afterHint.matchesFit)
        #expect(abs(afterHint.sceneWidth - openedSettled.sceneWidth) < 0.75, "Hint changed the carpet scale")

        model.selectGame("klondike")
        try await settle(800)
        #expect(model.canReturnToPreviousGame)
        model.selectGame("carpet")
        #expect(model.game.metadata.id == "carpet")
        try await settle(900)
        let returned = drawnScale(model)
        #expect(returned.matchesFit, "returning to carpet drew card width \(returned.sceneWidth), fit \(returned.fittedWidth)")
        #expect(returned.sceneBottom <= model.tableArea.height + 1)
        #expect(returned.sceneRight <= model.tableArea.width + 1)

        model.showHint()
        try await settle(400)
        let returnedHint = drawnScale(model)
        #expect(returnedHint.matchesFit)
        #expect(abs(returnedHint.sceneWidth - returned.sceneWidth) < 0.75, "Hint changed the scale after returning to carpet")
    }

    @Test func all220GamesDrawTheFittedScaleOnOpenReturnAndNewDeal() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("glass-solitaire-all-scale-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        let window = hostTable(model)
        defer { window.orderOut(nil) }
        try await settle(1200)

        let ids = GameCatalog.allMetadata.map(\.id)
        #expect(ids.count == 220)
        var failures: [String] = []

        func check(_ label: String) {
            let drawn = drawnScale(model)
            if !drawn.matchesFit {
                failures.append("\(label): scene card \(drawn.sceneWidth) vs fit \(drawn.fittedWidth), bottom \(drawn.sceneBottom) vs \(drawn.fittedBottom)")
            }
            if drawn.sceneBottom > model.tableArea.height + 1.5 || drawn.sceneRight > model.tableArea.width + 1.5 {
                // A board that is wider or taller than the viewport only because cards hit the
                // minimum readable width is allowed to scroll. Flag it only when the drawn scale
                // is larger than the fitted scale.
                if drawn.sceneWidth > drawn.fittedWidth + 0.75 {
                    failures.append("\(label): drawn board cropped, card \(drawn.sceneWidth) > fit \(drawn.fittedWidth)")
                }
            }
        }

        for id in ids {
            if model.game.metadata.id != "little-forty" {
                model.selectGame("little-forty")
                try await settle(350)
            }
            model.selectGame(id)
            try await settle(450)
            if model.game.metadata.id != id {
                failures.append("\(id): select landed on \(model.game.metadata.id)")
                continue
            }
            check("\(id) open")

            model.newDeal()
            try await settle(450)
            check("\(id) newDeal")

            let away = id == "klondike" ? "freecell" : "klondike"
            model.selectGame(away)
            try await settle(350)
            model.selectGame(id)
            try await settle(450)
            if model.game.metadata.id != id {
                failures.append("\(id): return landed on \(model.game.metadata.id)")
                continue
            }
            check("\(id) return")
        }

        if !failures.isEmpty {
            Issue.record("\(failures.count) scale mismatch(es):\n\(failures.prefix(30).joined(separator: "\n"))")
        }
    }
}
