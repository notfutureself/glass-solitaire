import AppKit
import SwiftUI
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// Sidebar game rows must be reachable by VoiceOver and the keyboard: each game name is a
/// button, the favorite star stays its own button, and the open game's row says it is current.
@MainActor
@Suite struct SidebarGameRowAccessibilityTests {
    struct Element {
        var role: String
        var label: String
        var value: String
    }

    static func collect(_ element: AnyObject, into found: inout [Element]) {
        let role = (element.accessibilityRole?() ?? nil).map { "\($0.rawValue)" } ?? "-"
        let label = (element.accessibilityLabel?() ?? nil) ?? ""
        let value = ((element.accessibilityValue?() ?? nil) as Any? as? String) ?? ""
        found.append(Element(role: role, label: label, value: value))
        for child in (element.accessibilityChildren?() ?? nil) ?? [] {
            collect(child as AnyObject, into: &found)
        }
    }

    @Test func sidebarGameRowsAreButtonsAndTheOpenGameSaysItIsCurrent() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        // Ask the accessibility tree to materialize, the way an assistive client does.
        let enableTree = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        if NSApplication.shared.responds(to: enableTree) {
            typealias EnableTree = @convention(c) (AnyObject, Selector, AnyObject?, NSString) -> Void
            let call = unsafeBitCast(NSApplication.shared.method(for: enableTree), to: EnableTree.self)
            call(NSApplication.shared, enableTree, kCFBooleanTrue, "AXEnhancedUserInterface")
        }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-game-rows-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        model.columnVisibility = .all
        model.sidebarPage = .games
        let window = NSWindow(
            contentRect: NSRect(x: 40, y: 80, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
        window.setContentSize(NSSize(width: 1200, height: 800))
        window.orderFrontRegardless()
        for _ in 0..<14 {
            window.layoutIfNeeded()
            await Task.yield()
            try await Task.sleep(for: .milliseconds(40))
        }

        var found: [Element] = []
        if let root = window.contentView?.superview {
            Self.collect(root, into: &found)
        }
        let current = model.gameTitle(model.game.metadata)
        let currentValue = model.text("sidebar.current")
        let rows = found.filter { $0.role == "AXButton" && $0.label.hasPrefix(current + ",") }
        #expect(!rows.isEmpty, "the open game's row should be a button")
        #expect(rows.contains { $0.value == currentValue }, "the open game's row should say it is the current game")

        // Every visible game row is a button; only the open game says it is current.
        let gameRows = found.filter { $0.role == "AXButton" && $0.label.contains(", ") && !$0.label.contains("Column") && !$0.label.contains("Stock") }
        #expect(gameRows.count >= 5, "game rows should be buttons, found \(gameRows.count)")
        #expect(gameRows.filter { $0.value == currentValue }.count == 1)

        // No game name is left as plain, non-actionable text.
        #expect(!found.contains { $0.role == "AXStaticText" && $0.value == current })
        // The favorite star is still its own button beside the row.
        #expect(found.contains { $0.role == "AXButton" && ($0.label == model.text("favorite.add") || $0.label == model.text("favorite.remove")) })

        window.contentViewController = nil
        window.close()
    }
}
