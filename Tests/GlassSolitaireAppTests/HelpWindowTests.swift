
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
private func helpModel(_ tag: String) throws -> (AppModel, URL) {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-" + tag + "-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return (AppModel(storeDirectory: dir), dir)
}

@Suite struct HelpWindowTests {
    @Test func everyTopicHasATitleAndContentInBothLanguages() {
        #expect(HelpTopic.allCases.count == 7)
        for language in CatalogLanguage.allCases {
            for topic in HelpTopic.allCases {
                let title = HelpContent.text(topic.titleKey, language)
                #expect(title != topic.titleKey && !title.isEmpty, "\(topic) \(language)")
                let sections = HelpContent.sections(for: topic)
                #expect(!sections.isEmpty, "\(topic)")
                let blocks = sections.flatMap(\.blocks)
                #expect(!blocks.isEmpty, "\(topic)")
                #expect(HelpContent.searchText(for: topic, language: language).count > title.count + 20)
            }
        }
        #expect(HelpContent.text("help.topic.gettingStarted", .ptBR) == "Primeiros passos")
        #expect(HelpContent.text("help.topic.gettingStarted", .en) == "Getting Started")
    }

    @Test func helpStringsHaveNoMissingOrEmptyTranslations() {
        #expect(HelpContent.missingKeys() == [])
        for language in CatalogLanguage.allCases {
            for key in ["help.menu", "help.window", "help.search", "help.rules.category"] {
                #expect(HelpContent.text(key, language) != key)
            }
        }
        #expect(HelpContent.text("help.menu", .ptBR) == "Ajuda do Glass Solitaire")
        #expect(HelpContent.text("help.menu", .en) == "Glass Solitaire Help")
    }

    @Test func automaticSolverHelpCoversEveryGame() {
        let english = HelpContent.text("help.hint.auto.p1", .en)
        let portuguese = HelpContent.text("help.hint.auto.p1", .ptBR)
        #expect(english.contains("for every game"))
        #expect(portuguese.contains("em todos os jogos"))
        #expect(!english.localizedCaseInsensitiveContains("favorite"))
        #expect(!portuguese.localizedCaseInsensitiveContains("favorito"))
    }

    @Test func keepMiningHelpNamesTheLongerLimit() {
        let english = HelpContent.text("help.hint.mine.p1", .en)
        let portuguese = HelpContent.text("help.hint.mine.p1", .ptBR)
        #expect(english.contains("Keep Mining"))
        #expect(portuguese.contains("Deixar minerando"))
        #expect(english.contains("Could not determine"))
        #expect(portuguese.contains("Não consegui determinar"))
        #expect(StringCatalog.text("solver.mine", .en) == "Keep Mining")
        #expect(StringCatalog.text("solver.mine", .ptBR) == "Deixar minerando")
    }

    @Test func searchFindsMathAndShortcutTopicsInBothLanguages() {
        #expect(HelpContent.topics(matching: "", language: .en) == HelpTopic.allCases)
        #expect(HelpContent.topics(matching: "52!", language: .en).contains(.math))
        #expect(HelpContent.topics(matching: "52!", language: .ptBR).contains(.math))
        #expect(HelpContent.topics(matching: "PRNG", language: .ptBR) == [.math])
        #expect(HelpContent.topics(matching: "DFS", language: .en).contains(.math))
        #expect(HelpContent.topics(matching: "canonicalização", language: .ptBR) == [.math])
        #expect(HelpContent.topics(matching: "canonicalizacao", language: .ptBR) == [.math])
        #expect(HelpContent.topics(matching: "xorshift", language: .en) == [.math])
        #expect(HelpContent.topics(matching: "atalhos", language: .ptBR).contains(.shortcuts))
        #expect(HelpContent.topics(matching: "shortcuts", language: .en).contains(.shortcuts))
        #expect(HelpContent.topics(matching: "⌘ Z", language: .en).contains(.shortcuts))
        #expect(HelpContent.topics(matching: "primeiros passos", language: .ptBR).contains(.gettingStarted))
        #expect(HelpContent.topics(matching: "zzz-nothing-here", language: .en).isEmpty)
    }

    @Test func shortcutTableMatchesTheMenuCatalog() {
        var listed: Set<String> = []
        for section in HelpContent.sections(for: .shortcuts) {
            for block in section.blocks {
                if case .shortcuts(let rows) = block {
                    for row in rows { listed.insert(row.keys.joined()) }
                }
            }
        }
        let glyphs: [String: String] = ["⌘": "cmd", "⇧": "shift", "⌥": "opt", "⌃": "ctrl", "␣": "space"]
        var shown: Set<String> = []
        for keys in listed {
            var mods: [String] = []
            var key = ""
            for ch in keys.map(String.init) {
                if let m = glyphs[ch], ch != "␣" { mods.append(m) } else { key = glyphs[ch] ?? ch.lowercased() }
            }
            let order = ["ctrl", "opt", "shift", "cmd"]
            shown.insert((order.filter { mods.contains($0) } + [key]).joined(separator: "-"))
        }
        // The Help item is not a MenuAction; Command-? is Shift-Command-/ on the keyboard.
        var real = Set(MenuAction.allCases.compactMap { MenuCatalog.shortcut(for: $0)?.signature })
        real.insert("cmd-?")
        #expect(shown == real, "help: \(shown.sorted()) menu: \(real.sorted())")
    }

