import AppKit
import SwiftUI
import Testing
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

/// Pre-release audit 2 for v2.1.3: Tall Columns in Settings and the live menu bar, in both languages.
@Suite(.serialized)
@MainActor
struct V213Audit2UIMenuBarTests {
    private func settle() async {
        for _ in 0..<8 {
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    private func refresh(_ menu: NSMenu) {
        menu.delegate?.menuNeedsUpdate?(menu)
        menu.update()
        for item in menu.items {
            if let sub = item.submenu { refresh(sub) }
        }
    }

    private func topMenu(_ titles: [String], in main: NSMenu) -> NSMenu? {
        for item in main.items {
            if let sub = item.submenu, titles.contains(item.title) || titles.contains(sub.title) {
                return sub
            }
        }
        return nil
    }

    private func gameMenu(_ model: AppModel) throws -> NSMenu {
        let main = try #require(NSApp.mainMenu)
        refresh(main)
        return try #require(topMenu([model.text("menu.game")], in: main))
    }

    private func elements(_ element: AnyObject, into found: inout [AnyObject]) {
        found.append(element)
        for child in (element.accessibilityChildren?() ?? nil) ?? [] {
            elements(child as AnyObject, into: &found)
        }
    }

    private func enableAccessibility() {
        let enableTree = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        if NSApplication.shared.responds(to: enableTree) {
            typealias EnableTree = @convention(c) (AnyObject, Selector, AnyObject?, NSString) -> Void
            let call = unsafeBitCast(NSApplication.shared.method(for: enableTree), to: EnableTree.self)
            call(NSApplication.shared, enableTree, kCFBooleanTrue, "AXEnhancedUserInterface")
        }
    }

    private func strings(_ e: AnyObject) -> [String] {
        [
            (e.accessibilityLabel?() ?? nil) ?? "",
            (e.accessibilityTitle?() ?? nil) ?? "",
            ((e.accessibilityValue?() ?? nil) as Any? as? String) ?? ""
        ]
    }

    private func host<Content: View>(_ view: Content) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 520), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.alphaValue = 0
        window.contentViewController = NSHostingController(rootView: view)
        window.setContentSize(NSSize(width: 560, height: 520))
        window.orderFrontRegardless()
        return window
    }

