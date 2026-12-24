import AppKit
import SwiftUI
import Testing
@testable import GlassSolitaireApp

@MainActor
@Test func windowedSidebarButtonIsTheSystemToolbarToggle() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-sidebar-float-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.setLanguage(.en)
    let window = NSWindow(
        contentRect: NSRect(x: 40, y: 60, width: 1200, height: 800),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
    window.setContentSize(NSSize(width: 1200, height: 800))
    window.orderFrontRegardless()
    defer {
        window.contentViewController = nil
        window.close()
    }
    for _ in 0..<12 {
        window.layoutIfNeeded()
        window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(40))
    }

    // Review 25g: the sidebar button is the system toggle in the visible toolbar.
    #expect(window.toolbar?.isVisible == true)
    let button = try #require(systemSidebarToggle(in: window))
    let buttonFrame = button.convert(button.bounds, to: nil)
    let zoom = try #require(window.standardWindowButton(.zoomButton))
    let zoomFrame = zoom.convert(zoom.bounds, to: nil)
    #expect(buttonFrame.minX > zoomFrame.maxX)
}