    @Test @MainActor func currentGameRulesFollowTheOpenGame() throws {
        let (model, dir) = try helpModel("help-rules")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("klondike")
        let klondike = try #require(GameCatalog.allMetadata.first { $0.id == "klondike" })
        #expect(model.rulesText(klondike) == model.rulesText(model.game.metadata))
        model.selectGame("freecell")
        let freecell = try #require(GameCatalog.allMetadata.first { $0.id == "freecell" })
        #expect(model.game.metadata.id == "freecell")
        #expect(model.rulesText(model.game.metadata) == model.rulesText(freecell))
        #expect(model.rulesText(freecell) != model.rulesText(klondike))
        #expect(!model.rulesText(freecell).isEmpty)
        // Searching the rules text reaches the rules topic.
        let word = model.rulesText(freecell).split(separator: " ").first.map(String.init) ?? ""
        #expect(HelpContent.topics(matching: word, language: model.catalogLanguage, rulesText: model.rulesText(freecell)).contains(.rules))
    }

    @Test @MainActor func helpFollowsTheAppLanguage() throws {
        let (model, dir) = try helpModel("help-language")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.languageOverride = .ptBR
        #expect(HelpContent.text("help.topic.rules", model.catalogLanguage) == "Regras do jogo atual")
        model.languageOverride = .en
        #expect(HelpContent.text("help.topic.rules", model.catalogLanguage) == "Current Game Rules")
    }

    @Test func relaxedSpacingIsTheDefault() throws {
        #expect(PlayerProfile().cardSpacing == .relaxed)
        let saved = try JSONDecoder().decode(PlayerProfile.self, from: Data(#"{"cardSpacing":"compact"}"#.utf8))
        #expect(saved.cardSpacing == .compact)
    }
}

@Suite struct HelpShortcutSymbolTests {
    @Test func helpNeverSpellsOutModifierKeys() {
        let words = ["Command", "Cmd", "Shift", "Option", "Control", "Ctrl", "Opt", "Comando", "Opção", "Controle", "Espaço", "Space"]
        for line in HelpContent.lines where !line.key.hasPrefix("help.keywords.") {
            for text in [line.en, line.ptBR] {
                for word in words {
                    let pattern = "\\b" + word + "\\b"
                    #expect(text.range(of: pattern, options: .regularExpression) == nil, "\(line.key): \(word)")
                }
            }
        }
        let undo = HelpContent.text("help.start.undo.p1", .ptBR)
        #expect(undo.contains("⌘Z") && undo.contains("⇧⌘Z"))
    }

    @Test func shortcutKeycapsFollowAppleModifierOrder() {
        let order = ["⌃", "⌥", "⇧", "⌘"]
        for section in HelpContent.sections(for: .shortcuts) {
            for block in section.blocks {
                guard case .shortcuts(let rows) = block else { continue }
                for row in rows {
                    let mods = row.keys.dropLast()
                    #expect(mods.allSatisfy { order.contains($0) }, "\(row.keys)")
                    let ranks = mods.compactMap { order.firstIndex(of: $0) }
                    #expect(ranks == ranks.sorted() && Set(ranks).count == ranks.count, "\(row.keys)")
                    #expect(!order.contains(row.keys.last ?? ""), "\(row.keys)")
                }
            }
        }
    }

    @Test func voiceOverReadsShortcutSymbolsAsWords() {
        #expect(HelpContent.spokenShortcut("⇧⌘Z", .en) == "Shift Command Z")
        #expect(HelpContent.spokenShortcut("⌥⌘C", .ptBR) == "Opção Comando C")
        #expect(HelpContent.spokenShortcut("⌃⌘S", .en) == "Control Command S")
        #expect(HelpContent.spokenShortcut("␣", .ptBR) == "Espaço")
        #expect(HelpContent.spokenShortcut("pressione ␣ para comprar", .ptBR) == "pressione Espaço para comprar")
        #expect(HelpContent.spokenShortcut("⌘. stops", .en) == "Command . stops")
    }
}


@Suite struct HelpShortcutDispatchTests {
    @Test func helpShortcutMatchesAcrossKeyboardLayouts() {
        // Direct ⌘? (keyboards with an unshifted ? key).
        #expect(GameWindows.isHelpShortcut(flags: .command, characters: "?", charactersIgnoringModifiers: "?"))
        // US and Brazilian - Pro layouts where Shift+/ types "?".
        #expect(GameWindows.isHelpShortcut(flags: [.command, .shift], characters: "?", charactersIgnoringModifiers: "?"))
        #expect(GameWindows.isHelpShortcut(flags: [.command, .shift], characters: "?", charactersIgnoringModifiers: "/"))
        #expect(GameWindows.isHelpShortcut(flags: [.command, .shift], characters: "/", charactersIgnoringModifiers: "/"))
        // Unrelated shortcuts must not trigger Help.
        #expect(!GameWindows.isHelpShortcut(flags: .command, characters: "/", charactersIgnoringModifiers: "/"))
        #expect(!GameWindows.isHelpShortcut(flags: [.command, .option], characters: "?", charactersIgnoringModifiers: "w"))
        #expect(!GameWindows.isHelpShortcut(flags: [.command, .control], characters: "?", charactersIgnoringModifiers: "?"))
        #expect(!GameWindows.isHelpShortcut(flags: [], characters: "?", charactersIgnoringModifiers: "?"))
    }

    @Test @MainActor func helpWindowOpenInvokesRegisteredOpener() {
        var opened = 0
        HelpWindow.register { opened += 1 }
        HelpWindow.open()
        #expect(opened == 1)
    }
}
