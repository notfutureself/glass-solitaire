import Foundation
import Testing
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

@Suite struct TextualConsistencyStage3AppTests {
    @Test func helpWindowIdentifierNoLongerUsesTheOldName() {
        #expect(HelpWindow.sceneID == "glass-solitaire-help")
        #expect(!HelpWindow.sceneID.localizedCaseInsensitiveContains("pysol"))
    }

    @Test func visibleHelpAndCatalogShortcutsUseAppleSymbols() {
        let words = ["Command", "Cmd", "Option", "Control", "Ctrl", "Comando", "Opção", "Controle"]
        for line in HelpContent.lines where !line.key.hasPrefix("help.keywords.") {
            for text in [line.en, line.ptBR] {
                for word in words {
                    #expect(text.range(of: "\\b" + word + "\\b", options: .regularExpression) == nil, "\(line.key): \(word)")
                }
            }
        }
        for language in CatalogLanguage.allCases {
            for (key, value) in StringCatalog.table(language) where !key.hasPrefix("game.") {
                for word in words {
                    #expect(value.range(of: "\\b" + word + "\\b", options: .regularExpression) == nil, "\(key) \(language): \(word)")
                }
            }
        }
        #expect(HelpContent.text("help.start.undo.p1", .en).contains("⌘Z"))
        #expect(HelpContent.text("help.start.undo.p1", .ptBR).contains("⇧⌘Z"))
        #expect(HelpContent.text("help.start.games.p1", .en).contains("⌘F"))
    }

    @Test func portugueseVoiceOverSpeaksModifierNamesInPortuguese() {
        #expect(HelpContent.spokenShortcut("⌘Z", .ptBR) == "Comando Z")
        #expect(HelpContent.spokenShortcut("⇧⌘Z", .ptBR) == "Shift Comando Z")
        #expect(HelpContent.spokenShortcut("⌃⌘S", .ptBR) == "Controle Comando S")
        #expect(HelpContent.spokenShortcut("⌘Z", .en) == "Command Z")
    }

    @Test func portugueseHelpSaysTabuleiroRatherThanTableau() {
        #expect(HelpContent.text("help.math.seen.p2", .ptBR).contains("tabuleiro"))
        #expect(!HelpContent.text("help.math.seen.p2", .ptBR).localizedCaseInsensitiveContains("tableau"))
    }
}
