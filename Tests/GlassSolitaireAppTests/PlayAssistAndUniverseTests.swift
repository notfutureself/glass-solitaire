import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite struct PlayAssistAndUniverseTests {

    private func tempDir(_ name: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-\(name)-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func doubleClickAssistThreeLevelsAndPersistence() throws {
        let dir = tempDir("double-click")
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        #expect(model.profile.doubleClickAssist == .anyValidMove)

        // Build a deterministic Klondike position where Red 6 (id 998) has exactly one legal
        // non-foundation destination (onto Black 7 on tableau 1), and Ace of Spades (id 999)
        // can move directly to a foundation.
        var setup = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        for idx in setup.layout.tableau {
            setup.state.piles[idx].cards = []
        }
        let t0 = setup.layout.tableau[0]
        let t1 = setup.layout.tableau[1]
        let t2 = setup.layout.tableau[2]
        setup.state.piles[t0].cards = [Card(id: 998, suit: .hearts, rank: .six, faceUp: true)]
        setup.state.piles[t1].cards = [Card(id: 997, suit: .spades, rank: .seven, faceUp: true)]
        setup.state.piles[t2].cards = [Card(id: 996, suit: .clubs, rank: .ten, faceUp: true)]
        model.installGame(setup)

        let layout = model.layout(in: CGSize(width: 1200, height: 800))
        let sixFrame = try #require(layout.cards.first(where: { $0.cardID == 998 }))
        let tableauHit = TableHit.card(sixFrame)

        // Level 1: Any valid move -> returns the non-foundation move.
        model.setDoubleClickAssist(.anyValidMove)
        #expect(model.accessibilityPreferredDoubleClick(tableauHit) != nil)

        // Level 2: Foundations only -> rejects non-foundation moves.
        model.setDoubleClickAssist(.foundationsOnly)
        #expect(model.accessibilityPreferredDoubleClick(tableauHit) == nil)

        // Level 3: Off -> rejects all double-click moves.
        model.setDoubleClickAssist(.off)
        #expect(model.accessibilityPreferredDoubleClick(tableauHit) == nil)

        // Now test a card that CAN move to a foundation (put an Ace of Spades on top of tableau 0).
        var customGame = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        let acePile = customGame.layout.tableau[0]
        let ace = Card(id: 999, suit: .spades, rank: .ace, faceUp: true)
        customGame.state.piles[acePile].cards.append(ace)
        model.installGame(customGame)

        let customLayout = model.layout(in: CGSize(width: 1200, height: 800))
        let aceFrame = try #require(customLayout.cards.first(where: { $0.cardID == 999 }))
        let aceHit = TableHit.card(aceFrame)

        model.setDoubleClickAssist(.anyValidMove)
        if let move = model.accessibilityPreferredDoubleClick(aceHit),
           case .transfer(_, let to, _) = move.action {
            #expect(model.game.layout.foundations.contains(to))
        } else {
            Issue.record("Expected foundation move in .anyValidMove")
        }

        model.setDoubleClickAssist(.foundationsOnly)
        if let move = model.accessibilityPreferredDoubleClick(aceHit),
           case .transfer(_, let to, _) = move.action {
            #expect(model.game.layout.foundations.contains(to))
        } else {
            Issue.record("Expected foundation move in .foundationsOnly")
        }

        model.setDoubleClickAssist(.off)
        #expect(model.accessibilityPreferredDoubleClick(aceHit) == nil)

        // Persistence round-trip & Erase Local Data reset.
        model.setDoubleClickAssist(.foundationsOnly)
        model.persist()
        let reloaded = AppModel(storeDirectory: dir)
        #expect(reloaded.profile.doubleClickAssist == .foundationsOnly)

        reloaded.eraseLocalData()
        #expect(reloaded.profile.doubleClickAssist == .anyValidMove)
    }

    @Test func autoCompleteShortcutIsConflictFreeAndDocumentedInHelp() {
        let shortcut = MenuCatalog.shortcut(for: .autoComplete)
        #expect(shortcut == MenuShortcut(key: "a", modifiers: [.command, .shift]))
        #expect(shortcut?.signature == "shift-cmd-a")

        // Verify no other MenuAction shares shift-cmd-a.
        for action in MenuAction.allCases where action != .autoComplete {
            #expect(MenuCatalog.shortcut(for: action)?.signature != "shift-cmd-a")
        }

        // Verify Help shortcut list includes Auto-Complete with Apple symbols.
        let sections = HelpContent.sections(for: .shortcuts)
        let allShortcuts = sections.flatMap(\.blocks).flatMap { block -> [HelpShortcut] in
            if case .shortcuts(let items) = block { return items }
            return []
        }
        #expect(allShortcuts.contains { $0.labelKey == "toolbar.autoComplete" && $0.keys == ["⇧", "⌘", "A"] })

        // Verify the no-shortcut callout no longer lists Auto-Complete in EN or pt-BR.
        #expect(!HelpContent.text("help.keys.noShortcut", .en).contains("Auto-Complete"))
        #expect(!HelpContent.text("help.keys.noShortcut", .ptBR).contains("Conclusão automática"))
    }

    @Test func automaticAutoCompleteRespectsToggleAndUndoSafety() async throws {
        let dir = tempDir("auto-complete")
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        #expect(model.profile.automaticAutoComplete == false)

        // Build a Klondike position with a safe foundation move (Ace of Spades on top of tableau 0).
        var custom = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        let t0 = custom.layout.tableau[0]
        let ace = Card(id: 901, suit: .spades, rank: .ace, faceUp: true)
        custom.state.piles[t0].cards.append(ace)
        model.installGame(custom)

        // When OFF, automatic auto-complete does not start.
        #expect(model.startAutomaticAutoCompleteIfReady() == false)

        // Turn ON and trigger.
        model.setAutomaticAutoComplete(true)
        #expect(model.profile.automaticAutoComplete == true)
        let started = model.startAutomaticAutoCompleteIfReady()
        #expect(started == true)

        // Wait briefly for the safe Ace move to complete.
        for _ in 0..<40 {
            if !model.isReplaying { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(!model.isReplaying)
        let foundationCountAfterAuto = model.game.layout.foundations.reduce(0) { $0 + model.game.state.piles[$1].cards.count }
        #expect(foundationCountAfterAuto >= 1)

        // Undo the foundation move -> Undo safety must suppress automatic auto-complete!
        model.undo()
        #expect(model.suppressAutomaticAutoComplete == true)
        #expect(model.startAutomaticAutoCompleteIfReady() == false)
        let foundationCountAfterUndo = model.game.layout.foundations.reduce(0) { $0 + model.game.state.piles[$1].cards.count }
        #expect(foundationCountAfterUndo < foundationCountAfterAuto)

        // Persistence round-trip & Erase Local Data reset.
        model.persist()
        let reloaded = AppModel(storeDirectory: dir)
        #expect(reloaded.profile.automaticAutoComplete == true)
        reloaded.eraseLocalData()
        #expect(reloaded.profile.automaticAutoComplete == false)
    }

    @Test func universeThemeLocalizationAndOffscreenRender() throws {
        #expect(FeltTheme.universe.label == "Universe")
        #expect(FeltTheme.universe.localizationKey == "felt.universe")
        #expect(FeltTheme.universe.spec.pattern == .universe)
        #expect(FeltTheme.universe.spec.pattern.rawValue == 7)
        #expect(StringCatalog.text("felt.universe", .en) == "Universe")
        #expect(StringCatalog.text("felt.universe", .ptBR) == "Universo")

        let renderer = try MetalTableRenderer()
        let w = 1600, h = 1000
        let uniforms = FeltUniforms.make(
            theme: .universe,
            tile: nil,
            tileTexture: nil,
            scale: .tile,
            viewportPoints: CGSize(width: w, height: h),
            pixelsPerPoint: 1
        )
        #expect(uniforms.patternKind == 7)
        let bytes = try #require(renderer.renderOffscreen(uniforms: uniforms, tile: nil, pixelWidth: w, pixelHeight: h))
        #expect(bytes.count == w * h * 4)

        var sumR = 0.0, sumG = 0.0, sumB = 0.0
        var starPixels = 0
        var maxLuma = 0
        let total = w * h
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let b = Int(bytes[i])
            let g = Int(bytes[i + 1])
            let r = Int(bytes[i + 2])
            sumR += Double(r)
            sumG += Double(g)
            sumB += Double(b)
            let l = r + g + b
            if l > maxLuma { maxLuma = l }
            if l >= 180 { starPixels += 1 }
        }
        let meanR = sumR / Double(total)
        let meanG = sumG / Double(total)
        let meanB = sumB / Double(total)
        #expect(meanR < 22 && meanG < 24 && meanB < 36, "Universe background must stay very dark for card readability: (\(meanR), \(meanG), \(meanB))")
        #expect(starPixels >= 80, "Universe background should render crisp visible stars (found \(starPixels) bright pixels)")
        #expect(maxLuma >= 300, "Universe hero stars should have crisp luminance peaks (maxLuma=\(maxLuma))")

        // Optional PNG export for visual inspection.
        if let outPath = ProcessInfo.processInfo.environment["GLASS_RENDER_UNIVERSE_PREVIEW"], !outPath.isEmpty {
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            var mutableBytes = bytes
            let ctx = CGContext(data: &mutableBytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info.rawValue)!
            let img = ctx.makeImage()!
            let url = URL(fileURLWithPath: outPath)
            let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(dest, img, nil)
            #expect(CGImageDestinationFinalize(dest))
        }
    }
}
