import AppKit
import SwiftUI
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@Test func closingTheLastWindowDoesNotQuitAndCommandNDealsOnlyWhileItIsOpen() {
    #expect(GameWindowPolicy.quitsWhenLastWindowCloses == false)
    #expect(GameWindowPolicy.allowsWindowTabbing == false)
    #expect(GameWindowPolicy.action(for: .commandN, gameWindowVisible: true) == .newDeal)
    #expect(GameWindowPolicy.action(for: .commandN, gameWindowVisible: false) == .reopen)
    #expect(GameWindowPolicy.action(for: .dock, gameWindowVisible: true) == .none)
    #expect(GameWindowPolicy.action(for: .dock, gameWindowVisible: false) == .reopen)
    #expect(GameWindowPolicy.action(for: .showGame, gameWindowVisible: true) == .reopen)
    #expect(GameWindowPolicy.action(for: .showGame, gameWindowVisible: false) == .reopen)
}

@MainActor
@Test func gameWindowIsRecognizedWithSuffixedIdentifiers() throws {
    #expect(GameWindows.isGameIdentifier("game"))
    #expect(GameWindows.isGameIdentifier("game-AppWindow-1"))
    #expect(GameWindows.isGameIdentifier("game-2"))
    #expect(GameWindows.isGameIdentifier("gamepad") == false)
    #expect(GameWindows.isGameIdentifier("about") == false)
    #expect(GameWindows.isGameIdentifier(nil) == false)

    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
        styleMask: [.titled, .closable, .miniaturizable, .resizable],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.identifier = NSUserInterfaceItemIdentifier("game-AppWindow-1")
    #expect(GameWindows.isGame(window))

    // Claimed once, then renamed by SwiftUI to something unrelated: still the game window.
    let claimed = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
        styleMask: [.titled, .closable, .miniaturizable, .resizable],
        backing: .buffered,
        defer: false
    )
    claimed.isReleasedWhenClosed = false
    GameWindows.claim(claimed)
    claimed.identifier = NSUserInterfaceItemIdentifier("SwiftUI.Window-3")
    #expect(GameWindows.isGame(claimed))

    let other = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
        styleMask: [.titled, .closable],
        backing: .buffered,
        defer: false
    )
    other.isReleasedWhenClosed = false
    other.identifier = NSUserInterfaceItemIdentifier("about")
    #expect(GameWindows.isGame(other) == false)
}

