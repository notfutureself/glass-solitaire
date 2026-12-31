
import Foundation
import GlassSolitaireEngine

/// One entry of the Help sidebar.
enum HelpTopic: String, CaseIterable, Identifiable, Hashable, Sendable {
    case gettingStarted
    case shortcuts
    case hintsSolver
    case math
    case appearance
    case diagnostics
    case rules

    var id: String { rawValue }

    var titleKey: String { "help.topic." + rawValue }

    var symbol: String {
        switch self {
        case .gettingStarted: "sparkles"
        case .shortcuts: "keyboard"
        case .hintsSolver: "lightbulb"
        case .math: "function"
        case .appearance: "paintpalette"
        case .diagnostics: "stethoscope"
        case .rules: "book.closed"
        }
    }
}

/// A keyboard shortcut shown as keycaps.
struct HelpShortcut: Hashable, Sendable {
    var keys: [String]
    var labelKey: String
}

enum HelpBlock: Hashable, Sendable {
    case paragraph(String)
    case bullets([String])
    case formula([String])
    case callout(String, symbol: String)
    case shortcuts([HelpShortcut])
    case credits([String])
    case currentGameRules
}

struct HelpSection: Identifiable, Hashable, Sendable {
    var id: String
    var titleKey: String?
    var blocks: [HelpBlock]
}

struct HelpLine: Sendable {
    var key: String
    var en: String
    var ptBR: String
}

enum HelpContent {
    /// Text of a Help string in one language. Keys outside the Help table fall back to the
    /// app catalog (menu titles, solver verdicts, credits). A missing key comes back as itself.
    static func text(_ key: String, _ language: CatalogLanguage) -> String {
        if let line = index[key] {
            return language == .en ? line.en : line.ptBR
        }
        return StringCatalog.text(key, language)
    }

    static var keys: [String] { lines.map(\.key) }

    static func missingKeys() -> [String] {
        var missing: [String] = []
        var seen: Set<String> = []
        for line in lines where !seen.insert(line.key).inserted {
            missing.append("duplicate:" + line.key)
        }
        for line in lines where line.en.trimmingCharacters(in: .whitespaces).isEmpty
            || line.ptBR.trimmingCharacters(in: .whitespaces).isEmpty {
            missing.append(line.key)
        }
        for language in CatalogLanguage.allCases {
            for topic in HelpTopic.allCases {
                for key in referencedKeys(topic) where text(key, language) == key {
                    missing.append(key)
                }
            }
        }
        return Array(Set(missing)).sorted()
    }

    private static let index: [String: HelpLine] = {
        var map: [String: HelpLine] = [:]
        for line in lines { map[line.key] = line }
        return map
    }()

    static func referencedKeys(_ topic: HelpTopic) -> [String] {
        var keys = [topic.titleKey, "help.keywords." + topic.rawValue]
        for section in sections(for: topic) {
            if let title = section.titleKey { keys.append(title) }
            for block in section.blocks {
                switch block {
                case .paragraph(let key), .callout(let key, _):
                    keys.append(key)
                case .bullets(let list), .formula(let list), .credits(let list):
                    keys.append(contentsOf: list)
                case .shortcuts(let list):
                    keys.append(contentsOf: list.map(\.labelKey))
                case .currentGameRules:
                    break
                }
            }
        }
        return keys
    }

    static func sections(for topic: HelpTopic) -> [HelpSection] {
        switch topic {
        case .gettingStarted: gettingStarted
        case .shortcuts: shortcuts
        case .hintsSolver: hintsSolver
        case .math: math
        case .appearance: appearance
        case .diagnostics: diagnostics
        case .rules: rules
        }
    }

