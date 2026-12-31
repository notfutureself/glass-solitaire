import AppKit
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@Test func heldCardsStayAboveFlightsAndKeepTheirOwnOrder() {
    #expect(CardStacking.order(z: 1, held: true, flying: false) > CardStacking.order(z: 9_000, held: false, flying: true))
    #expect(CardStacking.order(z: 4, held: true, flying: true) == CardStacking.held + 4)
    #expect(CardStacking.order(z: 2, held: true, flying: false) < CardStacking.order(z: 3, held: true, flying: false))
    #expect(CardStacking.order(z: 8, held: false, flying: true) > CardStacking.order(z: 80, held: false, flying: false))
    #expect(CardStacking.order(z: 2.5, held: false, flying: false) == 2.5)
    #expect(AppModel.standardStatusLifetime == 6)
}

@Test func openingLayoutsStayBelowTheFlightBand() throws {
    for meta in GameCatalog.allMetadata {
        let game = try #require(GameCatalog.make(id: meta.id, dealNumber: 1))
        let geometry = TableGeometry.build(game: game)
        for card in geometry.cards {
            #expect(card.z < CardStacking.flight, "\(meta.id) card \(card.cardID)")
        }
    }
}

@MainActor
@Test func aDragStaysAboveACardThatIsStillFlying() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)
    model.raiseDuration = 0.05
    let position = layeredKlondike()
    model.installGame(position.game)
    model.showStatus("still here")

    let before = model.layout(in: area)
    for card in before.cards {
        #expect(model.stackOrder(for: card) == card.z)
    }
    let five = try #require(before.cards.first { $0.cardID == position.five })
    model.doubleClick(.card(five))
    #expect(model.statusNote == nil)
    let target = model.game.state.piles[position.target]
    #expect(target.cards.last?.id == position.five)

    let flown = model.layout(in: area)
    let fiveAfter = try #require(flown.cards.first { $0.cardID == position.five })
    let resting = try #require(flown.cards.first { $0.cardID == position.restingTop })
    let run = try runFrames(position, in: flown)
    #expect(fiveAfter.z > run[0].z)
    #expect(model.stackOrder(for: fiveAfter) == CardStacking.flight + fiveAfter.z)
    #expect(model.stackOrder(for: fiveAfter) > model.stackOrder(for: resting))

    model.updateDrag(frame: run[0], translation: CGSize(width: 36, height: 18))
    expectRunOnTop(model, run: run, among: flown.cards)
    #expect(model.stackOrder(for: fiveAfter) > model.stackOrder(for: resting))

    // The raise timer runs out while the hand is still down. The pinned flight stays above the table.
    model.sweepRaises(at: .distantFuture)
    expectRunOnTop(model, run: run, among: flown.cards)
    #expect(model.stackOrder(for: fiveAfter) >= CardStacking.flight)
    #expect(model.stackOrder(for: fiveAfter) > model.stackOrder(for: resting))

    model.endDrag(at: CGPoint(x: -1_000, y: -1_000), area: area)
    #expect(model.drag == nil)
    #expect(model.stackOrder(for: fiveAfter) == fiveAfter.z)
    #expect(model.stackOrder(for: resting) == resting.z)
}

@Test func scoreLabelsSpreadWhenTheToolbarHasRoom() {
    let wide = ScoreSpreadLayout.frames(
        widths: [48, 26, 37, 44],
        heights: [16, 16, 16, 16],
        in: CGRect(x: 0, y: 0, width: 600, height: 28)
    )
    #expect(wide.count == 4)
    for pair in zip(wide, wide.dropFirst()) {
        #expect(pair.1.minX - pair.0.maxX >= 28)
    }
    let tight = ScoreSpreadLayout.frames(
        widths: [80, 70, 90, 80],
        heights: [16, 16, 16, 16],
        in: CGRect(x: 0, y: 0, width: 340, height: 28)
    )
    for pair in zip(tight, tight.dropFirst()) {
        let gap = pair.1.minX - pair.0.maxX
        #expect(gap >= 0)
        #expect(gap < 28)
    }
}

@MainActor
@Test func tableMessagesLeaveOnTheirOwnAndWhenThePlayerActs() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    #expect(model.statusLifetime == AppModel.standardStatusLifetime)

    model.showHint()
    #expect(model.statusNote != nil)
    #expect(model.hintMove != nil)
    model.dismissStatus(generation: model.statusGeneration)
    #expect(model.statusNote == nil)
    #expect(model.hintMove == nil)

    model.showStatus("before deal")
    #expect(model.canDealStock)
    model.dealStock()
    #expect(model.statusNote == nil)

    model.showStatus("before new deal")
    model.newDeal()
    #expect(model.statusNote == nil)

    model.showStatus("before restart")
    model.restartDeal()
    #expect(model.statusNote == nil)

    model.showStatus("first")
    let first = model.statusGeneration
    model.showStatus("second")
    model.dismissStatus(generation: first)
    #expect(model.statusNote == "second")
    model.dismissStatus(generation: model.statusGeneration)
    #expect(model.statusNote == nil)

    model.installGame(kingOnlyKlondike())
    model.autoComplete()
    #expect(model.statusNote == model.text("status.nothingToFinish"))
    let shown = model.statusGeneration
    model.showStatus("kept")
    model.dismissStatus(generation: shown)
    #expect(model.statusNote == "kept")
    model.newDeal()
    #expect(model.statusNote == nil)
}

@MainActor
@Test func sidebarStatsAndSavedLanguage() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    // The language now follows the macOS per-app setting. Tests pin it with setLanguage.
    model.setLanguage(.ptBR)
    #expect(model.catalogLanguage == .ptBR)
    model.setLanguage(.en)
    #expect(model.catalogLanguage == .en)
    model.setLanguage(.system)
    #expect(model.languageOverride == nil)

    let cases: [(CGFloat, NavigationSplitViewVisibility, AppLanguage)] = [
        (1700, .all, .en),
        (1700, .detailOnly, .en),
        (1700, .all, .ptBR),
        (1700, .detailOnly, .ptBR),
        (1120, .all, .en),
        (1120, .all, .ptBR)
    ]
    for (width, sidebar, language) in cases {
        model.setLanguage(language)
        model.sidebarPage = .games
        let window = try await host(model, width: width, height: 860, sidebar: sidebar)
        var thrown: Error?
        do {
            let controls = probeControls(in: window)
            let report = "frame \(window.frame) toolbar \(toolbarDump(window))\n\(describe(controls))"
            try expectChrome(model, controls: controls, window: window, sidebarOpen: sidebar == .all, report: report)
            if sidebar == .all {
                try expectSidebar(model, controls: controls, window: window, report: report)
            }
        } catch {
            thrown = error
        }
        window.contentViewController = nil
        window.close()
        for _ in 0..<4 {
            await nextMainTurn()
        }
        if let thrown { throw thrown }
    }
}

