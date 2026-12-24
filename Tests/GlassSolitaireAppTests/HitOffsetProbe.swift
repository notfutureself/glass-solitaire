import AppKit
import SwiftUI
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// A fresh launch used to select the card one slot to the right of the pointer while the sidebar
/// was open. Drawing already matched the layout. The miss was the gesture point, which followed
/// the scroll view's sidebar inset. These checks convert the pointer through the canvas view.
@MainActor
@Test func aClickLandsOnTheCardUnderThePointer() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    // Fresh model, default fade, sidebar open: the case that showed up at launch.
    try await expectClickHitsTheCard(motion: .fade, sidebar: .all, fresh: true)
    try await expectClickHitsTheCard(motion: .fade, sidebar: .detailOnly, fresh: true)
    try await expectClickHitsTheCard(motion: .overlap, sidebar: .all, fresh: true)
    try await expectClickHitsTheCard(motion: .overlap, sidebar: .detailOnly, fresh: true)

    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-hit-toggle-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.installGame(try #require(GameCatalog.make(id: "klondike", dealNumber: 1)))
    let window = try await hostHit(model, sidebar: .all)
    defer {
        window.contentViewController = nil
        window.close()
    }
    try await expectConvertedHit(model, window: window, label: "fade before toggle")
    for _ in 0..<6 { await nextHitTurn() }
    try await expectConvertedHit(model, window: window, label: "after toggle to overlap")
    for _ in 0..<6 { await nextHitTurn() }
    try await expectConvertedHit(model, window: window, label: "after toggle back to fade")
}

