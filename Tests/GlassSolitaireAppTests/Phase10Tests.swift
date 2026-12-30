import AppKit
import Foundation
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Test func foundationOutlineStaysUntilTheAceLands() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-foundation-outline-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.installGame(try plantedRussianAce())
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)

    let foundation = try #require(model.game.layout.foundations.first { model.game.state.piles[$0].suit == .clubs })
    let ace = try #require(model.layout(in: area).cards.first { $0.cardID == 1 })
    let slot = try #require(model.layout(in: area).slots.first { $0.pile == foundation })
    #expect(model.game.state.piles[foundation].cards.isEmpty)
    let outline = model.placeholder(for: slot)
    #expect(!outline.isEmpty)

    model.doubleClick(.card(ace))
    #expect(model.game.state.piles[foundation].cards.last?.id == 1)
    let flying = try #require(model.layout(in: area).slots.first { $0.pile == foundation })
    #expect(model.placeholder(for: flying) == outline)
    #expect(DragReveal.showsEmptyOutline(model.game.state.piles[foundation], held: [], inFlight: model.unlandedCardIDs))
    #expect(model.unlandedCardIDs.contains(1))

    for _ in 0..<80 {
        model.sweepLandings()
        if !model.unlandedCardIDs.contains(1) { break }
        try await Task.sleep(for: .milliseconds(40))
    }
    let landed = try #require(model.layout(in: area).slots.first { $0.pile == foundation })
    #expect(model.placeholder(for: landed) == "")
    #expect(!model.unlandedCardIDs.contains(1))
}

@MainActor
@Test func sidebarToggleReopensWhenTheBindingIsStale() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-sidebar-stale-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)

    model.toggleSidebar()
    #expect(model.columnVisibility == .detailOnly)
    #expect(model.sidebarIsHidden)

    // The split stayed closed, but the binding wrote itself back to open.
    model.columnVisibility = .all
    model.noteSidebarHidden(true)
    #expect(model.sidebarIsHidden)
    #expect(model.sidebarToggleTitle() == model.text("sidebar.show"))

    model.toggleSidebar()
    #expect(model.columnVisibility == .all)
    #expect(model.sidebarIsHidden == false)

    model.showSidebarPage(.current)
    #expect(model.columnVisibility == .all)
    #expect(model.sidebarPage == .current)
}

@MainActor
@Test func sidebarButtonHidesAndReopensTheSidebar() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-sidebar-button-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.setLanguage(.en)
    let window = NSWindow(
        contentRect: NSRect(x: 40, y: 60, width: 1200, height: 800),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
    window.setContentSize(NSSize(width: 1200, height: 800))
    window.orderFrontRegardless()
    defer {
        window.contentViewController = nil
        window.close()
    }
    for _ in 0..<16 {
        window.layoutIfNeeded()
        window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(40))
    }

    let button = try #require(findSidebarButton(in: window))
    #expect(sidebarTabsVisible(in: window) == true)
    // A real mouse click. `performClick` leaves this helper unable to run the next window test.
    clickSidebarButton(button, in: window)
    try await waitForSidebar(window, hidden: true)
    try await waitForModelSidebar(model, hidden: true)
    #expect(model.sidebarIsHidden)
    #expect(sidebarTabsVisible(in: window) == false)

    let again = try #require(findSidebarButton(in: window))
    clickSidebarButton(again, in: window)
    try await waitForSidebar(window, hidden: false)
    try await waitForModelSidebar(model, hidden: false)
    #expect(model.sidebarIsHidden == false)
    #expect(sidebarTabsVisible(in: window) == true)
    #expect(MenuCatalog.shortcut(for: .toggleSidebar)?.signature == "ctrl-cmd-s")
}