@MainActor
@Test func sidebarActionsFollowWhetherTheControlCanBeUsed() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.sidebarPage = .current
    let window = try await host(model, width: 1440, height: 860, sidebar: .all)
    defer {
        window.contentViewController = nil
        window.close()
    }
    #expect(model.canUndo == false)
    #expect(model.canRedo == false)
    window.appearance = NSAppearance(named: .aqua)
    for _ in 0..<4 {
        window.layoutIfNeeded()
        await nextMainTurn()
    }
    let controls = probeControls(in: window)
    let report = toolbarDump(window) + "\n" + describe(controls)
    let hintBox = try #require(marker("sidebar.hint", fallback: model.text("toolbar.hint"), in: controls, window: window), Comment(rawValue: report))
    let undoBox = try #require(marker("sidebar.undo", fallback: model.text("toolbar.undo"), in: controls, window: window), Comment(rawValue: report))
    let redoBox = try #require(marker("sidebar.redo", fallback: model.text("toolbar.redo"), in: controls, window: window), Comment(rawValue: report))
    let action = try #require(buttonChromeSample(prominent: true, enabled: true))
    let chooser = try #require(buttonChromeSample(prominent: false, enabled: true))
    // Since v1.1.2 every enabled sidebar command uses the blue glassProminent style,
    // so a clickable button no longer looks disabled next to the blue sidebar tabs.
    #expect(action.blueShare > 0.5, Comment(rawValue: "action \(action) chooser \(chooser)"))
    // The helper's plain bordered branch stays available and draws without an accent fill.
    #expect(chooser.blueShare < 0.2, Comment(rawValue: "action \(action) chooser \(chooser)"))
    #expect(chooser.chroma < 0.2, Comment(rawValue: "action \(action) chooser \(chooser)"))
    #expect(hintBox.frame.height >= 22, Comment(rawValue: "hint frame \(hintBox.frame)\n\(report)"))
    #expect(abs(hintBox.frame.width - undoBox.frame.width) < 8, Comment(rawValue: report))
    #expect(abs(hintBox.frame.height - undoBox.frame.height) < 8, Comment(rawValue: report))
    #expect(abs(hintBox.frame.height - redoBox.frame.height) < 8, Comment(rawValue: report))

    let previous = try #require(findButton(model.text("deal.previous"), in: window), Comment(rawValue: report))
    let next = try #require(findButton(model.text("deal.next"), in: window), Comment(rawValue: report))
    #expect(previous.isEnabled)
    #expect(next.isEnabled)
    let previousInk = try #require(buttonInk(previous), Comment(rawValue: report))
    #expect(previousInk < 0.35, Comment(rawValue: "previous ink \(previousInk)\n\(report)"))
    #expect(previous.identifier?.rawValue == "sidebar.dealPrevious")
    #expect(next.identifier?.rawValue == "sidebar.dealNext")

    model.dealField = "0"
    model.commitDealField()
    for _ in 0..<4 {
        window.layoutIfNeeded()
        await nextMainTurn()
    }
    let atFloor = toolbarDump(window) + "\n" + describe(probeControls(in: window))
    let held = try #require(findButton(model.text("deal.previous"), in: window), Comment(rawValue: atFloor))
    let forward = try #require(findButton(model.text("deal.next"), in: window), Comment(rawValue: atFloor))
    #expect(held.isEnabled == false)
    #expect(forward.isEnabled)
    let heldInk = try #require(buttonInk(held), Comment(rawValue: atFloor))
    let forwardInk = try #require(buttonInk(forward), Comment(rawValue: atFloor))
    #expect(forwardInk < 0.35, Comment(rawValue: "next ink \(forwardInk)\n\(atFloor)"))
    #expect(forwardInk < heldInk, Comment(rawValue: "next \(forwardInk) previous \(heldInk)\n\(atFloor)"))
    #expect(held.frame.height <= hintBox.frame.height, Comment(rawValue: "deal step \(held.frame) hint \(hintBox.frame)\n\(atFloor)"))

    model.sidebarPage = .games
    for _ in 0..<4 {
        window.layoutIfNeeded()
        await nextMainTurn()
    }
    let games = probeControls(in: window)
    let gamesReport = describe(games)
    let surprise = try #require(marker("sidebar.surprise", fallback: model.text("toolbar.surprise"), in: games, window: window), Comment(rawValue: gamesReport))
    let favorites = try #require(marker("sidebar.favorites", fallback: model.text("browser.favorites"), in: games, window: window), Comment(rawValue: gamesReport))
    #expect(abs(surprise.frame.height - hintBox.frame.height) < 8, Comment(rawValue: "surprise \(surprise.frame) hint \(hintBox.frame)\n\(gamesReport)"))
    #expect(abs(surprise.frame.width - hintBox.frame.width) < 12, Comment(rawValue: gamesReport))
    #expect(surprise.frame.midY > favorites.frame.midY, Comment(rawValue: "surprise \(surprise.frame) favorites \(favorites.frame)\n\(gamesReport)"))
    #expect(abs(surprise.frame.width - favorites.frame.width) < 20, Comment(rawValue: gamesReport))
}

@MainActor
private func switches(in window: NSWindow) -> [NSSwitch] {
    var result: [NSSwitch] = []
    func walk(_ view: NSView) {
        if let toggle = view as? NSSwitch { result.append(toggle) }
        for subview in view.subviews { walk(subview) }
    }
    if let content = window.contentView { walk(content) }
    return result
}

/// The sidebar no longer has a Settings page. Sound and automatic hints are switches in the
/// Settings window (⌘,), opened from the Glass Solitaire menu.
@MainActor
@Test func settingsSwitchesKeepSoundAndAutomaticHints() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    #expect(model.profile.soundEnabled)
    #expect(model.profile.automaticHints)
    model.setLanguage(.en)
    let window = try await host(model, width: 1440, height: 860, sidebar: .all)
    defer {
        window.contentViewController = nil
        window.close()
    }
    let report = describe(probeControls(in: window))
    // The sidebar has no gear: Settings open from Glass Solitaire > Ajustes… (⌘,).
    #expect(marker("sidebar.openSettings", fallback: model.text("settings.openWindow"), in: probeControls(in: window), window: window) == nil, Comment(rawValue: report))
    #expect(marker("sidebar.sound", fallback: model.text("toolbar.sound"), in: probeControls(in: window), window: window) == nil, Comment(rawValue: report))
    #expect(marker("sidebar.automaticHints", fallback: model.text("settings.automaticHints"), in: probeControls(in: window), window: window) == nil, Comment(rawValue: report))

    let general = hostPanel(GeneralSettingsTab(model: model), width: 560, height: 520)
    defer { general.contentViewController = nil; general.close() }
    let sound = hostPanel(SoundSettingsTab(model: model), width: 560, height: 520)
    defer { sound.contentViewController = nil; sound.close() }
    for _ in 0..<4 { await nextMainTurn() }
    // The Play section ends with the automatic auto-complete switch, and direct-download builds
    // also end with the automatic update-check switch, so the automatic hints switch sits before both.
    let generalSwitches = switches(in: general)
    let trailingSwitches = 1 + (model.updateChecksSupported ? 1 : 0)
    let hintsIndex = generalSwitches.count - 1 - trailingSwitches
    let hintsSwitch = try #require(hintsIndex >= 0 && hintsIndex < generalSwitches.count ? generalSwitches[hintsIndex] : nil, Comment(rawValue: describe(probeControls(in: general))))
    let soundSwitch = try #require(switches(in: sound).first, Comment(rawValue: describe(probeControls(in: sound))))
    #expect(soundSwitch.state == .on)
    #expect(hintsSwitch.state == .on)

    soundSwitch.performClick(nil)
    for _ in 0..<4 { await nextMainTurn() }
    #expect(model.profile.soundEnabled == false)
    #expect(try GameStore(directory: directory).loadProfile().soundEnabled == false)
    #expect(model.profile.automaticHints)

    hintsSwitch.performClick(nil)
    for _ in 0..<4 { await nextMainTurn() }
    #expect(model.profile.automaticHints == false)
    #expect(try GameStore(directory: directory).loadProfile().automaticHints == false)
    #expect(try GameStore(directory: directory).loadProfile().soundEnabled == false)

    soundSwitch.performClick(nil)
    hintsSwitch.performClick(nil)
    for _ in 0..<4 { await nextMainTurn() }
    let saved = try GameStore(directory: directory).loadProfile()
    #expect(saved.soundEnabled)
    #expect(saved.automaticHints)
    #expect(soundSwitch.state == .on)
    #expect(hintsSwitch.state == .on)

    model.setLanguage(.ptBR)
    for _ in 0..<4 { await nextMainTurn() }
    #expect(model.text("settings.automaticHints") == "Dicas automáticas")
    #expect(model.text("settings.openWindow") == "Ajustes… (⌘,)")
    #expect(try GameStore(directory: directory).loadProfile().soundEnabled)
    #expect(try GameStore(directory: directory).loadProfile().automaticHints)
}