    /// Topics whose title, keywords, or section text contain every word of the query.
    /// An empty query returns every topic. The open game's rules join the rules topic.
    static func topics(matching query: String, language: CatalogLanguage, rulesText: String = "") -> [HelpTopic] {
        let words = normalized(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return HelpTopic.allCases }
        return HelpTopic.allCases.filter { topic in
            var haystack = normalized(searchText(for: topic, language: language))
            if topic == .rules { haystack += "\n" + normalized(rulesText) }
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    static func searchText(for topic: HelpTopic, language: CatalogLanguage) -> String {
        var parts = [text(topic.titleKey, language), text("help.keywords." + topic.rawValue, language)]
        for section in sections(for: topic) {
            if let title = section.titleKey { parts.append(text(title, language)) }
            for block in section.blocks {
                switch block {
                case .paragraph(let key), .callout(let key, _):
                    parts.append(text(key, language))
                case .bullets(let list), .formula(let list), .credits(let list):
                    parts.append(contentsOf: list.map { text($0, language) })
                case .shortcuts(let list):
                    for shortcut in list {
                        parts.append(text(shortcut.labelKey, language))
                        parts.append(shortcut.keys.joined(separator: " "))
                    }
                case .currentGameRules:
                    break
                }
            }
        }
        return parts.joined(separator: "\n")
    }

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static let gettingStarted: [HelpSection] = [
        HelpSection(id: "start.play", titleKey: "help.start.play.title", blocks: [
            .paragraph("help.start.play.p1"),
            .bullets([
                "help.start.play.click",
                "help.start.play.double",
                "help.start.play.drag",
                "help.start.play.stock",
                "help.start.play.auto"
            ])
        ]),
        HelpSection(id: "start.undo", titleKey: "help.start.undo.title", blocks: [
            .paragraph("help.start.undo.p1")
        ]),
        HelpSection(id: "start.deals", titleKey: "help.start.deals.title", blocks: [
            .paragraph("help.start.deals.p1"),
            .paragraph("help.start.deals.p2")
        ]),
        HelpSection(id: "start.games", titleKey: "help.start.games.title", blocks: [
            .paragraph("help.start.games.p1")
        ])
    ]

    private static let shortcuts: [HelpSection] = [
        HelpSection(id: "keys.deals", titleKey: "help.keys.deals.title", blocks: [
            .shortcuts([
                HelpShortcut(keys: ["⌘", "N"], labelKey: "toolbar.newDeal"),
                HelpShortcut(keys: ["⌃", "⌘", "N"], labelKey: "menu.newDealImmediate"),
                HelpShortcut(keys: ["⌥", "⌘", "N"], labelKey: "solvable.newDeal"),
                HelpShortcut(keys: ["⌘", "R"], labelKey: "toolbar.restartDeal"),
                HelpShortcut(keys: ["⌥", "⌘", "["], labelKey: "deal.previous"),
                HelpShortcut(keys: ["⌥", "⌘", "]"], labelKey: "deal.next"),
                HelpShortcut(keys: ["⇧", "⌘", "N"], labelKey: "toolbar.surprise"),
                HelpShortcut(keys: ["⌘", "["], labelKey: "toolbar.back")
            ])
        ]),
        HelpSection(id: "keys.play", titleKey: "help.keys.play.title", blocks: [
            .shortcuts([
                HelpShortcut(keys: ["⌘", "Z"], labelKey: "toolbar.undo"),
                HelpShortcut(keys: ["⇧", "⌘", "Z"], labelKey: "toolbar.redo"),
                HelpShortcut(keys: ["H"], labelKey: "toolbar.hint"),
                HelpShortcut(keys: ["⇧", "⌘", "A"], labelKey: "toolbar.autoComplete"),
                HelpShortcut(keys: ["␣"], labelKey: "menu.dealFromStock"),
                HelpShortcut(keys: ["⌥", "⌘", "R"], labelKey: "toolbar.rules"),
                HelpShortcut(keys: ["⌘", "?"], labelKey: "help.menu")
            ]),
            .callout("help.keys.noShortcut", symbol: "info.circle")
        ]),
        HelpSection(id: "keys.solver", titleKey: "help.keys.solver.title", blocks: [
            .shortcuts([
                HelpShortcut(keys: ["⌥", "⌘", "C"], labelKey: "solver.check"),
                HelpShortcut(keys: ["⌘", "."], labelKey: "menu.stopSolver")
            ])
        ]),
        HelpSection(id: "keys.view", titleKey: "help.keys.view.title", blocks: [
            .shortcuts([
                HelpShortcut(keys: ["⌘", "F"], labelKey: "menu.find"),
                HelpShortcut(keys: ["⌃", "⌘", "S"], labelKey: "help.keys.toggleSidebar"),
                HelpShortcut(keys: ["⌘", "1"], labelKey: "sidebar.games"),
                HelpShortcut(keys: ["⌘", "2"], labelKey: "sidebar.current"),
                HelpShortcut(keys: ["⌘", ","], labelKey: "sidebar.settings"),
                HelpShortcut(keys: ["⇧", "⌘", "0"], labelKey: "menu.showGame"),
                HelpShortcut(keys: ["⌥", "⌘", "F"], labelKey: "menu.fpsHUD")
            ])
        ])
    ]

    private static let hintsSolver: [HelpSection] = [
        HelpSection(id: "hint.cycle", titleKey: "help.hint.cycle.title", blocks: [
            .paragraph("help.hint.cycle.p1"),
            .paragraph("help.hint.cycle.p2")
        ]),
        HelpSection(id: "hint.solver", titleKey: "help.hint.solver.title", blocks: [
            .paragraph("help.hint.solver.p1")
        ]),
        HelpSection(id: "hint.auto", titleKey: "help.hint.auto.title", blocks: [
            .paragraph("help.hint.auto.p1"),
            .paragraph("help.hint.auto.p2")
        ]),
        HelpSection(id: "hint.mine", titleKey: "help.hint.mine.title", blocks: [
            .paragraph("help.hint.mine.p1")
        ]),
        HelpSection(id: "hint.verdicts", titleKey: "help.hint.verdicts.title", blocks: [
            .bullets([
                "help.hint.verdicts.winnable",
                "help.hint.verdicts.unwinnable",
                "help.hint.verdicts.undetermined"
            ]),
            .callout("solver.caveat", symbol: "eye")
        ]),
        HelpSection(id: "hint.solvable", titleKey: "help.hint.solvable.title", blocks: [
            .paragraph("help.hint.solvable.p1"),
            .paragraph("help.hint.solvable.p2")
        ])
    ]

    private static let math: [HelpSection] = [
        HelpSection(id: "math.space", titleKey: "help.math.space.title", blocks: [
            .paragraph("help.math.space.p1"),
            .formula(["help.math.space.f1"]),
            .paragraph("help.math.space.p2"),
            .formula(["help.math.space.f2"])
        ]),
        HelpSection(id: "math.prng", titleKey: "help.math.prng.title", blocks: [
            .paragraph("help.math.prng.p1"),
            .formula([
                "help.math.prng.f1",
                "help.math.prng.f2",
                "help.math.prng.f3",
                "help.math.prng.f4"
            ]),
            .paragraph("help.math.prng.p2"),
            .formula(["help.math.prng.f5"]),
            .callout("help.math.prng.note", symbol: "exclamationmark.triangle")
        ]),
        HelpSection(id: "math.search", titleKey: "help.math.search.title", blocks: [
            .paragraph("help.math.search.p1"),
            .formula(["help.math.search.f1"]),
            .paragraph("help.math.search.p2"),
            .paragraph("help.math.search.p3")
        ]),
        HelpSection(id: "math.seen", titleKey: "help.math.seen.title", blocks: [
            .paragraph("help.math.seen.p1"),
            .paragraph("help.math.seen.p2"),
            .formula(["help.math.seen.f1"])
        ]),
        HelpSection(id: "math.prune", titleKey: "help.math.prune.title", blocks: [
            .paragraph("help.math.prune.p1"),
            .paragraph("help.math.prune.p2")
        ]),
        HelpSection(id: "math.limits", titleKey: "help.math.limits.title", blocks: [
            .paragraph("help.math.limits.p1"),
            .bullets([
                "help.math.limits.auto",
                "help.math.limits.manual",
                "help.math.limits.mine",
                "help.math.limits.generation"
            ]),
            .paragraph("help.math.limits.p2")
        ]),
        HelpSection(id: "math.credits", titleKey: "help.math.credits.title", blocks: [
            .paragraph("about.note"),
            .credits([
                "about.jair",
                "about.dealbreaker",
                "about.fcsolve",
                "about.woods",
                "about.complexity"
            ]),
            .paragraph("help.math.credits.p1")
        ])
    ]

    private static let appearance: [HelpSection] = [
        HelpSection(id: "look.cards", titleKey: "help.look.cards.title", blocks: [
            .paragraph("help.look.cards.p1")
        ]),
        HelpSection(id: "look.frisco", titleKey: "help.look.frisco.title", blocks: [
            .paragraph("help.look.frisco.p1"),
            .paragraph("help.look.frisco.light"),
            .paragraph("help.look.frisco.rt")
        ]),
        HelpSection(id: "look.spacing", titleKey: "help.look.spacing.title", blocks: [
            .paragraph("help.look.spacing.p1"),
            .bullets([
                "help.look.spacing.compact",
                "help.look.spacing.normal",
                "help.look.spacing.relaxed"
            ]),
            .paragraph("help.look.spacing.tall")
        ]),
        HelpSection(id: "look.table", titleKey: "help.look.table.title", blocks: [
            .paragraph("help.look.table.p1"),
            .paragraph("help.look.table.custom")
        ]),
        HelpSection(id: "look.sound", titleKey: "help.look.sound.title", blocks: [
            .paragraph("help.look.sound.p1"),
            .bullets([
                "help.look.sound.events",
                "help.look.sound.moves",
                "help.look.sound.undo",
                "help.look.sound.victory",
                "help.look.sound.single"
            ])
        ]),
        HelpSection(id: "look.metal", titleKey: "help.look.metal.title", blocks: [
            .paragraph("help.look.metal.p1")
        ])
    ]

    private static let diagnostics: [HelpSection] = [
        HelpSection(id: "diag.privacy", titleKey: "help.diag.privacy.title", blocks: [
            .paragraph("help.diag.privacy.p1"),
            .callout("help.diag.privacy.callout", symbol: "lock.shield")
        ]),
        HelpSection(id: "diag.captured", titleKey: "help.diag.captured.title", blocks: [
            .paragraph("help.diag.captured.p1"),
            .bullets([
                "help.diag.captured.hardware",
                "help.diag.captured.window",
                "help.diag.captured.metal",
                "help.diag.captured.hangs"
            ])
        ]),
        HelpSection(id: "diag.storage", titleKey: "help.diag.storage.title", blocks: [
            .paragraph("help.diag.storage.p1"),
            .bullets([
                "help.diag.storage.folder",
                "help.diag.storage.oslog",
                "help.diag.storage.limit",
                "help.diag.storage.control"
            ])
        ]),
        HelpSection(id: "diag.export", titleKey: "help.diag.export.title", blocks: [
            .paragraph("help.diag.export.p1"),
            .paragraph("help.diag.export.p2")
        ]),
        HelpSection(id: "diag.erase", titleKey: "help.diag.erase.title", blocks: [
            .paragraph("help.diag.erase.p1"),
            .callout("help.diag.erase.callout", symbol: "exclamationmark.triangle")
        ])
    ]

    private static let rules: [HelpSection] = [
        HelpSection(id: "rules.current", titleKey: nil, blocks: [
            .paragraph("help.rules.intro"),
            .currentGameRules
        ])
    ]
}

extension HelpContent {
    /// Spoken names for the Apple modifier and key symbols, so VoiceOver reads a shortcut
    /// as words while the screen shows the symbols.
    static func spokenShortcut(_ text: String, _ language: CatalogLanguage) -> String {
        let pt = language == .ptBR
        let names: [(String, String)] = [
            ("⌃", pt ? "Controle" : "Control"),
            ("⌥", pt ? "Opção" : "Option"),
            ("⇧", "Shift"),
            ("⌘", pt ? "Comando" : "Command"),
            ("␣", pt ? "Espaço" : "Space"),
            ("↩", "Return"),
            ("⌫", "Delete")
        ]
        var out = ""
        let chars = Array(text)
        for (i, ch) in chars.enumerated() {
            let c = String(ch)
            if let name = names.first(where: { $0.0 == c })?.1 {
                if !out.isEmpty, !out.hasSuffix(" ") { out += " " }
                out += name
                // Separate a modifier from the next symbol or key.
                if i + 1 < chars.count, chars[i + 1] != " " { out += " " }
            } else {
                out.append(ch)
            }
        }
        return out
    }

    static func containsShortcutSymbol(_ text: String) -> Bool {
        text.contains { "⌃⌥⇧⌘␣↩⌫".contains($0) }
    }
}