@MainActor
@Test func casinoCardSoundsReplaceTheHarshClipsAndKeepTheSwitch() throws {
    let directory = try #require(CasinoSounds.locate())
    #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("License.txt").path))
    let variations = CasinoSounds.variations(in: directory)
    #expect((variations["move"] ?? []).count >= 3)
    #expect((variations["drop"] ?? []).count >= 3)
    #expect((variations["dealwaste"] ?? []).count >= 3)
    #expect((variations["deal01"] ?? []).isEmpty == false)
    #expect(variations["gamewon"] == nil)

    let board = SoundBoard()
    let start = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    let library = AssetLibrary.discover(roots: AssetLibrary.searchRoots(start: start))
    board.use(library.sounds)
    board.useCasino(directory)
    board.useVictory(VictorySoundBank.locate())
    board.usesCasino = true
    #expect(board.url(for: "move")?.path.contains("CasinoSounds") == true)
    #expect(board.url(for: "drop")?.lastPathComponent.hasPrefix("card-place") == true)
    #expect(board.url(for: "gamewon")?.lastPathComponent == "06-steeldrum-subindo.wav")
    board.allowPlaybackForTesting()
    board.enabled = false
    board.play("move")
    #expect(board.enabled == false)
}

@MainActor
private func plantedRussianAce() throws -> PlayableGame {
    var game = try #require(GameCatalog.make(id: "russian-solitaire", dealNumber: 27))
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let column = try #require(game.layout.tableau.first)
    game.state.piles[column].cards = [Card(id: 1, suit: .clubs, rank: .ace, faceUp: true)]
    for other in game.layout.tableau.dropFirst() {
        game.state.piles[other].cards = [Card(id: 20 + other, suit: .hearts, rank: .king, faceUp: true)]
    }
    game.state.won = false
    game.state.moveCount = 0
    return game
}

@MainActor
private func clickSidebarButton(_ button: NSView, in window: NSWindow) {
    let location = sidebarButtonPoint(in: button)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        guard let event = NSEvent.mouseEvent(
            with: type,
            location: location,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: type == .leftMouseDown ? 1 : 0
        ) else { continue }
        window.sendEvent(event)
    }
}

@MainActor
private func findSidebarButton(in window: NSWindow) -> NSView? {
    // Since v1.1.1 the sidebar button is the round button at the bottom left, in front of
    // the status pill. Both sit over the table.statusPill hit marker.
    bottomLeadingControlsMarker(in: window)
}

/// Center of the round 44 pt sidebar button, the leading part of the bottom-left controls.
@MainActor
private func sidebarButtonPoint(in marker: NSView) -> NSPoint {
    let frame = marker.convert(marker.bounds, to: nil)
    return NSPoint(x: frame.minX + 22, y: frame.midY)
}

@MainActor
private func waitForSidebar(_ window: NSWindow, hidden: Bool) async throws {
    for _ in 0..<30 {
        window.layoutIfNeeded()
        window.displayIfNeeded()
        if sidebarTabsVisible(in: window) == !hidden { return }
        try await Task.sleep(for: .milliseconds(40))
    }
    Issue.record("sidebar hidden did not become \(hidden)")
}

@MainActor
private func waitForModelSidebar(_ model: AppModel, hidden: Bool) async throws {
    for _ in 0..<30 {
        if model.sidebarIsHidden == hidden { return }
        try await Task.sleep(for: .milliseconds(40))
    }
    Issue.record("model sidebar hidden did not become \(hidden)")
}

/// The plain sidebar row replaced NSSplitView in v1.1.1, so read the sidebar from its
/// Games/Current Game tabs marker. Closing the sidebar clips it to zero width without
/// shrinking the tabs themselves, so use the unclipped visible rect.
@MainActor
private func sidebarTabsVisible(in window: NSWindow) -> Bool {
    guard let root = window.contentView else { return false }
    var visible = false
    func walk(_ v: NSView) {
        if v.identifier?.rawValue == "sidebar.tabs", !v.isHiddenOrHasHiddenAncestor {
            _ = root
            if v.visibleRect.width > 40 { visible = true }
        }
        v.subviews.forEach(walk)
    }
    walk(root)
    return visible
}