@MainActor
@Test func hintMessageIsMilkyLargeAndCentered() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    #expect(TableStatusChrome.fontSize >= 20)
    #expect(TableStatusChrome.fillOpacity >= 0.9)
    #expect(TableStatusChrome.fillOpacity > 0.28)
    #expect(TableStatusChrome.alignment == .center)
    #expect(AppModel.standardStatusLifetime == 6)
    let onFelt = contrast(
        foreground: (TableStatusChrome.textRed, TableStatusChrome.textGreen, TableStatusChrome.textBlue),
        background: composite(
            fill: (TableStatusChrome.fillRed, TableStatusChrome.fillGreen, TableStatusChrome.fillBlue),
            opacity: TableStatusChrome.fillOpacity,
            over: (0.04, 0.33, 0.22)
        )
    )
    let onCard = contrast(
        foreground: (TableStatusChrome.textRed, TableStatusChrome.textGreen, TableStatusChrome.textBlue),
        background: composite(
            fill: (TableStatusChrome.fillRed, TableStatusChrome.fillGreen, TableStatusChrome.fillBlue),
            opacity: TableStatusChrome.fillOpacity,
            over: (1, 1, 1)
        )
    )
    #expect(onFelt > 7)
    #expect(onCard > 7)

    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.statusLifetime = 600
    model.sidebarPage = .current
    model.showHint()
    let note = try #require(model.statusNote)
    let window = try await host(model, width: 1440, height: 860, sidebar: .all)
    defer {
        window.contentViewController = nil
        window.close()
    }
    window.appearance = NSAppearance(named: .darkAqua)
    var controls: [ProbeControl] = []
    var report = ""
    var foundStatus: ProbeControl?
    var lastStatusFrame = NSRect.zero
    var stableStatusFrames = 0
    for _ in 0..<40 {
        window.layoutIfNeeded()
        await nextMainTurn()
        controls = probeControls(in: window)
        report = describe(controls)
        guard let found = marker("table.status", fallback: note, in: controls, window: window) else {
            stableStatusFrames = 0
            continue
        }
        if found.frame == lastStatusFrame {
            stableStatusFrames += 1
        } else {
            lastStatusFrame = found.frame
            stableStatusFrames = 0
        }
        foundStatus = found
        if stableStatusFrames >= 2 { break }
    }
    let status = try #require(foundStatus, Comment(rawValue: report))
    let content = try #require(window.contentView)
    let bounds = content.convert(content.bounds, to: nil)
    let centerDistance = abs(status.frame.midY - bounds.midY)
    #expect(centerDistance < bounds.height * 0.2, Comment(rawValue: "status \(status.frame) bounds \(bounds)\n\(report)"))
    #expect(bounds.maxY - status.frame.midY > 140, Comment(rawValue: "status \(status.frame) bounds \(bounds)\n\(report)"))
    if let tabs = marker("sidebar.tabs", fallback: model.text("sidebar.games"), in: controls, window: window) {
        #expect(status.frame.midX > tabs.frame.maxX, Comment(rawValue: "status \(status.frame) tabs \(tabs.frame)\n\(report)"))
        let detailMid = (tabs.frame.maxX + bounds.maxX) / 2
        #expect(abs(status.frame.midX - detailMid) < 100, Comment(rawValue: "status \(status.frame) detail mid \(detailMid)\n\(report)"))
    }
    let plate = try #require(await renderedPlate(of: note, appearance: .darkAqua), Comment(rawValue: report))
    // Review 25c: in dark appearance the Liquid Glass plate is gray, lighter than the surround, not the old milky plate.
    #expect(plate.darkFraction > 0.01, Comment(rawValue: "dark appearance plate \(plate)"))
    #expect(plate.lightFraction < 0.45, Comment(rawValue: "dark appearance plate \(plate)"))
    let lightPlate = try #require(await renderedPlate(of: note, appearance: .aqua))
    #expect(lightPlate.lightFraction > 0.45)
    #expect(lightPlate.darkFraction > 0.01)

    model.setLanguage(.en)
    model.showRules = true
    let rulesHost = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 400, height: 420),
        styleMask: [.titled, .closable],
        backing: .buffered,
        defer: false
    )
    rulesHost.isReleasedWhenClosed = false
    rulesHost.alphaValue = 0
    rulesHost.contentViewController = NSHostingController(
        rootView: RulesPopover(model: model, meta: model.rulesMetadata)
    )
    rulesHost.orderFrontRegardless()
    for _ in 0..<4 {
        rulesHost.layoutIfNeeded()
        await nextMainTurn()
    }
    let rulesReport = describe(probeControls(in: rulesHost))
    let doneBox = try #require(marker("rules.done", fallback: "Done", in: probeControls(in: rulesHost), window: rulesHost), Comment(rawValue: rulesReport))
    #expect(doneBox.frame.width > 40, Comment(rawValue: rulesReport))
    #expect(doneBox.frame.height >= 20, Comment(rawValue: rulesReport))
    #expect(model.text("stats.done") == "Done")
    let doneChrome = try #require(buttonChromeSample(prominent: true, enabled: true))
    // HIG pass: the prominent sidebar chrome is the accent glassProminent style.
    #expect(doneChrome.blueShare > 0.5, Comment(rawValue: "done \(doneChrome)"))
    model.setLanguage(.ptBR)
    #expect(model.text("stats.done") == "OK")
    rulesHost.contentViewController = nil
    rulesHost.close()
}

@MainActor
@Test func favoritesFilterIsASegmentedControl() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.setLanguage(.en)
    model.sidebarPage = .games
    let current = model.game.metadata.id
    model.toggleFavorite(current)
    #expect(model.favoritesOnly == false)
    let window = try await host(model, width: 1440, height: 860, sidebar: .all)
    defer {
        window.contentViewController = nil
        window.close()
    }
    let report = describe(probeControls(in: window))
    let filter = try #require(segmentedFavorites(in: window), Comment(rawValue: report))
    #expect(filter.segmentCount == 2, Comment(rawValue: report))
    #expect(filter.label(forSegment: 0) == model.text("browser.allGames"))
    #expect(filter.label(forSegment: 1) == model.text("browser.favorites"))
    #expect(filter.selectedSegment == 0)
    let controls = probeControls(in: window)
    let surprise = try #require(marker("sidebar.surprise", fallback: model.text("toolbar.surprise"), in: controls, window: window), Comment(rawValue: report))
    let favorites = try #require(marker("sidebar.favorites", fallback: model.text("browser.favorites"), in: controls, window: window), Comment(rawValue: report))
    #expect(surprise.frame.midY > favorites.frame.midY, Comment(rawValue: report))
    #expect(abs(surprise.frame.minX - favorites.frame.minX) < 16, Comment(rawValue: report))
    #expect(abs(surprise.frame.width - favorites.frame.width) < 24, Comment(rawValue: report))
    let allCount = model.visibleGames.count
    #expect(allCount > 1)

    selectFavoriteSegment(filter, index: 1)
    for _ in 0..<4 {
        window.layoutIfNeeded()
        await nextMainTurn()
    }
    #expect(model.favoritesOnly == true)
    #expect(filter.selectedSegment == 1)
    #expect(model.visibleGames.allSatisfy { model.profile.isFavorite($0.id) })
    #expect(model.visibleGames.contains { $0.id == current })
    model.setLanguage(.en)
    #expect(model.favoritesOnly == true)
    #expect(try GameStore(directory: directory).loadProfile().isFavorite(current))
    let reloaded = AppModel(storeDirectory: directory)
    #expect(reloaded.favoritesOnly == false)

    selectFavoriteSegment(filter, index: 0)
    for _ in 0..<4 {
        window.layoutIfNeeded()
        await nextMainTurn()
    }
    #expect(model.favoritesOnly == false)
    #expect(model.visibleGames.count == allCount)

    model.setLanguage(.ptBR)
    for _ in 0..<4 {
        window.layoutIfNeeded()
        await nextMainTurn()
    }
    #expect(filter.label(forSegment: 0) == "Todos os jogos")
    #expect(filter.label(forSegment: 1) == "Favoritos")
    #expect(model.text("browser.allGames") == "Todos os jogos")
}