@MainActor
private func expectClickHitsTheCard(
    motion: CardMotionStyle,
    sidebar: NavigationSplitViewVisibility,
    fresh: Bool
) async throws {
    _ = fresh
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-hit-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.installGame(try #require(GameCatalog.make(id: "klondike", dealNumber: 1)))
    #expect(model.profile.cardMotion == .overlap)
    let window = try await hostHit(model, sidebar: sidebar)
    defer {
        window.contentViewController = nil
        window.close()
    }
    try await expectConvertedHit(model, window: window, label: "\(motion) \(sidebar)")
    try await expectRouterLandsOnThatCard(model, window: window, label: "\(motion) \(sidebar)")
}

@MainActor
private func expectConvertedHit(_ model: AppModel, window: NSWindow, label: String) async throws {
    let (anchor, marker, frame) = try locatedCard(model, window: window, label: label)
    let windowCenter = CGPoint(x: marker.midX, y: marker.midY)
    let point = anchor.convert(windowCenter, from: nil)
    let geometry = model.layout(in: model.tableArea)
    let hit = try #require(geometry.hit(point), Comment(rawValue: "\(label) missed \(point) card \(frame.rect)"))
    guard case .card(let found) = hit else {
        Issue.record("\(label) hit a slot at \(point)")
        return
    }
    #expect(found.pile == frame.pile, Comment(rawValue: label))
    #expect(found.index == frame.index, Comment(rawValue: label))
    #expect(abs(point.x - frame.rect.midX) < 8, Comment(rawValue: "\(label) x \(point.x) vs \(frame.rect.midX)"))
    #expect(abs(point.y - frame.rect.midY) < 8, Comment(rawValue: "\(label) y \(point.y) vs \(frame.rect.midY)"))
    let step = geometry.metrics.step
    #expect(abs(point.x - frame.rect.midX) < step * 0.25, Comment(rawValue: label))
    let stepped = geometry.hit(CGPoint(x: point.x + step, y: point.y))
    if case .card(let neighbor) = stepped {
        #expect(neighbor.pile != frame.pile || neighbor.index != frame.index, Comment(rawValue: label))
    }
}

/// The router must hand the model the canvas point under the pointer. A face-up card with no
/// legal move stays put, so selection is not the signal. A point one card-step to the right is
/// a different card.
@MainActor
private func expectRouterLandsOnThatCard(_ model: AppModel, window: NSWindow, label: String) async throws {
    let (anchor, marker, frame) = try locatedCard(model, window: window, label: label)
    let center = CGPoint(x: marker.midX, y: marker.midY)
    let down = try #require(mouseEvent(.leftMouseDown, at: center, in: window, clicks: 1))
    let up = try #require(mouseEvent(.leftMouseUp, at: center, in: window, clicks: 1))
    #expect(TablePointerRouter.handle(down) == nil, Comment(rawValue: label))
    let landed = try #require(model.lastPointerLocation, Comment(rawValue: label))
    #expect(abs(landed.x - frame.rect.midX) < 8, Comment(rawValue: "\(label) router x \(landed.x) vs \(frame.rect.midX)"))
    #expect(abs(landed.y - frame.rect.midY) < 8, Comment(rawValue: "\(label) router y \(landed.y) vs \(frame.rect.midY)"))
    let step = model.layout(in: model.tableArea).metrics.step
    #expect(abs(landed.x - frame.rect.midX) < step * 0.25, Comment(rawValue: label))
    #expect(TablePointerRouter.handle(up) == nil, Comment(rawValue: label))

    let canvasShifted = CGPoint(x: frame.rect.midX + step, y: frame.rect.midY)
    guard anchor.bounds.contains(canvasShifted) else { return }
    let shifted = anchor.convert(canvasShifted, to: nil)
    let shiftedDown = try #require(mouseEvent(.leftMouseDown, at: shifted, in: window, clicks: 1))
    let shiftedUp = try #require(mouseEvent(.leftMouseUp, at: shifted, in: window, clicks: 1))
    #expect(TablePointerRouter.handle(shiftedDown) == nil, Comment(rawValue: "\(label) shifted"))
    let shiftedPoint = try #require(model.lastPointerLocation, Comment(rawValue: "\(label) shifted"))
    #expect(abs((shiftedPoint.x - landed.x) - step) < 8, Comment(rawValue: "\(label) step \(shiftedPoint.x) vs \(landed.x)"))
    let shiftedHit = model.layout(in: model.tableArea).hit(shiftedPoint)
    if case .card(let neighbor) = shiftedHit {
        #expect(neighbor.pile != frame.pile || neighbor.index != frame.index, Comment(rawValue: label))
    }
    _ = TablePointerRouter.handle(shiftedUp)
}

@MainActor
private func locatedCard(_ model: AppModel, window: NSWindow, label: String) throws -> (TableCanvasAnchor, NSRect, CardFrame) {
    guard let content = window.contentView else {
        Issue.record("\(label) has no content")
        throw HitProbeError.missing
    }
    var anchor: TableCanvasAnchor?
    var markers: [String: NSRect] = [:]
    func walk(_ view: NSView) {
        if let canvas = view as? TableCanvasAnchor {
            anchor = canvas
        }
        if let name = view.identifier?.rawValue, name.hasPrefix("card.") {
            let frame = view.convert(view.bounds, to: nil)
            if frame.width > 8, frame.height > 8 {
                markers[name] = frame
            }
        }
        for subview in view.subviews { walk(subview) }
    }
    walk(content)
    let canvas = try #require(anchor, Comment(rawValue: "\(label) has no canvas"))
    let geometry = model.layout(in: model.tableArea)
    let faceUp = geometry.cards.filter { frame in
        model.card(at: frame)?.faceUp == true
    }
    let chosen = try #require(
        faceUp.max { $0.rect.minY < $1.rect.minY },
        Comment(rawValue: "\(label) has no face-up card")
    )
    let marker = try #require(markers["card.\(chosen.pile).\(chosen.index)"], Comment(rawValue: "\(label) missing marker"))
    return (canvas, marker, chosen)
}

@MainActor
private func hostHit(_ model: AppModel, sidebar: NavigationSplitViewVisibility) async throws -> NSWindow {
    model.columnVisibility = sidebar
    let window = NSWindow(
        contentRect: NSRect(x: 80, y: 80, width: 1280, height: 860),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.ignoresMouseEvents = true
    window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
    window.setContentSize(NSSize(width: 1280, height: 860))
    window.orderFrontRegardless()
    for _ in 0..<10 {
        window.layoutIfNeeded()
        await nextHitTurn()
    }
    return window
}

@MainActor
private func nextHitTurn() async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        DispatchQueue.main.async { continuation.resume() }
    }
}

@MainActor
private func mouseEvent(_ type: NSEvent.EventType, at point: NSPoint, in window: NSWindow, clicks: Int) -> NSEvent? {
    NSEvent.mouseEvent(
        with: type,
        location: point,
        modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber,
        context: nil,
        eventNumber: 1,
        clickCount: clicks,
        pressure: 1
    )
}

private enum HitProbeError: Error {
    case missing
}