    @Test func settingsAndGameMenuShareTheTallColumnsChoice() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let model = AppRuntime.model
        let originalLanguage = model.languageOverride
        let originalMode = model.profile.tallColumnBehavior
        defer {
            model.languageOverride = originalLanguage
            model.setTallColumnBehavior(originalMode)
        }
        enableAccessibility()
        for language in [CatalogLanguage.en, .ptBR] {
            model.languageOverride = language
            model.setTallColumnBehavior(.shrinkToFit)
            await settle()
            let window = host(GeneralSettingsTab(model: model))
            defer { window.contentViewController = nil; window.close() }
            await settle()
            let content = try #require(window.contentView)
            let titles = TallColumnBehavior.allCases.map { model.tallColumnBehaviorTitle($0) }

            for step in 0..<4 {
                let expected: TallColumnBehavior = (step == 1 || step == 3) ? .fixedSpacingScroll : .shrinkToFit
                var game = try gameMenu(model)
                let items = game.items
                let spacingIndex = try #require(items.firstIndex { $0.title == model.text("settings.cardSpacing") })
                let tallIndex = try #require(items.firstIndex { $0.title == model.text("settings.tallColumns") })
                #expect(tallIndex == spacingIndex + 1)

                if step > 0 {
                    let menu = try #require(items[tallIndex].submenu)
                    let index = expected == .fixedSpacingScroll ? 1 : 0
                    try #require(menu.items.indices.contains(index))
                    if step < 3 {
                        menu.performActionForItem(at: index)
                    } else {
                        model.setTallColumnBehavior(expected)
                    }
                    await settle()
                    game = try gameMenu(model)
                }

                #expect(model.profile.tallColumnBehavior == expected)
                let current = try #require(game.items.first { $0.title == model.text("settings.tallColumns") })
                #expect(current.isEnabled)
                let menu = try #require(current.submenu)
                #expect(menu.items.map(\.title) == titles)
                #expect(menu.items.map(\.state) == (expected == .shrinkToFit ? [.on, .off] : [.off, .on]))
                #expect(menu.items.allSatisfy { $0.isEnabled })

                var found: [AnyObject] = []
                if let root = content.superview { elements(root, into: &found) }
                let controls = found.filter { e in
                    let role = (e.accessibilityRole?() ?? nil)
                    return role == .popUpButton || role == .menuButton
                }
                let picker = controls.first { e in
                    let s = strings(e)
                    return s.contains { $0.contains(model.text("settings.tallColumns")) }
                        || s.contains(model.tallColumnBehaviorTitle(expected))
                }

                let control = try #require(picker, "Settings has no accessible Tall Columns picker")
                #expect(strings(control).contains { $0.contains(model.tallColumnBehaviorTitle(expected)) })
                let frame = window.convertFromScreen((control.accessibilityFrame?() ?? nil) ?? .zero)
                #expect(window.convertToScreen(content.convert(content.bounds, to: nil)).insetBy(dx: -1, dy: -1)
                    .contains((control.accessibilityFrame?() ?? nil) ?? .zero), "picker frame \(frame)")
            }
        }
    }

    @Test func liveMenuBarIsCompleteInBothLanguages() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let model = AppRuntime.model
        let originalLanguage = model.languageOverride
        let originalReplay = model.isReplaying
        defer {
            model.languageOverride = originalLanguage
            model.isReplaying = originalReplay
        }
        let expectedItems: [(String, MenuAction?)] = [
            ("about.menu", nil), ("toolbar.newDeal", .newDeal),
            ("menu.newDealImmediate", .newDealImmediate), ("toolbar.restartDeal", .restartDeal),
            ("deal.previous", .previousDeal), ("deal.next", .nextDeal),
            ("toolbar.surprise", .surprise), ("toolbar.undo", .undo), ("toolbar.redo", .redo),
            ("menu.find", .find), ("menu.fpsHUD", .toggleFPSHUD),
            ("sidebar.current", .currentPage), ("toolbar.hint", .hint),
            ("toolbar.autoComplete", .autoComplete), ("menu.dealFromStock", .dealStock),
            ("menu.dealNumber", nil), ("solver.section", nil), ("solver.check", .checkDeal),
            ("menu.stopSolver", .stopSolver), ("solver.mine", nil), ("solver.asHint", nil),
            ("solver.automaticMenu", nil), ("toolbar.rules", .rules),
            ("toolbar.statistics", nil), ("browser.favorites", nil),
            ("toolbar.cardset", nil), ("toolbar.table", nil),
            ("settings.chooseTableImage", nil), ("settings.cardSpacing", nil),
            ("settings.tallColumns", nil), ("toolbar.sound", nil),
            ("settings.soundSet", nil), ("settings.automaticHints", nil),
            ("settings.doubleClick", nil), ("settings.automaticAutoComplete", nil),
            ("menu.showGame", .showGame), ("whatsNew.menu", nil),
            ("diagnostics.exportMenu", nil)
        ]

        for language in [CatalogLanguage.en, .ptBR] {
            model.languageOverride = language
            for replaying in [false, true] {
                model.isReplaying = replaying
                await settle()
                let main = try #require(NSApp.mainMenu)
                refresh(main)
                var all: [NSMenuItem] = []
                func walk(_ menu: NSMenu, depth: Int) {
                    for item in menu.items {
                        if !item.isSeparatorItem {
                            all.append(item)
                            #expect(!item.title.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        if let sub = item.submenu { walk(sub, depth: depth + 1) }
                    }
                }
                walk(main, depth: 0)

                for (key, action) in expectedItems {
                    let title = StringCatalog.text(key, language)
                    #expect(title != key && !title.isEmpty)
                    let matches = all.filter { $0.title == title }
                    #expect(!matches.isEmpty, "missing \(key) in \(language.rawValue)")
                    if let action, let shortcut = MenuCatalog.shortcut(for: action) {
                        let wanted = keyEquivalent(shortcut)
                        #expect(matches.contains { item in
                            item.keyEquivalent == shortcut.keyCharacters
                                && item.keyEquivalentModifierMask.intersection([.command, .option, .control, .shift]) == wanted
                        }, "wrong shortcut for \(key) in \(language.rawValue)")
                    }
                }

                func item(_ key: String) -> NSMenuItem? {
                    all.first { $0.title == StringCatalog.text(key, language) }
                }
                for key in ["toolbar.newDeal", "menu.newDealImmediate", "toolbar.restartDeal", "toolbar.surprise", "menu.dealNumber"] {
                    if replaying { #expect(item(key)?.isEnabled == false, "\(key) should be disabled during replay") }
                    else { #expect(item(key)?.isEnabled == true, "\(key) should be enabled") }
                }
                #expect(item("toolbar.undo")?.isEnabled == model.canUndo)
                #expect(item("toolbar.redo")?.isEnabled == model.canRedo)
                #expect(item("deal.previous")?.isEnabled == model.canStepToPreviousDeal)
                #expect(item("deal.next")?.isEnabled == model.canStepToNextDeal)
                #expect(item(model.profile.isFavorite(model.game.metadata.id) ? "menu.removeFavorite" : "menu.addFavorite") != nil)

                let game = try gameMenu(model)
                let games = try #require(game.items.first { $0.submenu != nil && $0.title == model.text("sidebar.games") }?.submenu)
                #expect(games.items.map(\.title) == GameMenuSections.all.map { model.categoryTitle($0.category) })
                for (category, section) in zip(games.items, GameMenuSections.all) {
                    let entries = category.submenu?.items ?? []
                    #expect(entries.map(\.title) == section.games.map { model.gameTitle($0) })
                    #expect(entries.allSatisfy { $0.isEnabled == !replaying })
                }

                let sidebarTitle = model.sidebarToggleTitle()
                #expect(all.contains { $0.title == sidebarTitle })
                let gamesPage = all.filter { $0.title == model.text("sidebar.games") }
                #expect(gamesPage.contains { $0.keyEquivalent == "1" && $0.keyEquivalentModifierMask.intersection([.command, .option, .control, .shift]) == .command })

                let help = all.first { $0.title == HelpContent.text("help.menu", language) }
                #expect(help?.keyEquivalent == "?")

            }
        }
    }

    private func keyEquivalent(_ shortcut: MenuShortcut) -> NSEvent.ModifierFlags {
        var result: NSEvent.ModifierFlags = []
        if shortcut.modifiers.contains(.command) { result.insert(.command) }
        if shortcut.modifiers.contains(.option) { result.insert(.option) }
        if shortcut.modifiers.contains(.control) { result.insert(.control) }
        if shortcut.modifiers.contains(.shift) { result.insert(.shift) }
        return result
    }
}

private extension MenuShortcut {
    var keyCharacters: String { String(key.character) }
}