@MainActor
@Test func statisticsDoneSitsOnTheRightAndStaysBlue() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.setLanguage(.en)
    let rulesHost = hostPanel(RulesPopover(model: model, meta: model.rulesMetadata), width: 400, height: 420)
    defer {
        rulesHost.contentViewController = nil
        rulesHost.close()
    }
    for _ in 0..<4 {
        rulesHost.layoutIfNeeded()
        await nextMainTurn()
    }
    let rulesReport = describe(probeControls(in: rulesHost))
    let rulesDone = try #require(marker("rules.done", fallback: "Done", in: probeControls(in: rulesHost), window: rulesHost), Comment(rawValue: rulesReport))
    let rulesBounds = try #require(rulesHost.contentView).convert(rulesHost.contentView!.bounds, to: nil)
    #expect(rulesDone.frame.midX > rulesBounds.midX, Comment(rawValue: "rules \(rulesDone.frame) bounds \(rulesBounds)\n\(rulesReport)"))

    model.showStats = true
    let statsHost = hostPanel(StatsSheet(model: model), width: 860, height: 520)
    defer {
        statsHost.contentViewController = nil
        statsHost.close()
    }
    statsHost.setContentSize(NSSize(width: 860, height: 520))
    for _ in 0..<8 {
        statsHost.layoutIfNeeded()
        statsHost.contentView?.layoutSubtreeIfNeeded()
        await nextMainTurn()
    }
    let statsReport = describe(probeControls(in: statsHost)) + "\n" + toolbarDump(statsHost)
    let statsDone = try #require(marker("stats.done", fallback: "Done", in: probeControls(in: statsHost), window: statsHost), Comment(rawValue: statsReport))
    let statsBounds = try #require(statsHost.contentView).convert(statsHost.contentView!.bounds, to: nil)
    #expect(statsDone.frame.midX > statsBounds.midX, Comment(rawValue: "stats \(statsDone.frame) bounds \(statsBounds)\n\(statsReport)"))
    #expect(statsDone.frame.maxX > statsBounds.maxX - 180, Comment(rawValue: statsReport))
    // The prominent bezel is drawn by SwiftUI, so a window bitmap misses it. Render the sheet.
    let english = try #require(renderStatsSheet(model), Comment(rawValue: statsReport))
    let englishInk = cornerInk(english)
    #expect(englishInk.rightBlue > 0.08, Comment(rawValue: "\(englishInk)"))
    #expect(englishInk.rightBlue > englishInk.leftBlue + 0.04, Comment(rawValue: "\(englishInk)"))
    statsHost.makeKeyAndOrderFront(nil)
    let cancel = try #require(cancelKey(for: statsHost))
    _ = statsHost.performKeyEquivalent(with: cancel)
    for _ in 0..<4 {
        statsHost.layoutIfNeeded()
        await nextMainTurn()
    }
    #expect(model.showStats == false, Comment(rawValue: statsReport))
    model.showStats = true
    model.setLanguage(.ptBR)
    for _ in 0..<6 {
        statsHost.layoutIfNeeded()
        await nextMainTurn()
    }
    #expect(model.text("stats.done") == "OK")
    let portuguese = try #require(renderStatsSheet(model))
    #expect(rightBandDiffers(english, portuguese), Comment(rawValue: "The Done label should become OK"))
    #expect(marker("stats.done", fallback: "OK", in: probeControls(in: statsHost), window: statsHost) != nil)
}

@MainActor
@Test func longGameNamesStayClearOfTheScore() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    if let long = GameCatalog.make(id: "klondike-draw3", dealNumber: 1) {
        model.installGame(long)
    }
    #expect(model.game.metadata.id == "klondike-draw3")
    let cases: [(CGFloat, NavigationSplitViewVisibility, AppLanguage, Bool)] = [
        (1440, .detailOnly, .en, true),
        (1440, .all, .ptBR, false),
        (1120, .all, .ptBR, false),
        (1120, .detailOnly, .en, false)
    ]
    for (width, sidebar, language, _) in cases {
        model.setLanguage(language)
        model.sidebarPage = .games
        let window = try await host(model, width: width, height: 860, sidebar: sidebar)
        var thrown: Error?
        do {
            let controls = probeControls(in: window)
            let report = "frame \(window.frame) toolbar \(toolbarDump(window))\n\(describe(controls))"
            try expectGameTitleClear(model, controls: controls, window: window, sidebarOpen: sidebar == .all, report: report)
        } catch {
            thrown = error
        }
        window.contentViewController = nil
        window.close()
        for _ in 0..<4 {
            await nextMainTurn()
        }
        if let thrown { throw thrown }
    }
}

@MainActor
private func expectRunOnTop(_ model: AppModel, run: [CardFrame], among cards: [CardFrame]) {
    let held = cards.filter { model.isDragged($0) }
    #expect(held.map(\.cardID).sorted() == run.map(\.cardID).sorted())
    let ordered = held.sorted { $0.index < $1.index }
    for pair in zip(ordered, ordered.dropFirst()) {
        #expect(model.stackOrder(for: pair.0) < model.stackOrder(for: pair.1))
    }
    for hand in held {
        for other in cards where !model.isDragged(other) {
            #expect(model.stackOrder(for: hand) > model.stackOrder(for: other))
        }
    }
}

@MainActor
private func expectChrome(
    _ model: AppModel,
    controls: [ProbeControl],
    window: NSWindow,
    sidebarOpen: Bool,
    report: String
) throws {
    try expectSidebarButton(model, window: window, report: report)
    GameWindowChrome.sync(window: window)
    // Since v1.1.1 the window has no toolbar and no top bar: the title is hidden and the
    // title bar is transparent, with the traffic lights placed as in Finder.
    #expect(window.toolbar == nil, Comment(rawValue: report))
    #expect(window.titlebarAppearsTransparent, Comment(rawValue: report))
    try expectGameTitleClear(model, controls: controls, window: window, sidebarOpen: sidebarOpen, report: report)
    if sidebarOpen {
        let languageLabels = [
            model.text("language.menu"),
            model.text("language.system"),
            model.text("language.english"),
            model.text("language.portuguese")
        ]
        let onScreen = controls.filter { onScreen($0, window: window) }
        #expect(onScreen.allSatisfy { languageLabels.contains($0.label) == false }, Comment(rawValue: report))
    }
    expectNoFloatingBlock(controls: controls, report: report)
}

