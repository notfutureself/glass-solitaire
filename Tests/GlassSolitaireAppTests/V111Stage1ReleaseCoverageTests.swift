import AppKit
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// Stage 1 release audit coverage for the v1.1.1 features that had no regression test yet:
/// Finder-placed traffic lights and the hidden windowed title-bar background (the translucent top bar),
/// the standalone round sidebar button and its 44 pt pills, the 4th Data Settings tab and its Help text,
/// the fresh-install default look, the What's New 1.1.1 copy, and the README version strings.
@MainActor
@Suite("Glass Solitaire v1.1.1 Stage 1 release coverage (headless)")
struct V111Stage1ReleaseCoverageTests {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func source(_ relative: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent(relative), encoding: .utf8)
    }

    static func freshModel(_ tag: String) throws -> (AppModel, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-stage1-\(tag)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let m = AppModel(storeDirectory: dir)
        m.cancelSolverSearch()
        return (m, dir)
    }

    // MARK: - Zero top bar: Finder traffic lights, transparent title bar, hidden title-bar background

    @Test func windowedChromePlacesTrafficLightsAtTheFinderInsetAndHidesTheTitlebarBackground() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.toolbar = NSToolbar(identifier: "stage1.chrome")
        defer { window.close() }
        #expect(!window.isVisible)

        #expect(GameWindowChrome.trafficLightInset == 18)
        #expect(GameWindowChrome.trafficLightSpacing == 23)

        GameWindowChrome.apply(to: window)
        #expect(window.toolbar == nil)
        #expect(window.titlebarAppearsTransparent)
        #expect(window.titleVisibility == .hidden)
        #expect(window.styleMask.contains(.fullSizeContentView))

        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
            .compactMap { window.standardWindowButton($0) }
        #expect(buttons.count == 3)
        for button in buttons {
            #expect(!button.isHidden)
            #expect(button.alphaValue == 1)
        }
        // Simulate AppKit putting the buttons back at the compact 8 pt inset during a sidebar toggle,
        // then a sidebar sync: the chrome must put the Finder inset back.
        for button in buttons {
            button.setFrameOrigin(NSPoint(x: 8, y: button.frame.origin.y))
        }
        GameWindowChrome.sync(window: window)
        for (index, button) in buttons.enumerated() {
            guard let container = button.superview else { continue }
            let frame = button.convert(button.bounds, to: nil)
            let expectedX = GameWindowChrome.trafficLightInset + CGFloat(index) * GameWindowChrome.trafficLightSpacing
            #expect(abs(button.frame.origin.x - expectedX) <= 0.5, "button \(index) x=\(button.frame.origin.x), expected \(expectedX)")
            let top = container.isFlipped ? button.frame.origin.y : container.bounds.height - button.frame.maxY
            #expect(abs(top - GameWindowChrome.trafficLightInset) <= 0.5, "button \(index) top inset=\(top)")
            _ = frame
        }

        // The title-bar background (the full-width translucent strip) stays hidden in windowed mode,
        // also after something shows it again, as AppKit does after leaving fullscreen and toggling the sidebar.
        if let theme = window.contentView?.superview {
            var backgrounds: [NSView] = []
            func walk(_ v: NSView) {
                if String(describing: type(of: v)) == "NSTitlebarBackgroundView" { backgrounds.append(v) }
                v.subviews.forEach(walk)
            }
            walk(theme)
            for bg in backgrounds { #expect(bg.isHidden, "NSTitlebarBackgroundView should be hidden in windowed mode") }
            for bg in backgrounds { bg.isHidden = false }
            GameWindowChrome.sync(window: window)
            for bg in backgrounds { #expect(bg.isHidden, "sync should hide NSTitlebarBackgroundView again") }
            print("STAGE1_CHROME titlebarBackgroundViews=\(backgrounds.count)")
        }
    }

    // MARK: - Standalone round blue sidebar button

    @Test func sidebarButtonIsAStandaloneRoundAccentCircleBesideTheStatusPill() throws {
        let hud = try Self.source("Sources/GlassSolitaireApp/FPSHUDOverlay.swift")
        #expect(BottomPillChrome.height == 44)
        #expect(hud.contains("struct SidebarToggleButton"))
        #expect(hud.contains("glassEffect(.regular.tint(.accentColor).interactive(), in: Circle())"))
        #expect(hud.contains(".frame(width: BottomPillChrome.height, height: BottomPillChrome.height)"))
        let leading = try #require(hud.range(of: "struct TableBottomLeadingControls"))
        let tail = String(hud[leading.lowerBound...])
        let button = try #require(tail.range(of: "SidebarToggleButton(model: model)"))
        let pill = try #require(tail.range(of: "TableStatusPill(model: model)"))
        #expect(button.lowerBound < pill.lowerBound, "the round sidebar button sits to the left of the status pill")

        // The system toolbar toggle is gone with the toolbar.
        let chrome = try Self.source("Sources/GlassSolitaireApp/WindowChrome.swift")
        #expect(!chrome.contains("NSToolbarItem"))

        // Pressing it hides and shows the sidebar, and its label follows the state.
        let (model, dir) = try Self.freshModel("sidebar")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.columnVisibility = .all
        #expect(model.sidebarToggleTitle() == model.text("sidebar.hide"))
        model.toggleSidebar()
        #expect(model.columnVisibility == .detailOnly)
        #expect(model.sidebarToggleTitle() == model.text("sidebar.show"))
        model.toggleSidebar()
        #expect(model.columnVisibility == .all)
        #expect(model.sidebarToggleTitle() == model.text("sidebar.hide"))
    }

    // MARK: - 4th Settings tab "Data" and Help

    @Test func settingsHasFourTabsWithDataThirdAndEraseLocalDataOnlyThere() throws {
        let settings = try Self.source("Sources/GlassSolitaireApp/SoundSettingsView.swift")
        let order = ["settings.appearance", "toolbar.sound", "settings.data.section", "settings.diagnostics"].map { key -> String.Index? in
            settings.range(of: "Tab(model.text(\"\(key)\")")?.lowerBound
        }
        #expect(order.allSatisfy { $0 != nil }, "Settings should declare four tabs")
        let idx = order.compactMap { $0 }
        #expect(idx == idx.sorted(), "tab order should be Appearance, Sound, Data, Diagnostics")
        #expect(settings.components(separatedBy: "Tab(model.text(").count - 1 == 4)

        let dataTab = try #require(settings.range(of: "struct DataSettingsTab"))
        let general = try #require(settings.range(of: "struct GeneralSettingsTab"))
        let generalBody = String(settings[general.lowerBound..<dataTab.lowerBound])
        #expect(!generalBody.contains("settings.eraseLocalData"), "Erase Local Data… no longer lives on Appearance")
        #expect(settings[dataTab.lowerBound...].contains("settings.eraseLocalData"))

        for lang in [CatalogLanguage.en, CatalogLanguage.ptBR] {
            #expect(!StringCatalog.text("settings.data.section", lang).isEmpty)
        }
        #expect(StringCatalog.text("settings.data.section", .en) == "Data")
        #expect(StringCatalog.text("settings.data.section", .ptBR) == "Dados")

        let erase = HelpContent.text("help.diag.erase.p1", .en)
        #expect(erase.contains("Data tab"))
        #expect(!erase.contains("Appearance tab"))
        let erasePT = HelpContent.text("help.diag.erase.p1", .ptBR)
        #expect(erasePT.contains("aba Dados"))
        #expect(!erasePT.contains("aba Aparência"))
        #expect(HelpContent.text("help.look.sound.p1", .en).contains("Appearance, Sound, Data, and Diagnostics"))
        #expect(HelpContent.text("help.look.sound.p1", .ptBR).contains("Aparência, Som, Dados e Diagnóstico"))
    }

    // MARK: - Fresh default: Frisco Classic, Itanhaém, Fog City, Ray Tracing off

    @Test func freshProfileUsesFriscoClassicOnItanhaemWithRayTracingOff() throws {
        let fresh = PlayerProfile()
        #expect(fresh.cardsetID == AppearanceID.friscoClassic)
        #expect(fresh.tableID == "felt.itanhaem")
        #expect(fresh.friscoGlow == .fogCity)
        #expect(fresh.friscoRayTracing == false)

        let (model, dir) = try Self.freshModel("defaults")
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(model.profile.cardsetID == AppearanceID.friscoClassic)
        #expect(model.profile.tableID == AppearanceID.defaultTable)
        #expect(model.profile.friscoRayTracing == false)

        #expect(HelpContent.text("help.look.frisco.rt", .en).contains("It starts off"))
        #expect(HelpContent.text("help.look.frisco.rt", .ptBR).contains("começa desligado"))
    }

    // MARK: - What's New 1.1.1 copy and release metadata

    @Test func whatsNew111CopyDescribesTheReleaseInBothLanguages() throws {
        #expect(WhatsNewRelease.currentID == "2.1.3")
        let ids = ["look", "shortcuts", "fpshud", "storage", "polish", "volume"]
        for lang in [CatalogLanguage.en, CatalogLanguage.ptBR] {
            for id in ids {
                #expect(!StringCatalog.text("whatsNew.\(id).title", lang).isEmpty)
                #expect(!StringCatalog.text("whatsNew.\(id).body", lang).isEmpty)
            }
            for id in ids {
                for field in ["title", "body"] {
                    let value = StringCatalog.text("whatsNew.\(id).\(field)", lang)
                    for bad in ["Paciência de " + "Bru" + "xo", "Pantone", "1.1.0"] {
                        #expect(!value.localizedCaseInsensitiveContains(bad), "\(bad) in whatsNew.\(id).\(field)")
                    }
                }
            }
        }
        // Since 1.1.2 the What's New sheet describes the 1.1.2 changes.
        #expect(StringCatalog.text("whatsNew.fpshud.title", .en).contains("solver"))
        #expect(StringCatalog.text("whatsNew.fpshud.title", .ptBR).contains("solucionador"))
        #expect(StringCatalog.text("whatsNew.storage.body", .en).contains("SQLite"))
        #expect(StringCatalog.text("whatsNew.polish.body", .en).contains("Check for Updates…"))
        #expect(StringCatalog.text("whatsNew.volume.title", .ptBR).contains(".dmg"))

        let project = try Self.source("GlassSolitaire.xcodeproj/project.pbxproj")
        #expect(!project.contains("MARKETING_VERSION = 1.1.0;"))
        #expect(project.components(separatedBy: "MARKETING_VERSION = 2.1.3;").count - 1 == 3)
        #expect(project.components(separatedBy: "CURRENT_PROJECT_VERSION = 12;").count - 1 == 3)

        let readme = try Self.source("README.md")
        #expect(!readme.contains("1.1.0"))
        #expect(readme.contains("Glass-Solitaire-1.1.2.dmg"))
        #expect(!readme.contains("showing Idle state"))
        for shot in ["glass-solitaire-itanhaem.png", "glass-solitaire-klondike.png", "glass-solitaire-obsidian.png"] {
            #expect(readme.contains("docs/screenshots/\(shot)"))
            #expect(FileManager.default.fileExists(atPath: Self.repoRoot.appendingPathComponent("docs/screenshots/\(shot)").path))
        }
    }
}
