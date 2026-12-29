import AppKit
import Foundation
import Testing
@testable import GlassSolitaireApp

/// Audit 2 of 4 (UI / HIG): the What's New rows for 1.1.2 kept the 1.1.1 symbols, so
/// "Crisper card edges" showed a sidebar, the solver choice showed a disk, and
/// "Share solved deals" showed a speedometer. Each row's symbol now matches its topic.
@Suite struct V112Audit2UIMenuBarTests {
    private static func source(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    @Test func whatsNewSymbolsMatchTheV200Topics() throws {
        let view = try Self.source("Sources/GlassSolitaireApp/WhatsNewView.swift")
        // 2.0.0: Features tab (store showcase in the Mac App Store edition, 2.0.0 highlights in direct downloads) and Fixes tab.
        let expected: [(String, String)] = [
            ("glass", "sparkles"),
            ("games", "suit.spade"),
            ("tables", "photo.on.rectangle"),
            ("private", "hand.raised"),
            ("native", "macwindow"),
            ("privacytab", "hand.raised"),
            ("sidebar", "sidebar.leading"),
            ("motion", "wand.and.stars"),
            ("draw3", "square.stack"),
            ("reflow", "rectangle.split.2x1"),
            ("drag", "hand.draw"),
            ("layering", "square.3.layers.3d"),
            ("voiceover", "accessibility")
        ]
        for (id, symbol) in expected {
            #expect(view.contains("WhatsNewItem(id: \"\(id)\", symbol: \"\(symbol)\""), "\(id) should use \(symbol)")
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(symbol) is not an SF Symbol on this macOS")
        }
        for stale in ["externaldrive\", tint", "speedometer", "magnifyingglass", "opticaldisc", "bag", "heart"] {
            #expect(!view.contains("symbol: \"\(stale)"), "stale What's New symbol \(stale)")
        }
        #expect(WhatsNewRelease.currentID == "2.1.2")
    }

    @Test func menuShortcutCatalogHasNoConflictsWithSystemShortcuts() {
        var seen: [String: MenuAction] = [:]
        for action in MenuAction.allCases {
            guard let shortcut = MenuCatalog.shortcut(for: action) else { continue }
            let signature = shortcut.signature
            #expect(seen[signature] == nil, "\(signature) used twice")
            seen[signature] = action
        }
        // System shortcuts the app must leave alone: Hide (cmd-h), Minimize (cmd-m),
        // Close (cmd-w), Quit (cmd-q), Full Screen (ctrl-cmd-f), Help (cmd-?).
        let reserved: Set<String> = ["cmd-h", "cmd-m", "cmd-w", "cmd-q", "ctrl-cmd-f", "cmd-?", "cmd-x", "cmd-c", "cmd-v", "cmd-a"]
        for signature in seen.keys {
            #expect(!reserved.contains(signature), "\(signature) collides with a system shortcut")
        }
    }

    @Test func helpShortcutTablesUseAppleSymbolsOnly() throws {
        let help = try Self.source("Sources/GlassSolitaireApp/HelpContent.swift")
        let pattern = try NSRegularExpression(pattern: "HelpShortcut\\(keys: \\[([^\\]]*)\\]")
        let range = NSRange(help.startIndex..., in: help)
        let matches = pattern.matches(in: help, range: range)
        #expect(matches.count >= 20)
        for match in matches {
            guard let r = Range(match.range(at: 1), in: help) else { continue }
            let keys = String(help[r])
            for word in ["Command", "Shift", "Option", "Control", "Cmd", "Ctrl", "Opt"] {
                #expect(!keys.contains(word), "Help shortcut spells out \(word): \(keys)")
            }
        }
    }
}