/// Review 25g: the sidebar button is the system toggle NavigationSplitView puts in the toolbar.
/// The old titlebar accessory and the floating button on the table are not installed.
@MainActor
private func expectSidebarButton(_ model: AppModel, window: NSWindow, report: String) throws {
    let gameLabels = [
        model.text("toolbar.newDeal"),
        model.text("toolbar.restartDeal"),
        model.text("toolbar.undo"),
        model.text("toolbar.redo"),
        model.text("toolbar.hint"),
        model.text("toolbar.rules"),
        model.text("toolbar.cardset"),
        model.text("toolbar.table")
    ]
    _ = gameLabels
    // Since v1.1.1 the window has no toolbar. The sidebar toggle is the standalone round
    // button at the bottom left, marked together with the status pill as table.statusPill.
    #expect(window.toolbar == nil, Comment(rawValue: report))
    let controls = probeControls(in: window)
    let marker = try #require(controls.first { $0.identifier == "table.statusPill" }, Comment(rawValue: "bottom-left sidebar button and status pill missing\n\(report)"))
    let content = try #require(window.contentView)
    let bounds = content.convert(content.bounds, to: nil)
    #expect(abs(marker.frame.height - 44) <= 2, Comment(rawValue: "bottom controls \(marker.frame)\n\(report)"))
    #expect(marker.frame.minY - bounds.minY < 40, Comment(rawValue: "bottom controls \(marker.frame) bounds \(bounds)\n\(report)"))
    // Round 44 pt button + 10 pt gap + the status pill.
    #expect(marker.frame.width > 44 + 10 + 44, Comment(rawValue: "bottom controls \(marker.frame)\n\(report)"))
}

/// The view of the toolbar item whose identifier is the split view's sidebar toggle.
@MainActor
func systemSidebarToggle(in window: NSWindow) -> NSView? {
    guard let toolbar = window.toolbar, toolbar.isVisible else { return nil }
    for item in toolbar.items where item.itemIdentifier.rawValue.localizedCaseInsensitiveContains("toggleSidebar") {
        guard let view = item.view, view.isHidden == false, view.alphaValue > 0.05 else { continue }
        let frame = view.convert(view.bounds, to: nil)
        if frame.width > 8, frame.height > 8 { return view }
    }
    return nil
}

@MainActor
private func sidebarOpen(_ window: NSWindow) -> Bool {
    TableColumnSpan.sidebarIsHidden(in: window) == false
}

/// The native toolbar title is the game name and the subtitle under it holds the four stats.
/// Neither the old pills nor a PySol title remain.
@MainActor
private func expectGameTitleClear(
    _ model: AppModel,
    controls: [ProbeControl],
    window: NSWindow,
    sidebarOpen: Bool,
    report: String
) throws {
    _ = sidebarOpen
    let titleName = model.gameTitle(model.game.metadata)
    #expect(window.title == titleName, Comment(rawValue: "window title \(window.title)\n\(report)"))
    // Since v1.1.1 the game name and the live stats are drawn in the bottom-left status pill,
    // and the window title stays hidden (it still names the window in the Window menu).
    #expect(window.titleVisibility == .hidden, Comment(rawValue: report))
    #expect(window.toolbar == nil, Comment(rawValue: report))
    let pill = try #require(controls.first { $0.identifier == "table.statusPill" }, Comment(rawValue: "status pill missing\n\(report)"))
    let content = try #require(window.contentView)
    let bounds = content.convert(content.bounds, to: nil)
    #expect(pill.frame.minY - bounds.minY < 40, Comment(rawValue: "status pill \(pill.frame) bounds \(bounds)\n\(report)"))
    #expect(!model.toolbarStatsSubtitle.isEmpty, Comment(rawValue: report))
    let appTitle = model.text("app.title")
    #expect(toolbarTexts(in: window).contains(appTitle) == false || appTitle == titleName, Comment(rawValue: report))
    #expect(controls.contains { $0.identifier == "toolbar.gameTitle" || $0.identifier.hasPrefix("stat.") } == false, Comment(rawValue: report))
}

@MainActor
private func toolbarText(_ text: String, in window: NSWindow) -> CGRect? {
    toolbarTextFields(in: window).first { $0.0 == text && $0.1.width > 4 }?.1
}

@MainActor
private func toolbarTexts(in window: NSWindow) -> [String] {
    toolbarTextFields(in: window).filter { $0.1.width > 4 && $0.1.height > 4 }.map(\.0)
}

@MainActor
private func toolbarTextFields(in window: NSWindow) -> [(String, CGRect)] {
    var found: [(String, CGRect)] = []
    func walk(_ view: NSView, inToolbar: Bool) {
        let inside = inToolbar || String(describing: type(of: view)) == "NSToolbarView"
        if inside, let field = view as? NSTextField, !field.stringValue.isEmpty, !field.isHidden {
            found.append((field.stringValue, field.convert(field.bounds, to: nil)))
        }
        for sub in view.subviews { walk(sub, inToolbar: inside) }
    }
    if let root = window.contentView?.superview { walk(root, inToolbar: false) }
    return found
}

@MainActor
private func sidebarToggleFrame(_ window: NSWindow) -> CGRect? {
    for item in window.toolbar?.items ?? [] where item.itemIdentifier.rawValue.contains("toggleSidebar") {
        if let view = item.view { return view.convert(view.bounds, to: nil) }
    }
    return nil
}

/// The old floating stats block on the table is gone, with the sidebar open or hidden.
@MainActor
private func expectNoFloatingBlock(controls: [ProbeControl], report: String) {
    #expect(controls.contains { $0.identifier.hasPrefix("float.") } == false, Comment(rawValue: report))
}

@MainActor
private func expectSidebar(_ model: AppModel, controls: [ProbeControl], window: NSWindow, report: String) throws {
    let surprise = try #require(marker("sidebar.surprise", fallback: model.text("toolbar.surprise"), in: controls, window: window), Comment(rawValue: report))
    let favorites = try #require(marker("sidebar.favorites", fallback: model.text("browser.favorites"), in: controls, window: window), Comment(rawValue: report))
    #expect(abs(surprise.frame.width - favorites.frame.width) < 20, Comment(rawValue: report))
    #expect(abs(surprise.frame.minX - favorites.frame.minX) < 8, Comment(rawValue: report))
    #expect(surprise.frame.midY > favorites.frame.midY, Comment(rawValue: "surprise \(surprise.frame) favorites \(favorites.frame)\n\(report)"))
    #expect(abs(surprise.frame.midX - favorites.frame.midX) < 8, Comment(rawValue: report))
    // The game name and stats moved to the toolbar, so the sidebar starts at the tabs.
    #expect(controls.contains { $0.identifier == "sidebar.gameTitle" } == false, Comment(rawValue: report))
    let tabs = try #require(marker("sidebar.tabs", fallback: model.text("sidebar.games"), in: controls, window: window), Comment(rawValue: report))
    #expect(tabs.frame.midY > surprise.frame.midY, Comment(rawValue: "tabs \(tabs.frame) surprise \(surprise.frame)\n\(report)"))
}

@MainActor
private func host(_ model: AppModel, width: CGFloat, height: CGFloat, sidebar: NavigationSplitViewVisibility) async throws -> NSWindow {
    let window = NSWindow(
        contentRect: NSRect(x: 40, y: 80, width: width, height: height),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.ignoresMouseEvents = true
    window.alphaValue = 0
    window.appearance = NSAppearance(named: .aqua)
    model.columnVisibility = sidebar
    window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
    window.setContentSize(NSSize(width: width, height: height))
    window.orderFrontRegardless()
    // One main-queue turn lays the toolbar out. A nested RunLoop.run lets other tests re-enter AppKit.
    for _ in 0..<8 {
        window.layoutIfNeeded()
        await nextMainTurn()
    }
    return window
}

@MainActor
private func nextMainTurn() async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        DispatchQueue.main.async {
            continuation.resume()
        }
    }
}

private struct ProbeControl {
    var label: String
    var identifier: String
    var frame: NSRect
    var isButton: Bool
    var isField: Bool
}

