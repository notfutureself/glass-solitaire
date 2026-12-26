import Foundation
import Testing
import CoreGraphics
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
private func temporaryModel(_ tag: String) throws -> (AppModel, URL) {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-\(tag)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return (AppModel(storeDirectory: dir), dir)
}

/// Finds a Klondike deal number whose opening board offers at least `minimum` distinct hints.
@MainActor
private func modelWithHints(_ tag: String, minimum: Int) throws -> (AppModel, URL, [Move]) {
    let (model, dir) = try temporaryModel(tag)
    model.selectGame("klondike")
    for number in 1...400 {
        model.performCommitDealField(number)
        let hints = AppModel.distinctHints(model.game.hints())
        if hints.count >= minimum {
            return (model, dir, hints)
        }
    }
    return (model, dir, AppModel.distinctHints(model.game.hints()))
}

@Suite struct HintCycleTests {
    @Test @MainActor func repeatedHintsWalkEveryRankedMoveAndWrapAround() throws {
        let (model, dir, hints) = try modelWithHints("hint-cycle", minimum: 3)
        defer { try? FileManager.default.removeItem(at: dir) }
        try #require(hints.count >= 3)
        #expect(hints == AppModel.distinctHints(model.game.hints()))
        for press in 0..<(hints.count * 2 + 1) {
            model.showHint()
            let expected = press % hints.count
            #expect(model.hintMove == hints[expected])
            #expect(model.hintCycleIndex == expected)
            #expect(model.hintCycleIndicator == "\(expected + 1)/\(hints.count)")
            #expect(model.statusNote?.hasSuffix("\(expected + 1)/\(hints.count)") == true)
        }
        // The first hint is still the best-ranked one.
        #expect(hints.first == model.game.hint())
    }

    @Test @MainActor func aSingleHintNeverShowsACounter() throws {
        let (model, dir) = try temporaryModel("hint-single")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        var found = false
        for number in 1...600 {
            model.performCommitDealField(number)
            if AppModel.distinctHints(model.game.hints()).count == 1 {
                found = true
                break
            }
        }
        try #require(found)
        let only = try #require(model.game.hint())
        for _ in 0..<3 {
            model.showHint()
            #expect(model.hintMove == only)
            #expect(model.hintCycleIndicator == nil)
            #expect(model.statusNote?.contains("/") == false)
        }
    }

    @Test @MainActor func theCycleRestartsAfterTheBoardChanges() throws {
        let (model, dir, hints) = try modelWithHints("hint-reset", minimum: 3)
        defer { try? FileManager.default.removeItem(at: dir) }
        try #require(hints.count >= 3)

        // Undo / redo after a move.
        model.showHint()
        model.showHint()
        #expect(model.hintCycleIndex == 1)
        // Dealing from the stock changes the board.
        model.dealStock()
        #expect(model.game.history.canUndo)
        #expect(model.hintMove == nil)
        model.showHint()
        #expect(model.hintCycleIndex == 0)
        model.undo()
        #expect(model.hintMove == nil)
        model.showHint()
        #expect(model.hintMove == hints[0])
        model.showHint()
        #expect(model.hintCycleIndex == 1)
        model.undo()
        model.redo()
        model.showHint()
        #expect(model.hintCycleIndex == 0)

        // Restart the same deal.
        model.showHint()
        #expect(model.hintCycleIndex == 1)
        model.restartDeal()
        model.showHint()
        #expect(model.hintMove == hints[0])

        // New deal.
        model.showHint()
        model.performNewDeal()
        model.showHint()
        #expect(model.hintCycleIndex == 0)

        // Switching games.
        model.showHint()
        model.selectGame("freecell")
        model.showHint()
        #expect(model.hintCycleIndex == 0)
    }

    @Test @MainActor func distinctHintsKeepTheBestRankedCopyOfEachAction() throws {
        let a = Move(id: 1, action: .stockDeal, label: "a", hintScore: 5)
        let b = Move(id: 2, action: .stockDeal, label: "b", hintScore: 3)
        #expect(AppModel.distinctHints([a, b]) == [a])
    }
}

