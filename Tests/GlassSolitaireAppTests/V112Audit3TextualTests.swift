import Foundation
import Testing
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

/// Audit 3 of 4 (textual and terminology, EN + pt-BR).
@Suite struct V112Audit3TextualTests {
    private static func source(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    @Test func solverStrategyNamesKeepThePickerGenderEverywhere() {
        #expect(StringCatalog.text("solver.strategy.exact", .ptBR) == "Exata")
        #expect(StringCatalog.text("solver.strategy.heuristic", .ptBR) == "Heurística")
        let surfaces = [
            StringCatalog.text("whatsNew.fpshud.body", .ptBR),
            StringCatalog.text("about.algo.future", .ptBR),
            StringCatalog.text("about.algo.heuristic.p1", .ptBR),
            StringCatalog.text("solver.strategy.note.automatic", .ptBR),
            StringCatalog.text("solver.strategy.note.exact", .ptBR),
            StringCatalog.text("solver.strategy.note.heuristic", .ptBR),
        ]
        for text in surfaces {
            #expect(!text.contains("Exato"), "masculine Exato in: \(text)")
            #expect(!text.contains("Heurístico"), "masculine Heurístico in: \(text)")
        }
        #expect(StringCatalog.text("whatsNew.fpshud.body", .ptBR).contains("Automático, Exata e Heurística"))
        #expect(StringCatalog.text("about.algo.future", .ptBR).contains("Automático, Exata ou Heurística"))
    }

    @Test func findSolvableDealsSheetTitleMatchesTheButton() {
        for language in CatalogLanguage.allCases {
            #expect(StringCatalog.text("solvable.search", language) == StringCatalog.text("solvable.find", language))
            #expect(!StringCatalog.text("solvable.find", language).contains("…"))
            #expect(!StringCatalog.text("solvable.search", language).contains("…"))
        }
        #expect(StringCatalog.text("solvable.search", .en) == "Find Solvable Deals")
    }

    @Test func solvableDealConfirmationButtonNamesTheDeal() {
        #expect(StringCatalog.text("deal.confirm.newSolvableDeal.confirm", .ptBR) == "Nova distribuição solucionável")
        #expect(StringCatalog.text("deal.confirm.newSolvableDeal.confirm", .en) == "New Solvable Deal")
    }

    @Test func playAMoveIntentIsTranslatedInPortuguese() throws {
        let pt = try #require(Bundle.main.path(forResource: "pt-BR", ofType: "lproj").flatMap(Bundle.init(path:)))
        #expect(pt.localizedString(forKey: "Play a Move", value: nil, table: "Localizable") == "Fazer uma jogada")
        #expect(pt.localizedString(forKey: "#!SET#!_Play a move in ${applicationName}[2]", value: nil, table: "AppShortcuts") == "Fazer uma jogada no ${applicationName}")
    }

    @Test func retiredNamesAndTableauWordingStayOut() throws {
        let files = [
            "Sources/GlassSolitaireEngine/Localization/StringCatalog.swift",
            "Sources/GlassSolitaireEngine/Localization/GameTranslations.swift",
            "Sources/GlassSolitaireApp/HelpStrings.swift",
            "Sources/GlassSolitaireApp/Intents/Localizable.xcstrings",
            "Sources/GlassSolitaireApp/Intents/AppShortcuts.xcstrings",
            "README.md",
        ]
        let retired = ["Pan" + "tone", "Bru" + "xo"]
        for file in files {
            let text = try Self.source(file)
            for bad in retired {
                #expect(!text.localizedCaseInsensitiveContains(bad), "\(bad) in \(file)")
            }
        }
        for language in CatalogLanguage.allCases {
            for (key, value) in StringCatalog.table(language) {
                for bad in retired {
                    #expect(!value.localizedCaseInsensitiveContains(bad), "\(bad) in \(key)")
                }
            }
        }
        for key in HelpContent.keys {
            let pt = HelpContent.text(key, .ptBR)
            #expect(!pt.localizedCaseInsensitiveContains("tableau"), "tableau in pt-BR help \(key)")
        }
        #expect(HelpContent.text("help.math.seen.p2", .ptBR).contains("colunas do tabuleiro"))
    }

    @Test func updateStringsFillTheVersionPlaceholder() {
        for language in CatalogLanguage.allCases {
            for key in ["update.notice.title", "update.available.title", "update.upToDate.message"] {
                let filled = StringCatalog.updateText(key, language, version: "1.1.2")
                #expect(!filled.contains("%"), "raw placeholder in \(key)")
                #expect(filled.contains("1.1.2"), "version missing in \(key)")
            }
        }
    }
}
