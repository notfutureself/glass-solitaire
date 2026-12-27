import AppKit
import SwiftUI
import Testing
@testable import GlassSolitaireApp

@MainActor
@Test func windowedSidebarButtonIsTheRoundBottomLeftButton() async throws {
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

    // Since v1.1.1 there is no toolbar; the sidebar toggle is the standalone round 44 pt
    // button at the bottom left, in front of the status pill (marker table.statusPill).
    #expect(window.toolbar == nil)
    let marker = try #require(bottomLeadingControlsMarker(in: window))
    let controlsFrame = marker.convert(marker.bounds, to: nil)
    let content = try #require(window.contentView)
    let bounds = content.convert(content.bounds, to: nil)
    #expect(abs(controlsFrame.height - 44) <= 2, "bottom controls \(controlsFrame)")
    #expect(controlsFrame.minY - bounds.minY < 40, "bottom controls \(controlsFrame) bounds \(bounds)")
    // Bottom left of the table: at the window edge with the sidebar closed, just right of the
    // 292 pt sidebar while it is open, with the 14 pt padding.
    let sidebarWidth: CGFloat = model.sidebarIsHidden ? 0 : GameSplitView.sidebarWidth
    #expect(abs((controlsFrame.minX - bounds.minX) - (sidebarWidth + 14)) <= 4, "bottom controls \(controlsFrame) bounds \(bounds) sidebar \(sidebarWidth)")
    // The round button is the leading 44 pt of the marker; it sits below the traffic lights, not beside them.
    let buttonCenter = NSPoint(x: controlsFrame.minX + 22, y: controlsFrame.midY)
    let zoom = try #require(window.standardWindowButton(.zoomButton))
    let zoomFrame = zoom.convert(zoom.bounds, to: nil)
    #expect(buttonCenter.y < zoomFrame.minY)
}

@MainActor
func bottomLeadingControlsMarker(in window: NSWindow) -> NSView? {
    guard let root = window.contentView else { return nil }
    var found: NSView?
    func walk(_ v: NSView) {
        if found == nil, v.identifier?.rawValue == "table.statusPill" { found = v }
        v.subviews.forEach(walk)
    }
    walk(root)
    return found
}