@MainActor
private func probeControls(in window: NSWindow) -> [ProbeControl] {
    var found: [ProbeControl] = []
    var seen = Set<ObjectIdentifier>()
    func walk(_ view: NSView) {
        guard seen.insert(ObjectIdentifier(view)).inserted else { return }
        let frame = view.convert(view.bounds, to: nil)
        let label = controlLabel(view)
        let identifier = view.identifier?.rawValue ?? ""
        let marked = identifier.hasPrefix("stat.") || identifier.hasPrefix("stats.") || identifier.hasPrefix("sidebar.") || identifier.hasPrefix("float.") || identifier.hasPrefix("toolbar.") || identifier.hasPrefix("card.") || identifier.hasPrefix("table.") || identifier.hasPrefix("rules.")
        if marked || (!label.isEmpty && frame.width > 1 && frame.height > 1) {
            found.append(ProbeControl(
                label: label,
                identifier: identifier,
                frame: frame,
                isButton: view is NSButton,
                isField: view is NSTextField
            ))
        }
        for subview in view.subviews {
            walk(subview)
        }
    }
    if let content = window.contentView {
        walk(content)
        var ancestor = content.superview
        while let view = ancestor {
            walk(view)
            ancestor = view.superview
        }
    }
    if let toolbar = window.toolbar {
        for item in toolbar.items {
            if let view = item.view {
                walk(view)
            }
        }
    }
    return found
}

@MainActor
private func controlLabel(_ view: NSView) -> String {
    if let button = view as? NSButton, !button.title.isEmpty {
        return button.title
    }
    if let field = view as? NSTextField, !(view is NSTextView), !field.stringValue.isEmpty {
        return field.stringValue
    }
    if let label = view.accessibilityLabel(), !label.isEmpty {
        return label
    }
    return ""
}

@MainActor
private func hostPanel<Content: View>(_ root: Content, width: CGFloat, height: CGFloat) -> NSWindow {
    let window = NSWindow(
        contentRect: NSRect(x: 80, y: 80, width: width, height: height),
        styleMask: [.titled, .closable, .resizable],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.alphaValue = 0
    window.contentViewController = NSHostingController(rootView: root)
    window.orderFrontRegardless()
    window.layoutIfNeeded()
    return window
}

@MainActor
private func segmentedFavorites(in window: NSWindow) -> NSSegmentedControl? {
    guard let content = window.contentView else { return nil }
    let names = ["All games", "Favorites", "Todos os jogos", "Favoritos"]
    var found: NSSegmentedControl?
    func walk(_ view: NSView) {
        if let control = view as? NSSegmentedControl, control.segmentCount == 2 {
            let labels = (0..<control.segmentCount).compactMap { control.label(forSegment: $0) }
            if labels.contains(where: { names.contains($0) }) || control.identifier?.rawValue == "sidebar.favorites.filter" {
                found = control
            }
        }
        for subview in view.subviews { walk(subview) }
    }
    walk(content)
    if found == nil, let toolbar = window.toolbar {
        for item in toolbar.items {
            if let view = item.view { walk(view) }
        }
    }
    return found
}

@MainActor
private func selectFavoriteSegment(_ control: NSSegmentedControl, index: Int) {
    control.selectedSegment = index
    control.sendAction(control.action, to: control.target)
}

@MainActor
private func buttonInkSample(_ button: NSButton) -> ChromeSample? {
    let bounds = button.bounds
    guard bounds.width > 8, bounds.height > 8,
          let rep = button.bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
    button.cacheDisplay(in: bounds, to: rep)
    var chroma = 0.0
    var accent = 0
    var counted = 0
    var red = 0.0
    var green = 0.0
    var blue = 0.0
    for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
        for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
            guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            guard color.alphaComponent > 0.2 else { continue }
            counted += 1
            red += color.redComponent
            green += color.greenComponent
            blue += color.blueComponent
            let high = max(color.redComponent, color.greenComponent, color.blueComponent)
            let low = min(color.redComponent, color.greenComponent, color.blueComponent)
            chroma += high - low
            if color.blueComponent > color.redComponent + 0.08, color.blueComponent > color.greenComponent, color.blueComponent > 0.25 {
                accent += 1
            }
        }
    }
    guard counted > 8 else { return nil }
    let count = CGFloat(counted)
    return ChromeSample(
        chroma: chroma / count,
        blueShare: CGFloat(accent) / count,
        red: red / count,
        green: green / count,
        blue: blue / count
    )
}

@MainActor
private func findButton(_ title: String, in window: NSWindow) -> NSButton? {
    var found: NSButton?
    func walk(_ view: NSView) {
        if let button = view as? NSButton, button.title == title || button.accessibilityLabel() == title {
            let frame = button.convert(button.bounds, to: nil)
            if frame.width > 8, frame.height > 8 {
                found = button
            }
        }
        for subview in view.subviews { walk(subview) }
    }
    if let content = window.contentView { walk(content) }
    if found == nil, let toolbar = window.toolbar {
        for item in toolbar.items {
            if let view = item.view { walk(view) }
        }
    }
    return found
}

private struct ChromeSample: CustomStringConvertible {
    var chroma: CGFloat
    var blueShare: CGFloat
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat

    var description: String {
        String(format: "chroma=%.2f blue=%.2f rgb=%.2f,%.2f,%.2f", chroma, blueShare, red, green, blue)
    }
}

/// The sidebar button chrome, drawn on its own so the accent fill can be measured.
/// A window snapshot does not include SwiftUI bezels.
@MainActor
private func buttonChromeSample(prominent: Bool, enabled: Bool) -> ChromeSample? {
    let renderer = ImageRenderer(
        content: Button("Sample") {}
            .sidebarButtonChrome(prominent: prominent)
            .disabled(!enabled)
            .frame(width: 220)
            .padding(8)
    )
    renderer.scale = 2
    renderer.proposedSize = ProposedViewSize(width: 236, height: 64)
    guard let image = renderer.cgImage else { return nil }
    let rep = NSBitmapImageRep(cgImage: image)
    var chroma = 0.0
    var red = 0.0
    var green = 0.0
    var blue = 0.0
    var accent = 0
    var counted = 0
    for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
        for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
            guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            guard color.alphaComponent > 0.15 else { continue }
            counted += 1
            red += color.redComponent
            green += color.greenComponent
            blue += color.blueComponent
            let high = max(color.redComponent, color.greenComponent, color.blueComponent)
            let low = min(color.redComponent, color.greenComponent, color.blueComponent)
            chroma += high - low
            if color.blueComponent > color.redComponent + 0.08, color.blueComponent > color.greenComponent, color.blueComponent > 0.32 {
                accent += 1
            }
        }
    }
    guard counted > 8 else { return nil }
    let count = CGFloat(counted)
    return ChromeSample(
        chroma: chroma / count,
        blueShare: CGFloat(accent) / count,
        red: red / count,
        green: green / count,
        blue: blue / count
    )
}

@MainActor
private func accentIsBlue() -> Bool {
    var color: NSColor?
    NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
        color = NSColor.controlAccentColor.usingColorSpace(.sRGB)
    }
    guard let color else { return false }
    return color.blueComponent > color.redComponent + 0.05 && color.blueComponent > color.greenComponent
}

@MainActor
private func findSwitch(marker: String, in window: NSWindow) -> NSSwitch? {
    guard let content = window.contentView else { return nil }
    var marked: NSView?
    var switches: [NSSwitch] = []
    func walk(_ view: NSView) {
        if marked == nil, view.identifier?.rawValue == marker {
            marked = view
        }
        if let toggle = view as? NSSwitch {
            switches.append(toggle)
        }
        for subview in view.subviews { walk(subview) }
    }
    walk(content)
    guard let marked else { return nil }
    let row = marked.convert(marked.bounds, to: nil)
    return switches.min { lhs, rhs in
        let left = lhs.convert(lhs.bounds, to: nil)
        let right = rhs.convert(rhs.bounds, to: nil)
        let leftDistance = abs(left.midY - row.midY) + (row.intersects(left) ? 0 : 10_000)
        let rightDistance = abs(right.midY - row.midY) + (row.intersects(right) ? 0 : 10_000)
        return leftDistance < rightDistance
    }
}

