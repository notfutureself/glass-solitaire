import Testing
import AppKit
import SwiftUI
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

/// Pre-release audit 1 for v2.0: headless coverage for the About tabs, StoreKit linkage,
/// and the privacy summary that the source checks alone do not exercise.
@Suite(.serialized) @MainActor struct V20Audit1CoverageTests {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func nextMainTurn() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    private func segmentedControls(in view: NSView) -> [NSSegmentedControl] {
        var found: [NSSegmentedControl] = []
        if let control = view as? NSSegmentedControl { found.append(control) }
        for subview in view.subviews { found.append(contentsOf: segmentedControls(in: subview)) }
        return found
    }

    private func markers(in view: NSView) -> Set<String> {
        var found: Set<String> = []
        if let id = view.identifier?.rawValue, id.hasPrefix("about.") { found.insert(id) }
        for subview in view.subviews { found.formUnion(markers(in: subview)) }
        return found
    }

    /// Hosts the About sheet in a transparent window, so layout runs without showing anything.
    @Test func aboutSheetShowsCreditsPrivacyAlgorithmsAndSupportOnlyWithTheTipJar() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("about-tabs-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        for language in [CatalogLanguage.en, .ptBR] {
            model.languageOverride = language
            model.aboutTab = .algorithms
            let window = NSWindow(
                contentRect: NSRect(x: 40, y: 80, width: 520, height: 600),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.ignoresMouseEvents = true
            window.alphaValue = 0
            window.contentViewController = NSHostingController(rootView: AboutSheet(model: model))
            window.setContentSize(NSSize(width: 520, height: 600))
            window.orderFrontRegardless()
            for _ in 0..<8 {
                window.layoutIfNeeded()
                await nextMainTurn()
            }
            defer {
                window.orderOut(nil)
                window.close()
            }
            let content = try #require(window.contentView)
            let controls = segmentedControls(in: content)
            let control = try #require(controls.first, "About sheet has no segmented tab control")
            #expect(controls.count == 1)
            let labels = (0..<control.segmentCount).map { control.label(forSegment: $0) ?? "" }
            var expected = ["about.tab.credits", "about.tab.privacy", "about.tab.algorithms"].map { model.text($0) }
            #if GLASS_SOLITAIRE_TIP_JAR
            expected.append(model.text("about.tab.support"))
            #endif
            #expect(labels == expected, "\(language) About tabs \(labels)")
            // The control sizes itself to its labels (the 460 pt frame is the width SwiftUI offers it),
            // and stays inside the 520 pt sheet. Auto-sized segments report width 0, so compare the
            // whole control with the text it shows: every label plus segment padding must fit.
            let font = control.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
            let textWidth = labels.reduce(CGFloat(0)) { $0 + ($1 as NSString).size(withAttributes: [.font: font]).width }
            let padding = CGFloat(control.segmentCount) * 16
            #expect(control.frame.width >= textWidth + padding, "\(language) tabs \(labels) need \(textWidth + padding) pt but the control is \(control.frame.width) pt")
            #expect(control.frame.width <= 520, "tab control width \(control.frame.width) exceeds the sheet")
            // Opening the sheet goes back to Credits.
            #expect(model.aboutTab == .credits)
            let marks = markers(in: content)
            #expect(marks.contains("about.credits"))
            #expect(marks.contains("about.privacy"))
            #expect(marks.contains("about.algorithms"))
            #if GLASS_SOLITAIRE_TIP_JAR
            #expect(marks.contains("about.support"))
            #else
            #expect(!marks.contains("about.support"))
            #endif
        }
    }

