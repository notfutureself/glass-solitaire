import AppKit
import QuartzCore
import SwiftUI
import Testing
@testable import GlassSolitaireApp

/// The cards follow the width they are given. A sidebar toggle with no animation used to
/// change that width in one step, which cut the table. These checks require the in-between sizes.
@MainActor
@Test func sidebarSlideEasesTheTable() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let host = try await reflowWindow()
    defer { closeReflow(host) }
    let model = host.model
    let window = host.window
    let openWidth = try #require(cardWidth(in: window))
    model.toggleSidebar()
    let closing = try await sampleCardWidths(in: window, seconds: 0.9)
    try expectContinuous(closing, label: "close from \(openWidth)")
    #expect(abs((closing.last ?? 0) - openWidth) > 12)

    model.toggleSidebar()
    let opening = try await sampleCardWidths(in: window, seconds: 0.9)
    try expectContinuous(opening, label: "open")
    #expect(abs((opening.last ?? 0) - openWidth) < 8)
}

@MainActor
@Test func windowResizeEasesTheTable() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let host = try await reflowWindow()
    defer { closeReflow(host) }
    let window = host.window
    let start = try #require(cardWidth(in: window))
    let frame = window.frame
    let target = NSRect(x: frame.minX, y: frame.minY, width: frame.width - 160, height: frame.height)
    Task { @MainActor in
        await NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.50
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.animator().setFrame(target, display: true)
        }
    }
    let samples = try await sampleCardWidths(in: window, seconds: 0.75)
    try expectContinuous(samples, label: "resize from \(start)")
    #expect((samples.last ?? start) < start - 4)
}

@MainActor
private struct ReflowHost {
    var model: AppModel
    var window: NSWindow
    var directory: URL
}

@MainActor
private func reflowWindow() async throws -> ReflowHost {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-reflow-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let model = AppModel(storeDirectory: directory)
    let window = NSWindow(
        contentRect: NSRect(x: 40, y: 80, width: 1200, height: 800),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.alphaValue = 0
    model.columnVisibility = .all
    window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
    window.setContentSize(NSSize(width: 1200, height: 800))
    window.orderFrontRegardless()
    for _ in 0..<12 {
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
    }
    return ReflowHost(model: model, window: window, directory: directory)
}

@MainActor
private func closeReflow(_ host: ReflowHost) {
    host.window.contentViewController = nil
    host.window.close()
    try? FileManager.default.removeItem(at: host.directory)
}

@MainActor
private func sampleCardWidths(in window: NSWindow, seconds: Double) async throws -> [CGFloat] {
    var widths: [CGFloat] = []
    let steps = Int(seconds / 0.02)
    for _ in 0..<steps {
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        if let width = cardWidth(in: window) {
            widths.append(width)
        }
    }
    return widths
}

private func expectContinuous(_ samples: [CGFloat], label: String) throws {
    let span = abs((samples.last ?? 0) - (samples.first ?? 0))
    var maxStep: CGFloat = 0
    for index in samples.indices.dropFirst() {
        maxStep = max(maxStep, abs(samples[index] - samples[index - 1]))
    }
    let distinct = Set(samples.map { Int($0.rounded()) }).count
    let note = "\(label) count=\(samples.count) span=\(String(format: "%.1f", span)) maxStep=\(String(format: "%.1f", maxStep)) distinct=\(distinct) head=\(samples.prefix(8).map { String(format: "%.1f", $0) })"
    #expect(samples.count > 8, Comment(rawValue: note))
    #expect(span > 8, Comment(rawValue: note))
    #expect(distinct >= 4, Comment(rawValue: note))
    #expect(maxStep < span * 0.62, Comment(rawValue: note))
}

@MainActor
private func cardWidth(in window: NSWindow) -> CGFloat? {
    guard let content = window.contentView else { return nil }
    var best: CGFloat?
    func walk(_ view: NSView) {
        if let name = view.identifier?.rawValue, name.hasPrefix("card.") {
            let frame = view.convert(view.bounds, to: nil)
            if frame.width > 20 { best = max(best ?? 0, frame.width) }
        }
        for subview in view.subviews { walk(subview) }
    }
    walk(content)
    return best
}
