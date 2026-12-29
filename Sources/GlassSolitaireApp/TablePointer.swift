import AppKit
import SwiftUI

/// Canvas placement and clip, used to ignore layout passes that do not move the table.
private struct CanvasRedrawGeometry: Equatable {
    var frameInWindow: CGRect
    var bounds: CGRect
    var clipBounds: CGRect?
    var clipFrameInWindow: CGRect?

    @MainActor
    static func capture(from view: NSView) -> CanvasRedrawGeometry {
        let clip = view.enclosingScrollView?.contentView
        return CanvasRedrawGeometry(
            frameInWindow: view.convert(view.bounds, to: nil),
            bounds: view.bounds,
            clipBounds: clip?.bounds,
            clipFrameInWindow: clip.map { $0.convert($0.bounds, to: nil) }
        )
    }
}

/// Fills the table canvas. Mouse events are converted through this view, whose origin is the
/// same point the cards are laid out from. Hit testing returns nil so a button drawn above
/// the table, such as the win banner, still receives the click.
final class TableCanvasAnchor: NSView {
    weak var model: AppModel?
    weak var metalBridge: MetalTableBridge? {
        didSet {
            if window != nil {
                metalBridge?.canvasAnchor = self
            }
        }
    }
    private var reportQueued = false
    private var scrollObserver: NSObjectProtocol?
    /// Last canvas geometry that asked Metal for a frame. Layout runs on unrelated SwiftUI
    /// updates too, so a redraw is requested only when the canvas or its clip actually moved.
    private var lastRedrawGeometry: CanvasRedrawGeometry?

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeScrollObserver()
        if window == nil {
            TablePointerRouter.detach(self)
            if metalBridge?.canvasAnchor === self {
                metalBridge?.canvasAnchor = nil
            }
        } else {
            TablePointerRouter.attach(self)
            metalBridge?.canvasAnchor = self
            installScrollObserver()
            scheduleReport()
        }
    }

    override func layout() {
        super.layout()
        scheduleReport()
        requestRedrawIfGeometryChanged()
    }

    private func requestRedrawIfGeometryChanged() {
        let geometry = CanvasRedrawGeometry.capture(from: self)
        guard geometry != lastRedrawGeometry else { return }
        lastRedrawGeometry = geometry
        metalBridge?.requestRedraw()
    }

    private func installScrollObserver() {
        guard let clipView = enclosingScrollView?.contentView else { return }
        clipView.postsBoundsChangedNotifications = true
        scrollObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: clipView,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.metalBridge?.requestRedraw()
                self?.scheduleReport()
            }
        }
    }

    private func removeScrollObserver() {
        if let scrollObserver {
            NotificationCenter.default.removeObserver(scrollObserver)
            self.scrollObserver = nil
        }
    }

    /// The visible part of the canvas. Scroll position is included, so a card's canvas rect
    /// minus this origin is where that card sits in the window.
    func visibleRectInCanvas() -> CGRect {
        guard let clip = enclosingScrollView?.contentView else { return bounds }
        // A sidebar inset can put the clip origin left of the canvas. The visible table is
        // the part that actually meets the cards, so the floating stats use that corner.
        let visible = convert(clip.bounds, from: clip).intersection(bounds)
        guard visible.width > 40, visible.height > 40 else { return bounds }
        return visible
    }

    private func scheduleReport() {
        guard window != nil, !reportQueued else { return }
        reportQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.reportQueued = false
            guard self.window != nil else { return }
            self.model?.noteVisibleTable(self.visibleRectInCanvas())
        }
    }
}

struct TableCanvasAnchorBox: NSViewRepresentable {
    var model: AppModel
    var metalBridge: MetalTableBridge? = nil

    func makeNSView(context: Context) -> TableCanvasAnchor {
        let view = TableCanvasAnchor()
        view.identifier = NSUserInterfaceItemIdentifier("table.canvas")
        view.model = model
        view.metalBridge = metalBridge
        return view
    }

    func updateNSView(_ view: TableCanvasAnchor, context: Context) {
        view.model = model
        view.metalBridge = metalBridge
        view.identifier = NSUserInterfaceItemIdentifier("table.canvas")
    }
}

/// Turns window mouse events into canvas points. A local monitor runs before the SwiftUI
/// gesture, which reads the scrolled column and lands one slot to the right.
@MainActor
enum TablePointerRouter {
    private final class Box {
        weak var anchor: TableCanvasAnchor?
        init(_ anchor: TableCanvasAnchor) { self.anchor = anchor }
    }

