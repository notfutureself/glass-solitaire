import AppKit
import Foundation
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Test func overlapKeepsTheCoveredFoundationCardWhileTheKingIsStillFlying() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-fade-cover-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let model = AppModel(storeDirectory: directory)
    model.installGame(try plantedKlondikeKingsOverQueens())
    model.updateTableArea(CGSize(width: 1100, height: 800))
    #expect(model.profile.cardMotion == .overlap)

    let before = model.layout(in: model.tableArea)
    let queen = try #require(before.cards.first { $0.cardID == 12 })
    let king = try #require(before.cards.first { $0.cardID == 100 })
    model.doubleClick(.card(king))

    #expect(model.profile.cardMotion == .overlap)
    #expect(model.game.state.piles[queen.pile].cards.last?.id == 100)
    #expect(model.lingeringFrames().map(\.cardID) == [12])
    #expect(model.layout(in: model.tableArea).cards.contains { $0.cardID == 12 } == false)
    let flown = try #require(model.layout(in: model.tableArea).cards.first { $0.cardID == 100 })
    let held = model.presentationOffset(for: flown)
    #expect(hypot(held.width, held.height) > 20)

    model.sweepLingering(at: Date().addingTimeInterval(2))
    #expect(model.lingeringFrames().isEmpty)
    #expect(model.profile.cardMotion == .overlap)
}

@MainActor
@Test func overlapAutoCompleteLeavesTheFoundationQueenVisibleUntilTheKingLands() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }

    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-fade-autocomplete-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let model = AppModel(storeDirectory: directory)
    model.selectCardset(AppearanceID.builtinCardset)
    model.installGame(try plantedKlondikeKingsOverQueens())
    model.columnVisibility = .detailOnly
    let window = hostPhase12(model)
    defer {
        window.contentViewController = nil
        window.close()
    }
    try await settlePhase12(window)

    model.autoComplete()
    var sawFlight = false
    let deadline = Date().addingTimeInterval(6)
    while Date() < deadline {
        window.layoutIfNeeded()
        window.displayIfNeeded()
        if let flying = model.layout(in: model.tableArea).cards.first(where: {
            model.game.state.piles[$0.pile].kind == .foundation
                && model.game.state.piles[$0.pile].cards.last?.id == $0.cardID
                && model.game.state.piles[$0.pile].cards.last?.rank == .king
                && hypot(model.presentationOffset(for: $0).width, model.presentationOffset(for: $0).height) > 20
        }) {
            sawFlight = true
            let covered = try #require(model.lingeringFrames().first)
            #expect(covered.pile == flying.pile)
            // Sample while the king is still in flight, so the linger pixel is the queen paper.
            // After landing, the king covers that marker.
            var linger: MarkerSamplePhase12?
            var diamond: MarkerSamplePhase12?
            var flyingNow = flying
            for _ in 0..<40 {
                window.layoutIfNeeded()
                window.displayIfNeeded()
                flyingNow = try #require(model.layout(in: model.tableArea).cards.first { $0.cardID == flying.cardID })
                let offset = hypot(
                    model.presentationOffset(for: flyingNow).width,
                    model.presentationOffset(for: flyingNow).height
                )
                let markers = cardMarkersPhase12(in: window)
                linger = markers.first { $0.name == "card.linger.\(covered.cardID)" }
                diamond = markers.first {
                    $0.name.hasPrefix("card.")
                        && $0.name.contains("linger") == false
                        && diamondKingMarker(model, name: $0.name)
                }
                if linger != nil,
                   diamond != nil,
                   offset > 20,
                   model.lingeringFrames().contains(where: { $0.cardID == covered.cardID }) {
                    break
                }
                try await Task.sleep(for: .milliseconds(16))
            }
            let lingerMarker = try #require(linger)
            let diamondMarker = try #require(diamond)
            #expect(
                hypot(
                    model.presentationOffset(for: flyingNow).width,
                    model.presentationOffset(for: flyingNow).height
                ) > 20
            )
            let image = try #require(windowListPhase12(window) ?? cachePhase12(window))
            let paper = samplePaperPhase12(image, window: window, marker: lingerMarker, dx: 36, dy: 28)
            #expect(paper.red > 0.90, Comment(rawValue: "linger paper \(paper)"))
            #expect(paper.green > 0.90, Comment(rawValue: "linger paper \(paper)"))
            #expect(paper.blue > 0.88, Comment(rawValue: "linger paper \(paper)"))
            let diamondPaper = samplePaperPhase12(image, window: window, marker: diamondMarker, dx: 36, dy: 28)
            #expect(diamondPaper.red > 0.90)
            #expect(diamondPaper.green > 0.90)
            #expect(diamondPaper.blue > 0.88)
            break
        }
        try await Task.sleep(for: .milliseconds(16))
    }
    #expect(sawFlight)
    #expect(model.profile.cardMotion == .overlap)
}

