import AppKit
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
private func audit1Panel<Content: View>(_ root: Content) -> NSWindow {
    let window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 560, height: 520), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.alphaValue = 0
    window.contentViewController = NSHostingController(rootView: root)
    window.orderFrontRegardless()
    window.layoutIfNeeded()
    return window
}

@MainActor
private func audit1Switches(in view: NSView) -> [NSSwitch] {
    var result: [NSSwitch] = []
    if let s = view as? NSSwitch { result.append(s) }
    for sub in view.subviews { result += audit1Switches(in: sub) }
    return result
}

@MainActor
private func audit1Settle() async {
    for _ in 0..<6 {
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(40))
    }
}

/// With sound off, the Sound switch in Settings must stay usable so sound can be turned back on there.
/// The controls that depend on sound stay disabled.
@MainActor
@Test func soundSwitchInSettingsStaysEnabledWhenSoundIsOff() async throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("audit1-sound-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let model = AppModel(storeDirectory: dir)
    let sound = audit1Panel(SoundSettingsTab(model: model))
    defer { sound.contentViewController = nil; sound.close() }
    await audit1Settle()
    let content = try #require(sound.contentView)
    let initial = audit1Switches(in: content)
    try #require(initial.count >= 2)
    #expect(initial.allSatisfy { $0.isEnabled })

    model.setSoundEnabled(false)
    await audit1Settle()
    let off = audit1Switches(in: content)
    let master = try #require(off.first)
    #expect(master.state == .off)
    #expect(master.isEnabled, "the Sound switch must stay enabled while sound is off")
    #expect(off.dropFirst().allSatisfy { !$0.isEnabled }, "sound options should be disabled while sound is off")

    model.setSoundEnabled(true)
    await audit1Settle()
    #expect(audit1Switches(in: content).allSatisfy { $0.isEnabled })
}

/// While the auto-complete replay runs, New Deal and the Game menu's game list do nothing,
/// so they are disabled like the other deal commands. SwiftUI refreshes menu item states only
/// when a menu opens, so this checks the menu source, as the FPS HUD menu test does.
@Test func newDealAndGameListAreDisabledDuringReplay() throws {
    let path = #filePath.replacingOccurrences(
        of: "Tests/GlassSolitaireAppTests/Audit1AccessibilityMenuTests.swift",
        with: "Sources/GlassSolitaireApp/GlassSolitaireApp.swift"
    )
    let source = try String(contentsOfFile: path, encoding: .utf8)
    let newDeal = try #require(source.range(of: "Button(model.text(\"toolbar.newDeal\"))"))
    let afterNewDeal = source[newDeal.upperBound...].prefix(220)
    #expect(afterNewDeal.contains(".disabled(model.isReplaying)"))
    let gameButton = try #require(source.range(of: "Button(model.gameTitle(meta)) { model.selectGame(meta.id) }"))
    let afterGame = source[gameButton.upperBound...].prefix(120)
    #expect(afterGame.contains(".disabled(model.isReplaying)"))
}