    private static var monitor: Any?
    private static var anchors: [ObjectIdentifier: Box] = [:]
    private static weak var tracking: TableCanvasAnchor?
    private static var lastWindowPoint: NSPoint?
    private static var autoscrollTimer: Timer?
    private static let autoscrollEdgeBand: CGFloat = 44
    private static let autoscrollMaxStepPerTick: CGFloat = 14

    static func attach(_ anchor: TableCanvasAnchor) {
        anchors[ObjectIdentifier(anchor)] = Box(anchor)
        install()
    }

    static func detach(_ anchor: TableCanvasAnchor) {
        anchors.removeValue(forKey: ObjectIdentifier(anchor))
        if tracking === anchor {
            tracking = nil
            stopAutoscroll()
        }
    }

    private static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { event in
            let drop = MainActor.assumeIsolated {
                consumes(event)
            }
            return drop ? nil : event
        }
    }

    /// True when this press belongs to the table and SwiftUI must not see it.
    static func consumes(_ event: NSEvent) -> Bool {
        handle(event) == nil
    }

    static func handle(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .leftMouseDown:
            guard let anchor = anchor(containing: event), let model = anchor.model else { return event }
            // Never swallow clicks when the victory overlay or a modal/popover is active.
            if model.game.state.won || model.showRules || model.confirmSolverCancel || model.solverPathLostAlert != nil { return event }
            if passesToControl(event) { return event }
            // Swallowing leftMouseDown prevents AppKit from focusing the window on its own;
            // make the game window key explicitly so PlayClock and window chrome stay active.
            if let window = anchor.window {
                if NSApp?.isActive != true {
                    NSApp?.activate(ignoringOtherApps: true)
                }
                if !window.isKeyWindow {
                    window.makeKeyAndOrderFront(nil)
                }
            }
            SidebarSearchFocus.resignIfClickLeavesText(event)
            let point = anchor.convert(event.locationInWindow, from: nil)
            tracking = anchor
            lastWindowPoint = event.locationInWindow
            model.pointerDown(at: point, clickCount: event.clickCount)
            return nil
        case .leftMouseDragged:
            guard let anchor = tracking, let model = anchor.model else { return event }
            lastWindowPoint = event.locationInWindow
            model.pointerDragged(to: anchor.convert(event.locationInWindow, from: nil))
            updateAutoscroll(for: anchor, windowPoint: event.locationInWindow)
            return nil
        case .leftMouseUp:
            guard let anchor = tracking, let model = anchor.model else { return event }
            tracking = nil
            lastWindowPoint = nil
            stopAutoscroll()
            model.pointerUp(at: anchor.convert(event.locationInWindow, from: nil))
            return nil
        default:
            return event
        }
    }

    private static func anchor(containing event: NSEvent) -> TableCanvasAnchor? {
        prune()
        guard let window = event.window else { return nil }
        for box in anchors.values {
            guard let anchor = box.anchor, anchor.window === window else { continue }
            let point = anchor.convert(event.locationInWindow, from: nil)
            if anchor.bounds.contains(point) { return anchor }
        }
        return nil
    }

    /// A button or a text field drawn over the table keeps the click. Scrollbars do too.
    private static func passesToControl(_ event: NSEvent) -> Bool {
        var view = SidebarSearchFocus.hitView(for: event)
        while let current = view {
            if current is NSScroller { return true }
            if current is NSControl {
                return true
            }
            // SwiftUI buttons are not NSControls. The bottom-left status pill marks itself so
            // its sidebar toggle keeps the click instead of the table swallowing it.
            if StatusPillHitArea.contains(event) { return true }
            if let field = current as? NSTextField, field.isEditable { return true }
            view = current.superview
        }
        return false
    }

    /// Computes the per-tick scroll delta when the pointer is within the edge band of a scrollable clip view.
    static func autoscrollDelta(pointerInClip: NSPoint, clipBounds: NSRect, documentSize: NSSize) -> NSPoint {
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        let band = autoscrollEdgeBand
        if documentSize.width > clipBounds.width + 1 {
            let leftDist = pointerInClip.x - clipBounds.minX
            let rightDist = clipBounds.maxX - pointerInClip.x
            if leftDist < band {
                let t = min(max((band - leftDist) / band, 0), 1)
                dx = -autoscrollMaxStepPerTick * t
            } else if rightDist < band {
                let t = min(max((band - rightDist) / band, 0), 1)
                dx = autoscrollMaxStepPerTick * t
            }
        }
        if documentSize.height > clipBounds.height + 1 {
            let topDist = pointerInClip.y - clipBounds.minY
            let bottomDist = clipBounds.maxY - pointerInClip.y
            if topDist < band {
                let t = min(max((band - topDist) / band, 0), 1)
                dy = -autoscrollMaxStepPerTick * t
            } else if bottomDist < band {
                let t = min(max((band - bottomDist) / band, 0), 1)
                dy = autoscrollMaxStepPerTick * t
            }
        }
        return NSPoint(x: dx, y: dy)
    }

    private static func updateAutoscroll(for anchor: TableCanvasAnchor, windowPoint: NSPoint) {
        guard let scrollView = anchor.enclosingScrollView,
              let docView = scrollView.documentView else {
            stopAutoscroll()
            return
        }
        let clipView = scrollView.contentView
        let ptInClip = clipView.convert(windowPoint, from: nil)
        let delta = autoscrollDelta(pointerInClip: ptInClip, clipBounds: clipView.bounds, documentSize: docView.bounds.size)
        if abs(delta.x) > 0.01 || abs(delta.y) > 0.01 {
            startAutoscrollIfNeeded()
        } else {
            stopAutoscroll()
        }
    }

    private static func startAutoscrollIfNeeded() {
        guard autoscrollTimer == nil else { return }
        autoscrollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { _ in
            MainActor.assumeIsolated {
                stepAutoscroll()
            }
        }
    }

    private static func stopAutoscroll() {
        autoscrollTimer?.invalidate()
        autoscrollTimer = nil
    }

    private static func stepAutoscroll() {
        guard let anchor = tracking,
              let model = anchor.model,
              let windowPoint = lastWindowPoint,
              let scrollView = anchor.enclosingScrollView,
              let docView = scrollView.documentView else {
            stopAutoscroll()
            return
        }
        let clipView = scrollView.contentView
        let ptInClip = clipView.convert(windowPoint, from: nil)
        let delta = autoscrollDelta(pointerInClip: ptInClip, clipBounds: clipView.bounds, documentSize: docView.bounds.size)
        guard abs(delta.x) > 0.01 || abs(delta.y) > 0.01 else {
            stopAutoscroll()
            return
        }
        let maxX = max(docView.bounds.width - clipView.bounds.width, 0)
        let maxY = max(docView.bounds.height - clipView.bounds.height, 0)
        let nextOrigin = NSPoint(
            x: min(max(clipView.bounds.origin.x + delta.x, 0), maxX),
            y: min(max(clipView.bounds.origin.y + delta.y, 0), maxY)
        )
        if abs(nextOrigin.x - clipView.bounds.origin.x) > 0.01 || abs(nextOrigin.y - clipView.bounds.origin.y) > 0.01 {
            clipView.scroll(to: nextOrigin)
            scrollView.reflectScrolledClipView(clipView)
            model.pointerDragged(to: anchor.convert(windowPoint, from: nil))
        }
    }

    private static func prune() {
        anchors = anchors.filter { $0.value.anchor != nil }
    }
}

/// Placed behind the bottom-left status pill. Hit testing returns nil, so the SwiftUI button
/// above still gets the click; the pointer router only reads the identifier and the frame.
@MainActor
enum StatusPillHitArea {
    static let identifier = NSUserInterfaceItemIdentifier("table.statusPill")
}

struct StatusPillHitMarker: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = StatusPillHitView(frame: .zero)
        view.identifier = StatusPillHitArea.identifier
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        view.identifier = StatusPillHitArea.identifier
    }
}

private final class StatusPillHitView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            StatusPillHitArea.views.remove(self)
        } else {
            StatusPillHitArea.views.add(self)
        }
    }
}

extension StatusPillHitArea {
    static let views = NSHashTable<NSView>.weakObjects()

    /// True when the click lands inside a status pill, whatever SwiftUI view is hit there.
    static func contains(_ event: NSEvent) -> Bool {
        guard let window = event.window else { return false }
        for view in views.allObjects where view.window === window && !view.isHiddenOrHasHiddenAncestor {
            let rect = view.convert(view.bounds, to: nil)
            if rect.contains(event.locationInWindow) { return true }
        }
        return false
    }
}