@Suite struct CardSpacingTests {
    @Test func freshProfileUsesRelaxedSpacingAndSavedChoicesRoundTrip() throws {
        #expect(PlayerProfile().cardSpacing == .relaxed)
        let old = try JSONDecoder().decode(PlayerProfile.self, from: Data(#"{"cardsetID":"classic"}"#.utf8))
        #expect(old.cardSpacing == .relaxed)
        let unknown = try JSONDecoder().decode(PlayerProfile.self, from: Data(#"{"cardSpacing":"huge"}"#.utf8))
        #expect(unknown.cardSpacing == .relaxed)
        for spacing in CardSpacing.allCases {
            var profile = PlayerProfile()
            profile.cardSpacing = spacing
            let data = try JSONEncoder().encode(profile)
            #expect(try JSONDecoder().decode(PlayerProfile.self, from: data).cardSpacing == spacing)
        }
    }

    @Test @MainActor func spacingChoiceIsRememberedAndClearsTheLayoutCache() throws {
        let (model, dir) = try temporaryModel("spacing-store")
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(model.profile.cardSpacing == .relaxed)
        model.selectGame("spider-4")
        model.setCardSpacing(.normal)
        let area = CGSize(width: 1200, height: 800)
        let normal = model.layout(in: area)
        model.setCardSpacing(.compact)
        let compact = model.layout(in: area)
        #expect(compact != normal)
        model.setCardSpacing(.relaxed)
        let relaxed = model.layout(in: area)
        #expect(relaxed != compact)

        let again = AppModel(storeDirectory: dir)
        #expect(again.profile.cardSpacing == .relaxed)
    }

    @Test @MainActor func fanStepFollowsTheSpacingModeOnDeepColumns() throws {
        let game = try #require(GameCatalog.make(id: "spider-4", dealNumber: 1))
        let design = TableGeometry.build(game: game, metrics: .design)
        let compact = TableGeometry.build(game: game, metrics: .design, spacing: .compact)
        let relaxed = TableGeometry.build(game: game, metrics: .design, spacing: .relaxed)
        let normal = TableGeometry.build(game: game, metrics: .design, spacing: .normal)
        #expect(normal == design)

        func firstStep(_ geometry: TableGeometry) throws -> CGFloat {
            let tableau = Set(game.layout.tableau)
            let pile = try #require(tableau.first { p in geometry.cards.filter { $0.pile == p }.count >= 3 })
            let frames = geometry.cards.filter { $0.pile == pile }.sorted { $0.index < $1.index }
            return frames[1].rect.minY - frames[0].rect.minY
        }
        let sCompact = try firstStep(compact)
        let sNormal = try firstStep(normal)
        let sRelaxed = try firstStep(relaxed)
        #expect(sCompact < sNormal)
        #expect(sNormal < sRelaxed)
        #expect(abs(sCompact / sNormal - 0.7) < 0.001)
        #expect(abs(sRelaxed / sNormal - 1.35) < 0.001)
        #expect(compact.size.height < normal.size.height)
        #expect(relaxed.size.height > normal.size.height)
        // Card size itself is untouched at design metrics.
        #expect(compact.metrics.width == normal.metrics.width)
    }
    @Test @MainActor func relaxedSpacingDropsTheFarRightCoveredSuitMark() async throws {
        let (model, dir) = try temporaryModel("spacing-covered-mark")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectCardset(AppearanceID.classicCardset)
        try #require(model.hasClassicDeck)
        model.selectGame("spider-4")
        let area = CGSize(width: 1200, height: 760)
        model.updateTableArea(area)
        for _ in 0..<3 {
            model.dealStock()
            let deadline = Date().addingTimeInterval(5)
            while Date() < deadline, !model.stockDealIDs.isEmpty || !model.stockDeal.isEmpty {
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        try await Task.sleep(for: .milliseconds(800))

        func coveredMarks() -> Int {
            TableCanvas.buildMetalScene(model: model, area: area).cards
                .filter { $0.overlaySlice != CardInstance.noOverlay }.count
        }
        for spacing in [CardSpacing.normal, .compact] {
            model.setCardSpacing(spacing)
            #expect(coveredMarks() > 0, "\(spacing) should keep the covered-suit mark")
        }
        model.setCardSpacing(.relaxed)
        #expect(coveredMarks() == 0)
        // Switching back restores the mark.
        model.setCardSpacing(.normal)
        #expect(coveredMarks() > 0)
    }

}

import AppKit

@Suite struct CardSpacingCapture {
    @Test @MainActor func renderSpacingComparisonOnDeepSpiderColumns() async throws {
        // Capture files are written only when GLASS_SOLITAIRE_CAPTURE_DIR is set, so normal test runs keep the Projects folder clean.
        let captureDir = ProcessInfo.processInfo.environment["GLASS_SOLITAIRE_CAPTURE_DIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
        if let captureDir {
            try FileManager.default.createDirectory(at: captureDir, withIntermediateDirectories: true)
        }
        let (model, dir) = try temporaryModel("spacing-capture")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("spider-4")
        // Deal rows from the stock so the columns get deep, as in a long mid-game Spider.
        for _ in 0..<3 {
            model.dealStock()
            // Let the stock-draw flight finish before the next row.
            let deadline = Date().addingTimeInterval(5)
            while Date() < deadline, !model.stockDealIDs.isEmpty || !model.stockDeal.isEmpty {
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        try await Task.sleep(for: .milliseconds(800))
        let area = CGSize(width: 1200, height: 760)
        model.updateTableArea(area)
        let renderer = try MetalTableRenderer()
        let atlas = try #require(renderer.cardAtlas(
            cardsetID: model.profile.cardsetID, cardset: model.activeCardset, classicDeckURL: model.classicDeckURL,
            art: model.art, theme: model.theme, backingScale: 2
        ))
        let pixelW = Int(area.width * 2)
        let pixelH = Int(area.height * 2)
        let uniforms = FeltUniforms.make(theme: model.theme, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: 2)
        for spacing in CardSpacing.allCases {
            model.setCardSpacing(spacing)
            let scene = TableCanvas.buildMetalScene(model: model, area: area)
            let bytes = try #require(renderer.renderOffscreen(
                uniforms: uniforms, tile: nil, slots: scene.slots, slotGlyphs: scene.slotGlyphs,
                cards: scene.cards, pileBadges: scene.pileBadges, cardAtlas: atlas,
                pixelWidth: pixelW, pixelHeight: pixelH
            ))
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let provider = CGDataProvider(data: Data(bytes) as CFData),
                  let image = CGImage(
                    width: pixelW, height: pixelH, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: pixelW * 4,
                    space: space,
                    bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
                    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
                  ) else { continue }
            let rep = NSBitmapImageRep(cgImage: image)
            if let captureDir {
                try rep.representation(using: .png, properties: [:])?.write(to: captureDir.appendingPathComponent("spacing-\(spacing.rawValue).png"))
            }
        }
        model.setCardSpacing(.normal)
    }
}

@Suite struct BundledSoundTests {
    @Test @MainActor func soundBoardResolvesCC0WinSoundsFromThePackagedAppResources() throws {
        let resources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources", isDirectory: true)
        try #require(FileManager.default.fileExists(atPath: resources.appendingPathComponent("VictorySounds/06-steeldrum-subindo.wav").path))
        // Only the bundle resources, as a downloaded app sees them: no repository tree.
        let board = SoundBoard()
        board.useDeck(DeckSounds.locate())
        board.useCasino(CasinoSounds.locate(bundleResources: resources))
        board.useVictory(VictorySoundBank.locate())
        for casino in [true, false] {
            board.usesCasino = casino
            let url = try #require(board.url(for: "gamewon"))
            #expect(url.lastPathComponent == "06-steeldrum-subindo.wav")
        }
    }
}
