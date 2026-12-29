import Testing
import AppKit
import SwiftUI
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

/// Pre-release audit 2 for v2.0 (UI / HIG and the universal menu bar).
/// Inactive About tabs stayed in the VoiceOver order because accessibilityHidden on the
/// SwiftUI ScrollView never reached the AppKit scroll view. These tests host the About
/// sheet and What's New offscreen, and read the menu bar the test host builds.
@Suite(.serialized) @MainActor struct V20Audit2UIMenuBarTests {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func settle(_ window: NSWindow, turns: Int = 10) async {
        for _ in 0..<turns {
            window.layoutIfNeeded()
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in DispatchQueue.main.async { c.resume() } }
        }
    }

    private func host<Content: View>(_ view: Content, size: NSSize) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.alphaValue = 0
        window.contentViewController = NSHostingController(rootView: view)
        window.setContentSize(size)
        window.orderFrontRegardless()
        return window
    }

    private func scrollViews(in view: NSView) -> [NSScrollView] {
        var found: [NSScrollView] = []
        if let scroll = view as? NSScrollView { found.append(scroll) }
        for subview in view.subviews { found.append(contentsOf: scrollViews(in: subview)) }
        return found
    }

    private func segmentedControls(in view: NSView) -> [NSSegmentedControl] {
        var found: [NSSegmentedControl] = []
        if let control = view as? NSSegmentedControl { found.append(control) }
        for subview in view.subviews { found.append(contentsOf: segmentedControls(in: subview)) }
        return found
    }

    /// Text shown by the selectable text views inside one scroll view.
    private func text(in scroll: NSScrollView) -> String {
        var parts: [String] = []
        func walk(_ view: NSView) {
            if let text = view as? NSTextView { parts.append(text.string) }
            if let value = view.accessibilityValue() as? String { parts.append(value) }
            for subview in view.subviews { walk(subview) }
        }
        walk(scroll)
        return parts.joined(separator: "\n")
    }

    private var expectedTabCount: Int {
        #if GLASS_SOLITAIRE_TIP_JAR
        return 4
        #else
        return 3
        #endif
    }

    private var tabs: [AboutTab] {
        #if GLASS_SOLITAIRE_TIP_JAR
        return [.credits, .privacy, .algorithms, .support]
        #else
        return [.credits, .privacy, .algorithms]
        #endif
    }

    @Test func onlyTheVisibleAboutTabIsInTheAccessibilityOrder() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("audit2-about-ax-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        for language in [CatalogLanguage.en, .ptBR] {
            model.languageOverride = language
            let window = host(AboutSheet(model: model), size: NSSize(width: 520, height: 600))
            defer {
                window.orderOut(nil)
                window.close()
            }
            await settle(window)
            let content = try #require(window.contentView)
            for tab in tabs {
                model.aboutTab = tab
                await settle(window, turns: 6)
                let scrolls = scrollViews(in: content)
                #expect(scrolls.count == expectedTabCount, "\(language) About keeps one scroll view per tab, found \(scrolls.count)")
                let visible = scrolls.filter { !$0.isAccessibilityHidden() }
                #expect(visible.count == 1, "\(language) tab \(tab): \(visible.count) About tabs are in the accessibility order")
            }
        }
    }

    @Test func switchingAboutTabsKeepsEachTabsScrollPosition() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("audit2-about-scroll-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        model.languageOverride = .en
        let window = host(AboutSheet(model: model), size: NSSize(width: 520, height: 600))
        defer {
            window.orderOut(nil)
            window.close()
        }
        await settle(window)
        let content = try #require(window.contentView)
        model.aboutTab = .credits
        await settle(window, turns: 6)
        let credits = try #require(scrollViews(in: content).first { !$0.isAccessibilityHidden() })
        credits.contentView.scroll(to: NSPoint(x: 0, y: 300))
        credits.reflectScrolledClipView(credits.contentView)
        await settle(window, turns: 6)
        #expect(credits.contentView.bounds.origin.y == 300)
        model.aboutTab = .algorithms
        await settle(window, turns: 6)
        model.aboutTab = .credits
        await settle(window, turns: 6)
        let back = try #require(scrollViews(in: content).first { !$0.isAccessibilityHidden() })
        #expect(back.contentView.bounds.origin.y == 300, "Credits scroll position was \(back.contentView.bounds.origin.y) after switching tabs")
    }

    @Test func aboutTabsAndPrivacyLinkMatchTheDistribution() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("audit2-about-tabs-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        for language in [CatalogLanguage.en, .ptBR] {
            model.languageOverride = language
            let window = host(AboutSheet(model: model), size: NSSize(width: 520, height: 600))
            defer {
                window.orderOut(nil)
                window.close()
            }
            await settle(window)
            let content = try #require(window.contentView)
            let control = try #require(segmentedControls(in: content).first)
            var expected = ["about.tab.credits", "about.tab.privacy", "about.tab.algorithms"].map { model.text($0) }
            #if GLASS_SOLITAIRE_TIP_JAR
            expected.append(model.text("about.tab.support"))
            #endif
            let labels = (0..<control.segmentCount).map { control.label(forSegment: $0) ?? "" }
            #expect(labels == expected, "\(language) About tabs \(labels)")
            #expect(labels.allSatisfy { !$0.isEmpty && !$0.contains("…") }, "\(language) About tab label is blank or truncated: \(labels)")

            model.aboutTab = .privacy
            await settle(window, turns: 6)
            let privacy = try #require(scrollViews(in: content).first { !$0.isAccessibilityHidden() })
            let body = text(in: privacy)
            #expect(body.contains(model.text("about.privacy.local")), "\(language) Privacy tab is missing its local-only summary")
            #if GLASS_SOLITAIRE_TIP_JAR
            #expect(body.contains(model.text("about.privacy.tips")))
            #else
            #expect(!body.contains(model.text("about.privacy.tips")), "Privacy tab mentions the Tip Jar while it is compiled out")
            #endif
        }
        #expect(TipJarProducts.privacyPolicyURL.scheme == "https")
        #expect(TipJarProducts.privacyPolicyURL.absoluteString.hasSuffix("/PRIVACY.md"))
    }

    @Test func whatsNew200RowsMatchTheDistribution() {
        let features = WhatsNewSheet.featureItems.map(\.id)
        #if APP_STORE
        #expect(features == ["sky", "solverhint", "cathedraleinks", "glass", "games", "tables", "private", "native"])
        #else
        #expect(features == ["sky", "solverhint", "cathedraleinks", "cathedrale", "privacytab", "sidebar", "motion"])
        #endif
        #expect(WhatsNewSheet.fixItems.map(\.id) == ["tallcolumns", "playclock", "cascade", "draw3", "reflow", "drag", "layering", "voiceover"])
        #expect(Set(features).isDisjoint(with: WhatsNewSheet.fixItems.map(\.id)), "bug fixes belong on the Fixes tab only")
        #expect(WhatsNewRelease.currentID == "2.1.2")
        for item in WhatsNewSheet.releaseItems {
            #expect(NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil) != nil, "\(item.symbol) is not an SF Symbol")
        }
    }

    /// The menu bar as the test host builds it: update checks only in direct downloads,
    /// and no blank rows.
    @Test func menuBarHidesUpdateChecksOnlyInTheMacAppStoreBuild() throws {
        let menu = try #require(NSApp.mainMenu, "test host has no main menu")
        #expect(menu.items.count >= 7)
        var titles: [String] = []
        func walk(_ menu: NSMenu) {
            for item in menu.items {
                if !item.isSeparatorItem {
                    #expect(!item.title.trimmingCharacters(in: .whitespaces).isEmpty, "blank menu row")
                    titles.append(item.title)
                }
                if let submenu = item.submenu { walk(submenu) }
            }
        }
        walk(menu)
        let updateTitles = Set([CatalogLanguage.en, .ptBR].map { StringCatalog.text("update.menu", $0) })
        let hasUpdateItem = titles.contains { updateTitles.contains($0) }
        #if APP_STORE
        #expect(!hasUpdateItem, "Mac App Store menu bar shows Check for Updates")
        #expect(AppDistribution.detect() == .macAppStore)
        #else
        #expect(hasUpdateItem, "direct-download menu bar is missing Check for Updates")
        #expect(AppDistribution.detect() == .directDownload)
        #endif
        #expect(titles.contains { $0.contains("Itanhaém") }, "table menu should list Itanhaém")
        for title in titles {
            #expect(!title.localizedCaseInsensitiveContains("pantone"))
            #expect(!title.localizedCaseInsensitiveContains("bruxo"))
            #expect(!title.localizedCaseInsensitiveContains("buy me a coffee"))
        }
    }

    @Test func v20StringsKeepBrandingAndNoDonationLinks() throws {
        for language in [CatalogLanguage.en, .ptBR] {
            #expect(StringCatalog.text("app.title", language) == "Glass Solitaire")
            #expect(StringCatalog.text("felt.itanhaem", language) == "Itanhaém")
        }
        let files = ["Sources/GlassSolitaireApp/AboutView.swift", "Sources/GlassSolitaireApp/TipJarView.swift", "Sources/GlassSolitaireApp/WhatsNewView.swift", "Sources/GlassSolitaireApp/GlassSolitaireApp.swift", "Sources/GlassSolitaireEngine/Localization/StringCatalog.swift", "PRIVACY.md"]
        for file in files {
            let source = try String(contentsOf: Self.repoRoot.appendingPathComponent(file), encoding: .utf8)
            #expect(!source.localizedCaseInsensitiveContains("buymeacoffee"), "\(file) links Buy Me a Coffee")
            #expect(!source.localizedCaseInsensitiveContains("pantone"), "\(file) mentions Pantone")
            #expect(!source.localizedCaseInsensitiveContains("bruxo"), "\(file) mentions the old table name")
        }
    }
}