@MainActor
@Test func windowTabbingIsBlocked() throws {
    #expect(GameWindowPolicy.allowsWindowTabbing == false)
    GameWindows.disallowTabbing()
    #expect(NSWindow.allowsAutomaticWindowTabbing == false)

    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
        styleMask: [.titled, .closable, .miniaturizable, .resizable],
        backing: .buffered,
        defer: false
    )
    window.tabbingMode = .automatic
    GameWindows.claim(window)
    #expect(window.tabbingMode == .disallowed)
    #expect(window.isReleasedWhenClosed == false)
    #expect(window.identifier?.rawValue == GameWindows.identifier)

    let menu = NSMenu()
    menu.addItem(NSMenuItem(title: "Show Tab Bar", action: #selector(NSWindow.toggleTabBar(_:)), keyEquivalent: ""))
    menu.addItem(NSMenuItem(title: "Show All Tabs", action: #selector(NSWindow.toggleTabOverview(_:)), keyEquivalent: ""))
    menu.addItem(NSMenuItem(title: "Merge All Windows", action: #selector(NSWindow.mergeAllWindows(_:)), keyEquivalent: ""))
    menu.addItem(NSMenuItem(title: "New Deal", action: nil, keyEquivalent: "n"))
    GameWindows.removeTabCommands(from: menu)
    #expect(menu.items.map(\.title) == ["New Deal"])

}

@Test func coveredPileKeepsTheCardUntilTheHoldEndsWithOverlap() {
    let now = Date(timeIntervalSinceReferenceDate: 10_000)
    let covered = CardFrame(cardID: 1, pile: 0, index: 0, count: 1, rect: CGRect(x: 0, y: 0, width: 80, height: 110), z: 2.5)
    let arriving = CardFrame(cardID: 2, pile: 0, index: 1, count: 1, rect: CGRect(x: 1, y: 1, width: 80, height: 110), z: 2.5)
    let stayed = CardFrame(cardID: 4, pile: 2, index: 0, count: 1, rect: CGRect(x: 200, y: 0, width: 80, height: 110), z: 1)
    let elsewhere = CardFrame(cardID: 3, pile: 1, index: 0, count: 1, rect: CGRect(x: 400, y: 0, width: 80, height: 110), z: 1)
    let hold: TimeInterval = 0.70

    let overlap = CardMotionBoard.update(
        lingering: [],
        previous: [covered, stayed],
        current: [arriving, stayed],
        now: now,
        hold: hold
    )
    #expect(overlap.map(\.frame.cardID) == [1])
    #expect(overlap.first?.until == now.addingTimeInterval(hold))

    let fade = CardMotionBoard.update(
        lingering: [],
        previous: [covered, stayed],
        current: [arriving, stayed],
        now: now,
        hold: hold
    )
    #expect(fade.map(\.frame.cardID) == [1])
    #expect(fade.first?.until == now.addingTimeInterval(hold))
    #expect(CardMotionBoard.covers(previous: [covered, stayed], current: [arriving, stayed]))
    #expect(CardMotionBoard.covers(previous: [stayed], current: [arriving, stayed]) == false)

    let stillThere = CardMotionBoard.update(
        lingering: [],
        previous: [stayed],
        current: [CardFrame(cardID: 4, pile: 2, index: 0, count: 1, rect: CGRect(x: 210, y: 4, width: 90, height: 120), z: 1)],
        now: now,
        hold: hold
    )
    #expect(stillThere.isEmpty)

    let apart = CardMotionBoard.update(
        lingering: [],
        previous: [covered],
        current: [elsewhere],
        now: now,
        hold: hold
    )
    #expect(apart.isEmpty)

    let returned = CardMotionBoard.update(
        lingering: overlap,
        previous: [arriving],
        current: [covered, arriving],
        now: now.addingTimeInterval(0.1),
        hold: hold
    )
    #expect(returned.contains { $0.frame.cardID == 1 } == false)

    let expired = LingeringCard(frame: covered, until: now.addingTimeInterval(-0.1))
    let dropped = CardMotionBoard.update(
        lingering: [expired],
        previous: [arriving, stayed],
        current: [arriving, stayed],
        now: now,
        hold: hold
    )
    #expect(dropped.isEmpty)
    #expect(TableMotion.flightDuration == 0.52)
    #expect(TableMotion.flightHold == 0.70)
}

@MainActor
@Test func automaticHintsDefaultOnAndARequestedHintSurvivesTurningThemOff() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("glass-solitaire-hints-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    #expect(model.profile.automaticHints)
    #expect(model.profile.cardMotion == .overlap)

    var found: (from: Int, to: Int, count: Int)?
    for _ in 0..<40 {
        if let move = model.legalMoves.first(where: { action in
            if case .transfer = action.action { return true }
            return false
        }) {
            if case .transfer(let from, let to, let count) = move.action {
                found = (from, to, count)
                break
            }
        }
        if model.canDealStock {
            model.dealStock()
        } else {
            model.newDeal()
        }
    }
    let move = try #require(found)
    model.selection = CardSelection(pile: move.from, index: 0, count: move.count)
    #expect(model.isDestination(pile: move.to, index: nil))
    model.setAutomaticHints(false)
    #expect(model.selection != nil)
    #expect(model.isDestination(pile: move.to, index: nil) == false)
    model.showHint()
    #expect(model.hintMove != nil)
    #expect(model.game.state.piles.indices.contains { model.isHinted(pile: $0, index: nil) })

    let saved = try GameStore(directory: directory).loadProfile()
    #expect(saved.automaticHints == false)
    #expect(saved.cardMotion == .overlap)
    let written = try GameStore(directory: directory).loadProfile()
    #expect(written.automaticHints == false)
    #expect(written.cardMotion == .overlap)
    let reloaded = AppModel(storeDirectory: directory)
    #expect(reloaded.profile.automaticHints == false)
    #expect(reloaded.profile.cardMotion == .overlap)
    reloaded.setLanguage(.en)
    #expect(reloaded.text("settings.automaticHintsOff") == "Automatic hints off")
    reloaded.setLanguage(.ptBR)
    #expect(reloaded.text("settings.automaticHintsOff") == "Dicas automáticas desligadas")
    #expect(reloaded.text("menu.showGame") == "Mostrar o jogo")
}

@MainActor
@Test func overlapLingersTheCoveredWasteCardAndANewDealClearsIt() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("glass-solitaire-motion-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let fade = AppModel(storeDirectory: directory)
    fade.dealStock()
    fade.dealStock()
    let fadeWaste = try #require(fade.game.state.piles.first { $0.kind == .waste })
    let fadeCovered = try #require(fadeWaste.cards.dropLast().last)
    #expect(fade.lingeringFrames().contains { $0.cardID == fadeCovered.id })

    let overlapDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("glass-solitaire-motion-overlap-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: overlapDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: overlapDirectory) }
    let model = AppModel(storeDirectory: overlapDirectory)
    model.raiseDuration = 0.70
    // Klondike already has an opening waste card. The first draw covers it.
    model.dealStock()
    let waste = try #require(model.game.state.piles.first { $0.kind == .waste })
    let covered = try #require(waste.cards.dropLast().last)
    let lingered = model.lingeringFrames()
    #expect(lingered.map(\.cardID) == [covered.id])
    let drawn = model.layout(in: model.tableArea).cards
    #expect(drawn.contains { $0.cardID == covered.id } == false)
    #expect(drawn.contains { $0.cardID == waste.cards.last?.id } == true)

    model.undo()
    let afterUndo = model.lingeringFrames()
    let stock = try #require(model.game.state.piles.first { $0.kind == .talon })
    let wasteAgain = try #require(model.game.state.piles.first { $0.kind == .waste })
    #expect(afterUndo.count == 1)
    #expect(stock.cards.dropLast().contains { $0.id == afterUndo[0].cardID })
    #expect(model.layout(in: model.tableArea).cards.contains { $0.cardID == wasteAgain.cards.last?.id } == true)

    model.newDeal()
    #expect(model.lingeringFrames().isEmpty)

    model.dealStock()
    #expect(model.lingeringFrames().isEmpty == false)
    model.sweepLingering(at: Date().addingTimeInterval(2))
    #expect(model.lingeringFrames().isEmpty)
}

@MainActor
@Test func catalogLanguageFollowsTheBundleAndCanBePinnedInTests() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-bundle-language-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    let expected = CatalogLanguage.forBundle(Bundle.main.preferredLocalizations, fallback: Locale.preferredLanguages)
    #expect(model.catalogLanguage == expected)
    model.setLanguage(.ptBR)
    #expect(model.catalogLanguage == .ptBR)
    model.setLanguage(.en)
    #expect(model.catalogLanguage == .en)
    model.setLanguage(.system)
    #expect(model.catalogLanguage == expected)
}

@MainActor
@Test func fullscreenHidesAndRestoresToolbarWithPublicChrome() throws {
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    let split = NSSplitViewController()
    let sidebar = NSSplitViewItem(sidebarWithViewController: NSViewController())
    sidebar.viewController.view = NSView(frame: NSRect(x: 0, y: 0, width: 292, height: 800))
    let detail = NSSplitViewItem(viewController: NSViewController())
    detail.viewController.view = NSView(frame: NSRect(x: 0, y: 0, width: 908, height: 800))
    split.addSplitViewItem(sidebar)
    split.addSplitViewItem(detail)
    window.contentViewController = split
    let toolbar = NSToolbar(identifier: "window.fullscreen.chrome")
    window.toolbar = toolbar
    defer {
        window.contentViewController = nil
        window.close()
    }
    // Headless: the window is never ordered front.
    #expect(!window.isVisible)
    let initialSeparator = window.titlebarSeparatorStyle
    let initialTransparent = window.titlebarAppearsTransparent
    let initialItems = split.splitViewItems.map(\.titlebarSeparatorStyle)

    _ = (initialSeparator, initialTransparent, initialItems)
    GameWindowChrome.attach(to: window)
    // Since v1.1.1 the game window has no toolbar in windowed mode or fullscreen.
    #expect(window.toolbar == nil)
    #expect(window.titlebarAppearsTransparent)
    #expect(window.titlebarSeparatorStyle == .none)

    let center = NotificationCenter.default
    center.post(name: NSWindow.willEnterFullScreenNotification, object: window)
    #expect(window.toolbar == nil)
    #expect(window.titlebarSeparatorStyle == .none)
    #expect(window.titlebarAppearsTransparent)
    #expect(split.splitViewItems.allSatisfy { $0.titlebarSeparatorStyle == .none })

    // A sidebar or resize sync while fullscreen keeps the toolbar removed.
    GameWindowChrome.sync(window: window)
    #expect(window.toolbar == nil)

    center.post(name: NSWindow.didExitFullScreenNotification, object: window)
    #expect(window.toolbar == nil)
    #expect(window.titlebarSeparatorStyle == .none)
    #expect(window.titlebarAppearsTransparent)
    #expect(split.splitViewItems.allSatisfy { $0.titlebarSeparatorStyle == .none })
    #expect(!window.isVisible)
}
