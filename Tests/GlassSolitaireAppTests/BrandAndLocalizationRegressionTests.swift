import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@Suite("Localization & Brand Consistency Regression")
struct BrandAndLocalizationRegressionTests {
    @Test("EN and pt-BR catalogs have 100% key parity and no empty values")
    func localizationKeyParity() {
        let en = StringCatalog.table(.en)
        let pt = StringCatalog.table(.ptBR)
        #expect(Set(en.keys) == Set(pt.keys))
        for (k, v) in en {
            #expect(!v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty EN value for \(k)")
        }
        for (k, v) in pt {
            #expect(!v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty pt-BR value for \(k)")
        }
    }

    @Test("Approved brand, Frisco deck, and Internal Light preset names match in EN and pt-BR")
    func approvedBrandAndPresetNames() {
        let en = StringCatalog.table(.en)
        let pt = StringCatalog.table(.ptBR)

        // App name stays Glass Solitaire in both languages
        #expect(en["app.title"] == "Glass Solitaire")
        #expect(pt["app.title"] == "Glass Solitaire")

        // Frisco deck variations
        #expect(en["settings.friscoClassic"] == "Frisco — Classic")
        #expect(pt["settings.friscoClassic"] == "Frisco — Clássico")
        #expect(en["settings.friscoMonochrome"] == "Frisco — Monochrome")
        #expect(pt["settings.friscoMonochrome"] == "Frisco — Monocromático")
        #expect(en["settings.friscoEtched"] == "Frisco — Etched")
        #expect(pt["settings.friscoEtched"] == "Frisco — Gravado")

        // Classic deck
        #expect(en["settings.classicCards"] == "Classic")
        #expect(pt["settings.classicCards"] == "Clássico")

        // Internal Light presets
        #expect(en["settings.friscoGlow.goldenGate"] == "Golden Gate")
        #expect(pt["settings.friscoGlow.goldenGate"] == "Golden Gate")
        #expect(en["settings.friscoGlow.theBay"] == "The Bay")
        #expect(pt["settings.friscoGlow.theBay"] == "The Bay")
        #expect(en["settings.friscoGlow.fogCity"] == "Fog City")
        #expect(pt["settings.friscoGlow.fogCity"] == "Fog City")
        #expect(en["settings.friscoGlow.custom"] == "Custom")
        #expect(pt["settings.friscoGlow.custom"] == "Personalizada")
    }

    @Test("Zero leftover PySol, San Francisco, or Built-in Cards in user-visible UI strings (excluding Credits/About heritage)")
    func zeroLegacyBrandLeakage() {
        let allowedPySolFCKeys: Set<String> = [
            "about.original.intro",
            "help.math.prng.note",
            "help.math.credits.p1"
        ]
        let forbidden = ["San Francisco", "Cartas internas", "Built-in Cards", "Sea Glass", "Água-marinha"]

        for lang in [CatalogLanguage.en, CatalogLanguage.ptBR] {
            for (key, value) in StringCatalog.table(lang) {
                for bad in forbidden {
                    #expect(!value.contains(bad), "Forbidden '\(bad)' in StringCatalog[\(lang)][\(key)]: \(value)")
                }
                if !allowedPySolFCKeys.contains(key) {
                    #expect(!value.contains("PySol"), "Unexpected 'PySol' in StringCatalog[\(lang)][\(key)]: \(value)")
                }
            }
            for line in HelpContent.lines {
                let value = lang == .en ? line.en : line.ptBR
                for bad in forbidden {
                    #expect(!value.contains(bad), "Forbidden '\(bad)' in HelpContent[\(lang)][\(line.key)]: \(value)")
                }
                if !allowedPySolFCKeys.contains(line.key) {
                    #expect(!value.contains("PySol"), "Unexpected 'PySol' in HelpContent[\(lang)][\(line.key)]: \(value)")
                }
            }
        }
    }