private struct PlateReading {
    var lightFraction: CGFloat
    var darkFraction: CGFloat
}

@MainActor
private func renderedPlate(of text: String, appearance: NSAppearance.Name) async -> PlateReading? {
    let host = NSHostingView(
        rootView: TableStatusMessage(text: text)
            .frame(width: 520, height: 180)
    )
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 520, height: 180),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.alphaValue = 1
    window.appearance = NSAppearance(named: appearance)
    window.contentView = host
    window.orderFrontRegardless()
    // Liquid Glass is drawn by the compositor, so cacheDisplay leaves it empty.
    // Wait until the window image has enough plate pixels, then until two readings agree.
    var reading: PlateReading?
    typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    let capture: Capture? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
            return nil
        }
        return unsafeBitCast(symbol, to: Capture.self)
    }()
    for _ in 0..<30 {
        window.layoutIfNeeded()
        host.layoutSubtreeIfNeeded()
        await nextMainTurn()
        guard host.bounds.width > 1,
              let capture,
              let image = capture(.null, 1 << 3, UInt32(window.windowNumber), 1 | 8)?.takeUnretainedValue() else {
            continue
        }
        let plateRep = NSBitmapImageRep(cgImage: image)
        var light = 0
        var dark = 0
        var counted = 0
        for y in stride(from: 0, to: plateRep.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: plateRep.pixelsWide, by: 2) {
                guard let color = plateRep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                // Liquid Glass is translucent, so count pixels that are only partly opaque.
                guard color.alphaComponent > 0.08 else { continue }
                counted += 1
                let luma = (color.redComponent + color.greenComponent + color.blueComponent) / 3
                if luma > 0.75 { light += 1 }
                if luma < 0.30 { dark += 1 }
            }
        }
        guard counted > 40 else { continue }
        let next = PlateReading(
            lightFraction: CGFloat(light) / CGFloat(counted),
            darkFraction: CGFloat(dark) / CGFloat(counted)
        )
        if let previous = reading,
           abs(previous.lightFraction - next.lightFraction) < 0.02,
           abs(previous.darkFraction - next.darkFraction) < 0.02 {
            reading = next
            break
        }
        reading = next
    }
    window.contentView = nil
    window.close()
    return reading
}

private func composite(
    fill: (CGFloat, CGFloat, CGFloat),
    opacity: CGFloat,
    over background: (CGFloat, CGFloat, CGFloat)
) -> (CGFloat, CGFloat, CGFloat) {
    let mix = { (front: CGFloat, back: CGFloat) -> CGFloat in
        front * opacity + back * (1 - opacity)
    }
    return (mix(fill.0, background.0), mix(fill.1, background.1), mix(fill.2, background.2))
}

private func contrast(
    foreground: (CGFloat, CGFloat, CGFloat),
    background: (CGFloat, CGFloat, CGFloat)
) -> CGFloat {
    func channel(_ value: CGFloat) -> CGFloat {
        let adjusted = Double(value)
        let linear = adjusted <= 0.04045
            ? adjusted / 12.92
            : pow((adjusted + 0.055) / 1.055, 2.4)
        return CGFloat(linear)
    }
    func luminance(_ rgb: (CGFloat, CGFloat, CGFloat)) -> CGFloat {
        0.2126 * channel(rgb.0) + 0.7152 * channel(rgb.1) + 0.0722 * channel(rgb.2)
    }
    let lighter = max(luminance(foreground), luminance(background))
    let darker = min(luminance(foreground), luminance(background))
    return (lighter + 0.05) / (darker + 0.05)
}

/// Brightness of the button's title ink as drawn on the sidebar. Lower is darker. Catalog colors resolve in the button's appearance.
/// Since v1.1.1 the sidebar material sits behind the controls instead of containing them, so the controls
/// resolve in Aqua, where the disabled title differs from the enabled one only by alpha (0.25 vs 0.85).
/// Composite the ink over the sidebar background so that difference is measured.
@MainActor
private func buttonInk(_ button: NSButton) -> CGFloat? {
    let color = button.attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        ?? button.contentTintColor
    guard let color else { return nil }
    var resolved: NSColor?
    button.effectiveAppearance.performAsCurrentDrawingAppearance {
        resolved = color.usingColorSpace(.sRGB)
    }
    guard let rgb = resolved else { return nil }
    let brightness = (rgb.redComponent + rgb.greenComponent + rgb.blueComponent) / 3
    let dark = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    let background: CGFloat = dark ? 0 : 1
    let alpha = rgb.alphaComponent
    return brightness * alpha + background * (1 - alpha)
}

/// A hidden toolbar can leave an item view with a frame. Only a control in the titlebar band counts.
@MainActor
private func toolbarItemIsInTitlebar(_ control: ProbeControl, window: NSWindow) -> Bool {
    guard window.toolbar?.isVisible == true else { return false }
    guard let content = window.contentView else { return false }
    let bounds = content.convert(content.bounds, to: nil)
    let titleBand = NSRect(x: bounds.minX, y: bounds.maxY - 80, width: bounds.width, height: 80)
    return control.frame.width > 8 && control.frame.height > 8 && titleBand.intersects(control.frame)
}

@MainActor
private func toolbarControls(_ window: NSWindow) -> [ProbeControl] {
    guard let toolbar = window.toolbar else { return [] }
    return toolbar.items.compactMap { item in
        guard !item.label.isEmpty, let view = item.view else { return nil }
        let frame = view.convert(view.bounds, to: nil)
        guard frame.width > 1, frame.height > 1 else { return nil }
        return ProbeControl(label: item.label, identifier: item.itemIdentifier.rawValue, frame: frame, isButton: true, isField: false)
    }
}

private func topmost(_ label: String, in controls: [ProbeControl]) -> ProbeControl? {
    controls.filter { $0.label == label }.max { $0.frame.midY < $1.frame.midY }
}

/// The scoreboard fields are AppKit labels. Prefer the identifier so a parent accessibility label cannot win.
@MainActor
private func marker(_ identifier: String, fallback label: String, in controls: [ProbeControl], window: NSWindow) -> ProbeControl? {
    let marked = controls.filter { $0.identifier == identifier && onScreen($0, window: window) }
    if let best = marked.max(by: { $0.frame.width < $1.frame.width }) {
        return best
    }
    return controls.filter { $0.label == label && onScreen($0, window: window) }.max { $0.frame.midY < $1.frame.midY }
}

@MainActor
private func onScreen(_ control: ProbeControl, window: NSWindow) -> Bool {
    guard let content = window.contentView else { return false }
    let bounds = content.convert(content.bounds, to: nil).insetBy(dx: -4, dy: -4)
    return control.frame.width > 8 && control.frame.height > 4 && bounds.intersects(control.frame)
}

private func button(_ label: String, in controls: [ProbeControl]) -> ProbeControl? {
    controls.filter { $0.isButton && $0.label == label }.max { $0.frame.width < $1.frame.width }
}