@Test func packagedAppBundlesOnlyTheCC0Sounds() throws {
    let package = packageRootPhase12()
    let script = try String(contentsOf: package.appendingPathComponent("scripts/build-app.sh"), encoding: .utf8)
    #expect(script.contains("DeckSounds"))
    #expect(script.contains("VictorySounds"))
    #expect(!script.contains("../data/sound"))

    for bundle in ["Glass Solitaire.app"] {
        let resources = package.appendingPathComponent(bundle + "/Contents/Resources", isDirectory: true)
        guard FileManager.default.fileExists(atPath: resources.path) else { continue }
        #expect(!FileManager.default.fileExists(atPath: resources.appendingPathComponent("data/sound").path))
        #expect(FileManager.default.fileExists(atPath: resources.appendingPathComponent("DeckSounds/move-1-card-slide.wav").path))
        #expect(FileManager.default.fileExists(atPath: resources.appendingPathComponent("VictorySounds/06-steeldrum-subindo.wav").path))
        #expect(FileManager.default.fileExists(atPath: resources.appendingPathComponent("CREDITS.txt").path))
    }
}

@MainActor
private func diamondKingMarker(_ model: AppModel, name: String) -> Bool {
    guard let foundation = model.game.layout.foundations.first(where: { pile in
        model.game.state.piles[pile].cards.last?.suit == .diamonds
            && model.game.state.piles[pile].cards.last?.rank == .king
    }) else { return false }
    guard let frame = model.layout(in: model.tableArea).cards.first(where: { $0.pile == foundation }) else {
        return false
    }
    return name == "card.\(frame.pile).\(frame.index)"
}

private func plantedKlondikeKingsOverQueens() throws -> PlayableGame {
    var game = TableauGame(variant: .klondike, dealNumber: 4)
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let foundations = game.layout.foundations
    let columns = game.layout.tableau
    let suits: [Suit] = [.clubs, .diamonds, .hearts, .spades]
    var nextID = 1
    for (offset, suit) in suits.enumerated() {
        var cards: [Card] = []
        let last: Rank = suit == .diamonds ? .king : .queen
        for rank in Rank.allCases where rank <= last {
            cards.append(Card(id: nextID, suit: suit, rank: rank, faceUp: true))
            nextID += 1
        }
        game.state.piles[foundations[offset]].cards = cards
        game.state.piles[foundations[offset]].suit = suit
    }
    game.state.piles[columns[0]].cards = [Card(id: 100, suit: .clubs, rank: .king, faceUp: true)]
    game.state.piles[columns[1]].cards = [Card(id: 101, suit: .hearts, rank: .king, faceUp: true)]
    game.state.piles[columns[2]].cards = [Card(id: 102, suit: .spades, rank: .king, faceUp: true)]
    game.state.won = false
    game.state.moveCount = 12
    return PlayableGame(game: game)
}

private func packageRootPhase12() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
}

@MainActor
private func hostPhase12(_ model: AppModel) -> NSWindow {
    let window = NSWindow(
        contentRect: NSRect(x: 40, y: 60, width: 1100, height: 760),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
    window.setContentSize(NSSize(width: 1100, height: 760))
    window.orderFrontRegardless()
    return window
}

@MainActor
private func settlePhase12(_ window: NSWindow) async throws {
    for _ in 0..<14 {
        window.layoutIfNeeded()
        window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
    }
}

private struct MarkerSamplePhase12 {
    var name: String
    var frame: CGRect
}

@MainActor
private func cardMarkersPhase12(in window: NSWindow) -> [MarkerSamplePhase12] {
    guard let content = window.contentView else { return [] }
    var found: [MarkerSamplePhase12] = []
    func walk(_ view: NSView) {
        if let name = view.identifier?.rawValue, name.hasPrefix("card.") {
            found.append(MarkerSamplePhase12(name: name, frame: view.convert(view.bounds, to: nil)))
        }
        for child in view.subviews { walk(child) }
    }
    walk(content)
    return found
}

@MainActor
private func cachePhase12(_ window: NSWindow) -> CGImage? {
    guard let view = window.contentView else { return nil }
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
    view.cacheDisplay(in: view.bounds, to: rep)
    return rep.cgImage
}

@MainActor
private func windowListPhase12(_ window: NSWindow) -> CGImage? {
    typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
        return nil
    }
    let capture = unsafeBitCast(symbol, to: Capture.self)
    return capture(.null, 1 << 3, UInt32(window.windowNumber), 1 | 8)?.takeUnretainedValue()
}

private struct PaperSamplePhase12 {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat
}

@MainActor
private func samplePaperPhase12(_ image: CGImage, window: NSWindow, marker: MarkerSamplePhase12, dx: CGFloat, dy: CGFloat) -> PaperSamplePhase12 {
    let rep = NSBitmapImageRep(cgImage: image)
    let content = window.contentView
    let contentHeight = content?.bounds.height ?? window.frame.height
    let scaleX = CGFloat(image.width) / max(content?.bounds.width ?? window.frame.width, 1)
    let scaleY = CGFloat(image.height) / max(contentHeight, 1)
    let local = content?.convert(marker.frame, from: nil) ?? marker.frame
    let x = Int(((local.minX + dx) * scaleX).rounded())
    // NSHostingView is flipped, so the marker's minY is already the top of the card.
    let yPoints = (content?.isFlipped ?? false) ? local.minY + dy : contentHeight - local.maxY + dy
    let y = Int((yPoints * scaleY).rounded())
    guard x >= 0, y >= 0, x < rep.pixelsWide, y < rep.pixelsHigh,
          let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
        return PaperSamplePhase12(red: 0, green: 0, blue: 0)
    }
    return PaperSamplePhase12(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
}
