import AppKit
import Testing
@testable import GlassSolitaireApp

@MainActor
@Test func clickingTheTableLeavesTheSearchFieldAndClickingTheFieldDoesNot() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let window = NSWindow(
        contentRect: NSRect(x: 240, y: 240, width: 420, height: 280),
        styleMask: [.titled, .closable],
        backing: .buffered,
        defer: false
    )
    defer { window.close() }
    window.isReleasedWhenClosed = false
    let content = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 280))
    window.contentView = content
    let field = NSSearchField(frame: NSRect(x: 16, y: 16, width: 180, height: 24))
    let table = NSView(frame: NSRect(x: 16, y: 80, width: 220, height: 150))
    content.addSubview(field)
    content.addSubview(table)
    window.orderFrontRegardless()
    #expect(window.makeFirstResponder(field))
    #expect(window.firstResponder is NSTextView)

    let fieldEvent = try #require(mouseDown(at: NSPoint(x: field.frame.midX, y: field.frame.midY), in: window))
    #expect(SidebarSearchFocus.clickIsInsideTextInput(SidebarSearchFocus.hitView(for: fieldEvent), window: window))
    SidebarSearchFocus.resignIfClickLeavesText(fieldEvent)
    #expect(window.firstResponder is NSTextView)

    let tableEvent = try #require(mouseDown(at: NSPoint(x: table.frame.midX, y: table.frame.midY), in: window))
    #expect(SidebarSearchFocus.clickIsInsideTextInput(SidebarSearchFocus.hitView(for: tableEvent), window: window) == false)
    SidebarSearchFocus.resignIfClickLeavesText(tableEvent)
    #expect((window.firstResponder is NSTextView) == false)
}

@MainActor
private func mouseDown(at point: NSPoint, in window: NSWindow) -> NSEvent? {
    NSEvent.mouseEvent(
        with: .leftMouseDown,
        location: point,
        modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber,
        context: nil,
        eventNumber: 1,
        clickCount: 1,
        pressure: 1
    )
}
