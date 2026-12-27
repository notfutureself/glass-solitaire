import AppKit
import Foundation
import Testing
@testable import GlassSolitaireApp

/// v1.1.2 Stage 1: losing focus on the main window let macOS redraw a translucent title-bar strip
/// across the top, and it stayed after focus returned. The chrome now watches key and main changes
/// in both directions and reapplies itself on delayed passes after AppKit finishes that redraw.
/// Windows are never ordered front, so this stays headless.
@MainActor
@Suite("Glass Solitaire v1.1.2 focus chrome (headless)")
struct V112FocusChromeTests {
    static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        return window
    }

    static func titlebarBackgrounds(of window: NSWindow) -> [NSView] {
        var found: [NSView] = []
        func walk(_ view: NSView) {
            if String(describing: type(of: view)) == "NSTitlebarBackgroundView" { found.append(view) }
            view.subviews.forEach(walk)
        }
        if let theme = window.contentView?.superview { walk(theme) }
        return found
    }

    /// Puts the window back the way AppKit leaves it when it redraws the inactive title bar.
    static func simulateTitlebarRedraw(_ window: NSWindow) {
        window.titlebarAppearsTransparent = false
        window.titlebarSeparatorStyle = .line
        window.titleVisibility = .visible
        for background in titlebarBackgrounds(of: window) {
            background.isHidden = false
        }
    }

    static func expectChromeRestored(_ window: NSWindow, _ label: String) {
        #expect(window.titlebarAppearsTransparent, "\(label): title bar should be transparent")
        #expect(window.titlebarSeparatorStyle == .none, "\(label): title-bar separator should be none")
        #expect(window.titleVisibility == .hidden, "\(label): title should stay hidden")
        #expect(window.toolbar == nil, "\(label): toolbar should stay removed")
        for background in titlebarBackgrounds(of: window) {
            #expect(background.isHidden, "\(label): NSTitlebarBackgroundView should be hidden")
        }
    }

    @Test func focusNotificationsCoverKeyAndMainInBothDirections() {
        let names = GameWindowChrome.focusNotifications
        #expect(names.contains(NSWindow.didResignKeyNotification))
        #expect(names.contains(NSWindow.didBecomeKeyNotification))
        #expect(names.contains(NSWindow.didResignMainNotification))
        #expect(names.contains(NSWindow.didBecomeMainNotification))
        #expect(names.count == 4)
        #expect(GameWindowChrome.focusReapplyDelays == [0.05, 0.15, 0.35])
    }

    @Test(arguments: ["resignKey", "becomeKey", "resignMain", "becomeMain"])
    func focusChangeReappliesTheTransparentTitlebarAfterAppKitRedraws(kind: String) async throws {
        let window = Self.makeWindow()
        defer { window.close() }
        GameWindowChrome.attach(to: window)
        #expect(!window.isVisible)

        let name: Notification.Name
        switch kind {
        case "resignKey": name = NSWindow.didResignKeyNotification
        case "becomeKey": name = NSWindow.didBecomeKeyNotification
        case "resignMain": name = NSWindow.didResignMainNotification
        default: name = NSWindow.didBecomeMainNotification
        }

        NotificationCenter.default.post(name: name, object: window)
        // AppKit finishes the title-bar redraw after the notification. Put the strip back then.
        Self.simulateTitlebarRedraw(window)
        try await Task.sleep(for: .milliseconds(600))
        Self.expectChromeRestored(window, kind)
        #expect(!window.isVisible)

        // Finder inset traffic lights survive the focus passes.
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
            .compactMap { window.standardWindowButton($0) }
        #expect(buttons.count == 3)
        for (index, button) in buttons.enumerated() {
            let expectedX = GameWindowChrome.trafficLightInset + CGFloat(index) * GameWindowChrome.trafficLightSpacing
            #expect(abs(button.frame.origin.x - expectedX) <= 0.5, "\(kind): button \(index) x=\(button.frame.origin.x)")
            #expect(!button.isHidden)
        }
    }
}