    @Test("Help and What's New use consistent Apple HIG shortcut symbols and accurate 220-game count")
    func consistentShortcutsAndGameCount() {
        for lang in [CatalogLanguage.en, CatalogLanguage.ptBR] {
            let table = StringCatalog.table(lang)
            #expect(table["whatsNew.look.body"]?.isEmpty == false)
            #expect(table["whatsNew.shortcuts.body"]?.isEmpty == false)
            #expect(table["whatsNew.fpshud.title"]?.isEmpty == false)
            #expect(table["whatsNew.fpshud.body"]?.isEmpty == false)
            // Since v1.1.2 the What's New items describe the solver choice and shared solver deals.
            #expect(table["whatsNew.storage.body"]?.contains("SQLite") == true)
            #expect(table["whatsNew.storage.body"]?.isEmpty == false)
            for key in ["whatsNew.look.body", "whatsNew.shortcuts.body", "whatsNew.fpshud.body", "whatsNew.storage.body", "whatsNew.polish.body"] {
                let value = table[key] ?? ""
                for spelled in ["Command", "Shift", "Option", "Control"] {
                    #expect(!value.contains(spelled), "Spelled-out modifier '\(spelled)' in \(key) [\(lang)]: \(value)")
                }
            }
            #expect(table["whatsNew.polish.body"]?.isEmpty == false)
            #expect(HelpContent.text("help.math.credits.p1", lang).contains("220"))
        }
    }

    @Test("Sources/GlassSolitaireApp has no hardcoded legacy PySol or San Francisco UI literals")
    func zeroHardcodedLegacyLiteralsInAppSources() throws {
        let testFile = URL(fileURLWithPath: #filePath)
        let repoRoot = testFile.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let appSources = repoRoot.appendingPathComponent("Sources/GlassSolitaireApp", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: appSources, includingPropertiesForKeys: nil))

        // Only explicit heritage links/credits (AboutView, HelpStrings) and legacy UserDefaults migration key (AppModel)
        // may mention PySol / PySolFC.
        let allowedPySolLines: [(file: String, substring: String)] = [
            ("AboutView.swift", "PySolFC"),
            ("AboutView.swift", "pysolfc.sourceforge.io"),
            ("AboutView.swift", "Author of PySol"),
            ("AboutView.swift", "PySol:"),
            ("AboutView.swift", "PySol "),
            ("HelpStrings.swift", "PySolFC"),
            ("AppModel.swift", "PySolNative.felt"),
        ]

        let literalRegex = try NSRegularExpression(pattern: #""([^"\\]|\\.)*""#)
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let fileName = url.lastPathComponent
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: .newlines)
            for (idx, line) in lines.enumerated() {
                let nsLine = line as NSString
                let matches = literalRegex.matches(in: line, range: NSRange(location: 0, length: nsLine.length))
                for m in matches {
                    let literal = nsLine.substring(with: m.range)
                    #expect(!literal.contains("San Francisco"), "Hardcoded 'San Francisco' literal in \(fileName):\(idx + 1): \(literal)")
                    if literal.contains("PySol") {
                        let allowed = allowedPySolLines.contains { $0.file == fileName && line.contains($0.substring) }
                        #expect(allowed, "Unexpected hardcoded 'PySol' literal in \(fileName):\(idx + 1): \(literal)")
                    }
                }
            }
        }
    }

    @Test("Bundle version in the Xcode project matches WhatsNewRelease.currentID")
    func bundleVersionMatchesWhatsNewRelease() throws {
        let testFile = URL(fileURLWithPath: #filePath)
        let repoRoot = testFile.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let infoPlist = try String(contentsOf: repoRoot.appendingPathComponent("Resources/Info.plist"), encoding: .utf8)
        let expectedPlist = "<key>CFBundleShortVersionString</key>\n\t<string>$(MARKETING_VERSION)</string>"
        #expect(infoPlist.contains(expectedPlist), "Resources/Info.plist CFBundleShortVersionString must come from MARKETING_VERSION")

        let project = try String(contentsOf: repoRoot.appendingPathComponent("GlassSolitaire.xcodeproj/project.pbxproj"), encoding: .utf8)
        let versions = project.split(separator: "\n").compactMap { line -> String? in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("MARKETING_VERSION = ") else { return nil }
            return String(trimmed.dropFirst("MARKETING_VERSION = ".count))
                .trimmingCharacters(in: CharacterSet(charactersIn: ";"))
                .trimmingCharacters(in: .whitespaces)
        }
        #expect(!versions.isEmpty, "GlassSolitaire.xcodeproj must set MARKETING_VERSION")
        for version in versions {
            #expect(version == WhatsNewRelease.currentID, "MARKETING_VERSION \(version) must match WhatsNewRelease.currentID (\(WhatsNewRelease.currentID))")
        }
    }
}