    /// Only a build compiled with the Tip Jar (`GLASS_SOLITAIRE_TIP_JAR`, off by default) links StoreKit.
    @Test func storeKitIsLinkedOnlyWhenTheTipJarIsCompiledIn() throws {
        let stub = try #require(Bundle.main.executableURL)
        // Debug builds keep the app code in GlassSolitaire.debug.dylib next to a small stub.
        let dylib = stub.deletingLastPathComponent().appendingPathComponent("GlassSolitaire.debug.dylib")
        let executable = FileManager.default.fileExists(atPath: dylib.path) ? dylib : stub
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/otool")
        process.arguments = ["-L", executable.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(decoding: data, as: UTF8.self)
        #expect(process.terminationStatus == 0)
        #expect(output.contains("SwiftUI.framework"), "otool did not list the app's frameworks")
        #if GLASS_SOLITAIRE_TIP_JAR
        #expect(output.contains("StoreKit.framework"), "Tip Jar build should link StoreKit")
        #else
        #expect(!output.contains("StoreKit.framework"), "builds without the Tip Jar must not link StoreKit")
        #endif
    }

    @Test func privacyTabSummarySaysTheAppIsLocalInBothLanguages() throws {
        #expect(StringCatalog.text("about.privacy.local", .en).contains("no telemetry"))
        #expect(StringCatalog.text("about.privacy.local", .ptBR).contains("telemetria"))
        #expect(StringCatalog.text("about.privacy.diagnostics", .en).contains("off by default"))
        #expect(StringCatalog.text("about.privacy.diagnostics", .ptBR).contains("desligado por padrão"))
        #expect(StringCatalog.text("about.privacy.tips", .en).contains("StoreKit"))
        #expect(StringCatalog.text("about.privacy.tips", .ptBR).contains("StoreKit"))
        let about = try String(contentsOf: Self.repoRoot.appendingPathComponent("Sources/GlassSolitaireApp/AboutView.swift"), encoding: .utf8)
        let privacy = try #require(about.range(of: "private struct PrivacyAboutView"))
        let body = String(about[privacy.lowerBound...])
        #expect(body.contains("about.privacy.local"))
        #expect(body.contains("about.privacy.diagnostics"))
        #expect(body.contains("#if GLASS_SOLITAIRE_TIP_JAR\n                Text(model.text(\"about.privacy.tips\"))"))
        #expect(body.contains("TipJarProducts.privacyPolicyURL"))
    }

    @Test func macAppStoreSchemeArchivesReleaseMASAndItsStoreKitFileHasThreeConsumables() throws {
        let scheme = try String(contentsOf: Self.repoRoot.appendingPathComponent("GlassSolitaire.xcodeproj/xcshareddata/xcschemes/GlassSolitaire-MAS.xcscheme"), encoding: .utf8)
        #expect(scheme.contains("GlassSolitaire.storekit"))
        let archive = try #require(scheme.range(of: "<ArchiveAction"))
        #expect(scheme[archive.lowerBound...].contains("buildConfiguration = \"Release-MAS\""))
        let info = try String(contentsOf: Self.repoRoot.appendingPathComponent("Resources/Info.plist"), encoding: .utf8)
        #expect(!info.contains("public.app-category.board-games"))
        #expect(info.contains("public.app-category.card-games"))
    }

    @Test func whatsNewDescribesThe200ReleaseInBothLanguages() throws {
        #expect(WhatsNewRelease.currentID == "2.1.2")
        #expect(StringCatalog.text("whatsNew.tab.features", .en) == "Features")
        #expect(StringCatalog.text("whatsNew.tab.features", .ptBR) == "Novidades")
        #expect(StringCatalog.text("whatsNew.tab.fixes", .en) == "Fixes")
        #expect(StringCatalog.text("whatsNew.tab.fixes", .ptBR) == "Correções")
        var features: [String]
        #if APP_STORE
        features = ["sky", "solverhint", "cathedraleinks", "glass", "games", "tables", "private", "native"]
        #expect(StringCatalog.text("whatsNew.games.title", .en).contains("220"))
        #expect(StringCatalog.text("whatsNew.tables.body", .en).contains("Itanhaém"))
        #expect(StringCatalog.text("whatsNew.tables.body", .ptBR).contains("Itanhaém"))
        #expect(StringCatalog.text("whatsNew.private.title", .en).contains("Private"))
        #expect(StringCatalog.text("whatsNew.private.title", .ptBR).contains("Privado"))
        // The free Mac App Store release has no Tip Jar, so What's New does not mention tips.
        for lang in [CatalogLanguage.en, CatalogLanguage.ptBR] {
            for field in ["title", "body"] {
                let value = StringCatalog.text("whatsNew.private.\(field)", lang).lowercased()
                #expect(!value.contains("tip") && !value.contains("gorjeta"), "whatsNew.private.\(field) mentions tips")
            }
        }
        #else
        features = ["sky", "solverhint", "cathedraleinks", "cathedrale", "privacytab", "sidebar", "motion"]
        #expect(StringCatalog.text("whatsNew.privacytab.title", .en).contains("Privacy"))
        #expect(StringCatalog.text("whatsNew.privacytab.title", .ptBR).contains("Privacidade"))
        #endif
        #expect(WhatsNewSheet.featureItems.map(\.id) == features)
        let fixes = ["tallcolumns", "playclock", "cascade", "draw3", "reflow", "drag", "layering", "voiceover"]
        #expect(WhatsNewSheet.fixItems.map(\.id) == fixes)
        #expect(StringCatalog.text("whatsNew.draw3.title", .en).contains("waste"))
        #expect(StringCatalog.text("whatsNew.draw3.title", .ptBR).contains("descarte"))
        #expect(StringCatalog.text("whatsNew.draw3.body", .en).contains("Draw 3"))
        #expect(StringCatalog.text("whatsNew.draw3.body", .ptBR).contains("Klondike (3 Cartas)"))
        #expect(!StringCatalog.text("whatsNew.draw3.body", .ptBR).contains("Draw 3"))
        let view = try String(contentsOf: Self.repoRoot.appendingPathComponent("Sources/GlassSolitaireApp/WhatsNewView.swift"), encoding: .utf8)
        #expect(view.contains(".pickerStyle(.segmented)"), "What's New should use a native segmented tab control")
        for id in features + fixes {
            #expect(view.contains("WhatsNewItem(id: \"\(id)\""), "What's New should list \(id)")
            for lang in [CatalogLanguage.en, CatalogLanguage.ptBR] {
                for field in ["title", "body"] {
                    let value = StringCatalog.text("whatsNew.\(id).\(field)", lang)
                    #expect(!value.isEmpty && value != "whatsNew.\(id).\(field)", "missing whatsNew.\(id).\(field)")
                    for bad in ["Pantone", "Paciência de Bruxo"] {
                        #expect(!value.contains(bad), "\(bad) in whatsNew.\(id).\(field)")
                    }
                }
            }
        }
        // Features are for players: bug fixes live only on the Fixes tab.
        for fix in fixes {
            #expect(!features.contains(fix))
        }
        // The 1.1.2 notes stay in the catalog as the previous release, but the sheet no longer lists them.
        for stale in ["look", "shortcuts", "fpshud", "storage", "polish", "volume", "store", "abouttabs"] {
            #expect(!view.contains("WhatsNewItem(id: \"\(stale)\""), "stale item \(stale) is still on the 2.0.0 sheet")
        }
    }

}