@MainActor
private func toolbarDump(_ window: NSWindow) -> String {
    guard let toolbar = window.toolbar else { return "none" }
    return toolbar.items.map { item in
        let frame = item.view.map { view in
            let rect = view.convert(view.bounds, to: nil)
            return "x=\(Int(rect.minX)) w=\(Int(rect.width)) y=\(Int(rect.midY))"
        } ?? "no-view"
        let superview = item.view?.superview.map { view in
            let rect = view.convert(view.bounds, to: nil)
            return " super=\(Int(rect.minX))+\(Int(rect.width))"
        } ?? ""
        return "\(item.itemIdentifier.rawValue) '\(item.label)' \(frame)\(superview)"
    }.joined(separator: " | ")
}

/// A clipping ancestor that does not contain the label's center would hide the spread text.
@MainActor
private func labelCenterIsVisible(_ identifier: String, in window: NSWindow) -> Bool {
    var visible = false
    func walk(_ view: NSView) {
        if view.identifier?.rawValue == identifier {
            let frame = view.convert(view.bounds, to: nil)
            let center = CGPoint(x: frame.midX, y: frame.midY)
            var ancestor = view.superview
            var covered = true
            while let host = ancestor {
                if host.clipsToBounds {
                    let hostFrame = host.convert(host.bounds, to: nil)
                    if !hostFrame.insetBy(dx: -1, dy: -1).contains(center) {
                        covered = false
                    }
                }
                ancestor = host.superview
            }
            visible = covered && frame.width > 1
        }
        for subview in view.subviews {
            walk(subview)
        }
    }
    if let content = window.contentView {
        walk(content)
        var ancestor = content.superview
        while let view = ancestor {
            walk(view)
            ancestor = view.superview
        }
    }
    return visible
}

@MainActor
private func renderStatsSheet(_ model: AppModel) -> NSBitmapImageRep? {
    let renderer = ImageRenderer(
        content: StatsSheet(model: model)
            .frame(width: 860, height: 520)
    )
    renderer.scale = 2
    renderer.proposedSize = ProposedViewSize(width: 860, height: 520)
    guard let image = renderer.cgImage else { return nil }
    return NSBitmapImageRep(cgImage: image)
}

private struct CornerInk: CustomStringConvertible {
    var rightBlue: CGFloat
    var leftBlue: CGFloat
    var description: String { String(format: "right=%.2f left=%.2f", rightBlue, leftBlue) }
}

/// Blue share of the trailing and leading ends of the sheet. The image origin may be either edge.
private func cornerInk(_ rep: NSBitmapImageRep) -> CornerInk {
    let height = rep.pixelsHigh
    let width = rep.pixelsWide
    let band = max(1, height / 8)
    func share(xRange: Range<Int>, yRange: Range<Int>) -> CGFloat {
        var accent = 0
        var counted = 0
        for y in stride(from: yRange.lowerBound, to: yRange.upperBound, by: 2) {
            for x in stride(from: xRange.lowerBound, to: xRange.upperBound, by: 2) {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                guard color.alphaComponent > 0.2 else { continue }
                counted += 1
                if color.blueComponent > color.redComponent + 0.08,
                   color.blueComponent > color.greenComponent,
                   color.blueComponent > 0.25 {
                    accent += 1
                }
            }
        }
        guard counted > 8 else { return 0 }
        return CGFloat(accent) / CGFloat(counted)
    }
    let right = width * 3 / 4..<width
    let left = 0..<width / 4
    let low = 0..<band
    let high = (height - band)..<height
    let rightBlue = max(share(xRange: right, yRange: low), share(xRange: right, yRange: high))
    let leftBlue = max(share(xRange: left, yRange: low), share(xRange: left, yRange: high))
    return CornerInk(rightBlue: rightBlue, leftBlue: leftBlue)
}

private func rightBandDiffers(_ english: NSBitmapImageRep, _ portuguese: NSBitmapImageRep) -> Bool {
    guard english.pixelsWide == portuguese.pixelsWide, english.pixelsHigh == portuguese.pixelsHigh else { return true }
    let width = english.pixelsWide
    let height = english.pixelsHigh
    let band = max(1, height / 8)
    var differed = 0
    func scan(_ yRange: Range<Int>) {
        for y in stride(from: yRange.lowerBound, to: yRange.upperBound, by: 2) {
            for x in stride(from: width * 3 / 4, to: width, by: 2) {
                guard let left = english.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      let right = portuguese.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let delta = abs(left.redComponent - right.redComponent)
                    + abs(left.greenComponent - right.greenComponent)
                    + abs(left.blueComponent - right.blueComponent)
                if delta > 0.08 { differed += 1 }
            }
        }
    }
    scan(0..<band)
    scan((height - band)..<height)
    return differed > 12
}

@MainActor
private func cancelKey(for window: NSWindow) -> NSEvent? {
    NSEvent.keyEvent(
        with: .keyDown,
        location: .zero,
        modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber,
        context: nil,
        characters: "\u{1b}",
        charactersIgnoringModifiers: "\u{1b}",
        isARepeat: false,
        keyCode: 53
    )
}

private func describe(_ controls: [ProbeControl]) -> String {
    controls
        .sorted { lhs, rhs in
            if abs(lhs.frame.midY - rhs.frame.midY) > 8 { return lhs.frame.midY > rhs.frame.midY }
            return lhs.frame.minX < rhs.frame.minX
        }
        .map { "\($0.isButton ? "button" : "text") '\($0.label)' id=\($0.identifier) x=\(Int($0.frame.minX)) w=\(Int($0.frame.width)) h=\(Int($0.frame.height)) y=\(Int($0.frame.midY))" }
        .joined(separator: "\n")
}

@MainActor
private func makeModel() throws -> (AppModel, URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-interface-\(UUID().uuidString)", isDirectory: true)
    return (AppModel(storeDirectory: directory), directory)
}

private struct LayeredDeal {
    var game: PlayableGame
    var five: Int
    var six: Int
    var nine: Int
    var eight: Int
    var seven: Int
    var restingTop: Int
    var target: Int
}

private func layeredKlondike() -> LayeredDeal {
    var game = TableauGame(variant: .klondike, dealNumber: 3)
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    var nextID = 1
    func card(_ suit: Suit, _ rank: Rank) -> Card {
        let card = Card(id: nextID, suit: suit, rank: rank, faceUp: true)
        nextID += 1
        return card
    }
    func junk(_ count: Int) -> [Card] {
        (0..<count).map { _ in card(.clubs, .king) }
    }
    let columns = game.layout.tableau
    let restingTop = card(.diamonds, .king)
    game.state.piles[columns[0]].cards = junk(11) + [restingTop]
    let six = card(.spades, .six)
    game.state.piles[columns[1]].cards = junk(5) + [six]
    let five = card(.hearts, .five)
    game.state.piles[columns[2]].cards = [five]
    game.state.piles[columns[3]].cards = [card(.hearts, .king)]
    let nine = card(.hearts, .nine)
    let eight = card(.spades, .eight)
    let seven = card(.diamonds, .seven)
    game.state.piles[columns[4]].cards = [nine, eight, seven]
    return LayeredDeal(
        game: PlayableGame(game: game),
        five: five.id,
        six: six.id,
        nine: nine.id,
        eight: eight.id,
        seven: seven.id,
        restingTop: restingTop.id,
        target: columns[1]
    )
}

private func runFrames(_ position: LayeredDeal, in geometry: TableGeometry) throws -> [CardFrame] {
    try [position.nine, position.eight, position.seven].map { id in
        try #require(geometry.cards.first { $0.cardID == id })
    }
}

private func kingOnlyKlondike() -> PlayableGame {
    var game = TableauGame(variant: .klondike, dealNumber: 2)
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    game.state.piles[game.layout.tableau[0]].cards = [Card(id: 1, suit: .spades, rank: .king, faceUp: true)]
    game.state.piles[game.layout.talon[0]].cards = [Card(id: 2, suit: .clubs, rank: .queen, faceUp: false)]
    return PlayableGame(game: game)
}
