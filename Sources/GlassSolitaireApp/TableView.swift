import AppKit
import QuartzCore
import SwiftUI
import GlassSolitaireEngine

struct TableScreen: View {
    @Bindable var model: AppModel
    /// Extra top space while the sidebar is closed: traffic lights end about 33 pt down,
    /// and the cards start about 18 pt down, so 26 pt puts them just under the buttons.
    static let trafficLightClearance: CGFloat = 26

    var body: some View {
        ZStack {
            // No toolbar and no title-bar strip: the felt continues under the traffic lights.
            MetalFeltBackground(theme: model.theme, tile: model.tableBackgroundImage(), scale: model.tableBackgroundScale, bridge: model.metalBridge)
                .ignoresSafeArea(edges: .top)
            GeometryReader { proxy in
                let proposed = proxy.size
                let width = model.tableWidth(proposed: proposed.width)
                // With the sidebar closed the traffic lights sit over the table. Drop the cards
                // below them so the leftmost pile never runs under the buttons.
                let clearance: CGFloat = (model.sidebarIsHidden || model.columnVisibility == .detailOnly) ? Self.trafficLightClearance : 0
                let area = CGSize(width: width, height: max(proposed.height - clearance, 40))
                let boardLayout = model.layout(in: area)
                let needsHorizontalScroll = boardLayout.size.width > area.width + 0.5
                ScrollView(needsHorizontalScroll ? [.horizontal, .vertical] : [.vertical]) {
                    // Identity follows the ruleset so a switch never diffs the previous game's slots.
                    TableCanvas(
                        model: model,
                        area: area,
                        metalBridge: model.metalBridge,
                        topSafeAreaInset: proxy.safeAreaInsets.top,
                        allowsHorizontalScroll: needsHorizontalScroll
                    )
                    .id(model.game.metadata.id)
                }
                .scrollIndicators(needsHorizontalScroll ? .automatic : .hidden, axes: .horizontal)
                .padding(.top, clearance)
                .id(model.game.metadata.id)
                .scrollContentBackground(.hidden)
                // No top scroll edge effect: in windowed mode it drew a translucent strip
                // across the top of the table while the pointer rested on the top edge.
                .scrollEdgeEffectHidden(true, for: .top)
                .frame(width: proposed.width, height: proposed.height, alignment: .topLeading)
                .onChange(of: area, initial: true) { _, newValue in
                    model.updateTableArea(newValue)
                }
                .onChange(of: proposed.width) { _, newValue in
                    model.noteProposedWidth(newValue)
                }
                .background {
                    ColumnSpanProbe(
                        onChange: { model.noteColumnSpan($0) },
                        onWindow: { model.noteGameWindow($0) },
                        onSidebarHidden: { model.noteSidebarHidden($0) }
                    )
                }
            }
            Group {
                if let note = model.statusNote {
                    TableStatusMessage(text: note)
                        .padding(28)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: TableStatusChrome.alignment)
                        .transition(.opacity)
                }
            }
            .animation(TableMotion.fade, value: model.statusNote)
            .allowsHitTesting(false)
            Group {
                if model.victoryCelebrationVisible {
                    WinOverlay(model: model)
                        .transition(.opacity)
                }
            }
            .animation(TableMotion.fade, value: model.victoryCelebrationVisible)
            // Pro FPS HUD (off by default): nothing is built, timed, or observed while it is off.
            if model.profile.showFPSHUD {
                FPSHUDOverlay(model: model)
            }
            TableBottomLeadingControls(model: model)
        }
        .popover(isPresented: $model.showRules, arrowEdge: .bottom) {
            RulesPopover(model: model, meta: model.rulesMetadata)
        }
    }
}

/// Reads the detail column of the enclosing split view. While the sidebar opens, that
/// column keeps its old width and moves right; the width still inside the window is what
/// the cards need.
private struct ColumnSpanProbe: NSViewRepresentable {
    var onChange: (TableColumnSpan) -> Void
    var onWindow: (NSWindow?) -> Void
    var onSidebarHidden: (Bool) -> Void = { _ in }

    func makeNSView(context: Context) -> ColumnSpanView {
        let view = ColumnSpanView()
        view.onChange = onChange
        view.onWindow = onWindow
        view.onSidebarHidden = onSidebarHidden
        return view
    }

    func updateNSView(_ nsView: ColumnSpanView, context: Context) {
        nsView.onChange = onChange
        nsView.onWindow = onWindow
        nsView.onSidebarHidden = onSidebarHidden
        nsView.scheduleSync()
        // SwiftUI calls this for every state change. Wake the sidebar-width link only when
        // the split view or the column frame actually moved; frame and split observers
        // still wake it for sidebar slides that happen between updates.
        nsView.wakeTrackingIfGeometryChanged()
    }

    static func dismantleNSView(_ nsView: ColumnSpanView, coordinator: ()) {
        nsView.tearDown()
    }
}

/// Weak-target proxy so CADisplayLink never retains ColumnSpanView.
@MainActor
private final class ColumnSpanDisplayLinkProxy: NSObject {
    weak var owner: ColumnSpanView?

    init(owner: ColumnSpanView) {
        self.owner = owner
    }

    @objc func tick(_ link: CADisplayLink) {
        guard let owner else {
            link.invalidate()
            return
        }
        owner.tick(link)
    }
}

final class ColumnSpanView: NSView {
    var onChange: (TableColumnSpan) -> Void = { _ in }
    var onWindow: (NSWindow?) -> Void = { _ in }
    var onSidebarHidden: (Bool) -> Void = { _ in }
    private var displayLink: CADisplayLink?
    private var windowObservers: [NSObjectProtocol] = []
    private var last: TableColumnSpan?
    private var lastSidebarHidden: Bool?
    private var pending: TableColumnSpan?
    private var deliverQueued = false
    private var settleDeadline: CFTimeInterval = 0
    private static let settleWindow: CFTimeInterval = 0.45

    var isDisplayLinkPaused: Bool { displayLink?.isPaused ?? true }
    var hasActiveDisplayLink: Bool { displayLink != nil }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            tearDown()
        }
    }

    private var syncQueued = false

    func scheduleSync() {
        guard !syncQueued else { return }
        syncQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.syncQueued = false
            self.onWindow(self.window)
            if let hidden = TableColumnSpan.sidebarIsHidden(from: self) {
                self.onSidebarHidden(hidden)
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        scheduleSync()
        tearDown()
        guard let window else { return }
        // CADisplayLink's own factory is unavailable on macOS. The window's link follows that display's refresh.
        let proxy = ColumnSpanDisplayLinkProxy(owner: self)
        let link = window.displayLink(target: proxy, selector: #selector(ColumnSpanDisplayLinkProxy.tick(_:)))
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        displayLink = link
        installObservers(for: window)
        scheduleSync()
        wakeTracking()
    }

    override func layout() {
        super.layout()
        wakeTracking()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        wakeTracking()
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        wakeTracking()
    }

    private var lastSwiftUIGeometry: [CGRect]?

    /// Wakes the tracking link only when this view, its window, or an ancestor up to the
    /// split view changed frame since the previous SwiftUI update.
    func wakeTrackingIfGeometryChanged() {
        let geometry = geometrySignature()
        defer { lastSwiftUIGeometry = geometry }
        guard geometry != lastSwiftUIGeometry else { return }
        wakeTracking()
    }

    private func geometrySignature() -> [CGRect] {
        var rects: [CGRect] = [frame]
        if let window {
            rects.append(window.frame)
        }
        var cursor: NSView? = superview
        while let current = cursor {
            rects.append(current.frame)
            if current is NSSplitView { break }
            cursor = current.superview
        }
        return rects
    }

    func wakeTracking(duration: CFTimeInterval = ColumnSpanView.settleWindow) {
        guard let window, window.isVisible else {
            displayLink?.isPaused = true
            return
        }
        settleDeadline = max(settleDeadline, CACurrentMediaTime() + duration)
        displayLink?.isPaused = false
    }

    fileprivate func tick(_ link: CADisplayLink) {
        guard let window, window.isVisible else {
            link.isPaused = true
            return
        }
        let changed = sample()
        let now = CACurrentMediaTime()
        if changed {
            settleDeadline = max(settleDeadline, now + Self.settleWindow)
        } else if now >= settleDeadline {
            link.isPaused = true
        }
    }

    /// The sidebar moves on the display refresh. A fixed timer falls between those frames, so the
    /// cards step. Sampling from `layout` re-enters the sidebar list, so the link measures the
    /// column and the next turn applies the newest width. One turn is a single frame, in step with the slide.
    private var pendingSidebarHidden: Bool?

    @discardableResult
    private func sample() -> Bool {
        var changed = false
        if let hidden = TableColumnSpan.sidebarIsHidden(from: self) {
            if lastSidebarHidden != hidden {
                lastSidebarHidden = hidden
                pendingSidebarHidden = hidden
                changed = true
                if let window {
                    GameWindowChrome.sync(window: window)
                }
            }
        }
        if let span = TableColumnSpan.measure(from: self),
           last.map({ !$0.nearlyEquals(span) }) ?? true {
            last = span
            pending = span
            changed = true
        }
        if changed, !deliverQueued {
            deliverQueued = true
            DispatchQueue.main.async { [weak self] in
                self?.deliver()
            }
        }
        return changed
    }

    private func deliver() {
        deliverQueued = false
        if let hidden = pendingSidebarHidden {
            pendingSidebarHidden = nil
            onSidebarHidden(hidden)
        }
        if let pending {
            self.pending = nil
            onChange(pending)
        }
    }

    private func installObservers(for window: NSWindow) {
        let center = NotificationCenter.default
        windowObservers.append(center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.window?.occlusionState.contains(.visible) == true {
                    self.wakeTracking()
                } else {
                    self.displayLink?.isPaused = true
                }
            }
        })
        windowObservers.append(center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.displayLink?.isPaused = true
            }
        })
        let wakeNames: [Notification.Name] = [
            NSWindow.didResizeNotification,
            NSWindow.willStartLiveResizeNotification,
            NSWindow.didEndLiveResizeNotification,
            NSWindow.willEnterFullScreenNotification,
            NSWindow.didEnterFullScreenNotification,
            NSWindow.willExitFullScreenNotification,
            NSWindow.didExitFullScreenNotification,
        ]
        for name in wakeNames {
            windowObservers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if let w = self.window {
                        GameWindowChrome.sync(window: w)
                    }
                    self.wakeTracking()
                }
            })
        }
        let splitNames: [Notification.Name] = [
            NSSplitView.willResizeSubviewsNotification,
            NSSplitView.didResizeSubviewsNotification,
        ]
        for name in splitNames {
            windowObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let split = note.object as? NSSplitView
                MainActor.assumeIsolated {
                    guard let self, let window = self.window, split?.window === window else { return }
                    self.wakeTracking()
                }
            })
        }
        // Sidebar slides move the detail column's origin without resizing ColumnSpanView itself.
        // Observe frame changes along the ancestor chain up to the enclosing NSSplitView and its panes.
        var watchedViews: [NSView] = []
        var cursor: NSView? = self
        while let current = cursor {
            watchedViews.append(current)
            if let split = current as? NSSplitView {
                watchedViews.append(contentsOf: split.subviews)
                break
            }
            cursor = current.superview
        }
        var seenIDs = Set<ObjectIdentifier>()
        for view in watchedViews {
            let id = ObjectIdentifier(view)
            guard seenIDs.insert(id).inserted else { continue }
            view.postsFrameChangedNotifications = true
            windowObservers.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: view, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.wakeTracking()
                }
            })
        }
    }

    func tearDown() {
        displayLink?.invalidate()
        displayLink = nil
        let center = NotificationCenter.default
        for token in windowObservers {
            center.removeObserver(token)
        }
        windowObservers.removeAll()
    }
}

extension TableColumnSpan {
    /// The detail column that contains `view`, and how much of it still meets the window.
    @MainActor
    static func measure(from view: NSView) -> TableColumnSpan? {
        var current: NSView? = view
        while let view = current {
            if let split = view.superview as? NSSplitView {
                guard let content = split.window?.contentView else { return nil }
                // The split view grows past the window while the sidebar opens, so its own
                // frame is not the clip. The on-screen width is what still meets the window.
                let column = split.convert(view.frame, to: nil)
                let windowRect = content.convert(content.bounds, to: nil)
                let visible = column.intersection(windowRect).width
                guard visible > 40, view.frame.width > 40 else { return nil }
                return TableColumnSpan(visibleWidth: visible, columnWidth: view.frame.width)
            }
            current = view.superview
        }
        return nil
    }

    /// True when the split view has no open sidebar column. A collapsed or missing first
    /// column counts as hidden, even if the SwiftUI binding still says the sidebar is shown.
    @MainActor
    static func sidebarIsHidden(from view: NSView) -> Bool? {
        if let window = view.window {
            return sidebarIsHidden(in: window)
        }
        return sidebarIsHidden(walkingFrom: view)
    }

    @MainActor
    static func sidebarIsHidden(in window: NSWindow) -> Bool? {
        guard let root = window.contentView?.superview ?? window.contentView else { return nil }
        return sidebarIsHidden(searching: root)
    }

    @MainActor
    private static func sidebarIsHidden(walkingFrom view: NSView) -> Bool? {
        var current: NSView? = view
        while let node = current {
            if let split = node.superview as? NSSplitView, split.isVertical {
                return hiddenSidebar(in: split)
            }
            current = node.superview
        }
        return nil
    }

    @MainActor
    private static func sidebarIsHidden(searching root: NSView) -> Bool? {
        if let split = root as? NSSplitView, split.isVertical {
            return hiddenSidebar(in: split)
        }
        for child in root.subviews {
            if let hidden = sidebarIsHidden(searching: child) {
                return hidden
            }
        }
        return nil
    }

    @MainActor
    private static func hiddenSidebar(in split: NSSplitView) -> Bool {
        let columns = split.arrangedSubviews
        guard columns.count >= 2 else { return true }
        let sidebar = columns[0]
        return sidebar.isHidden || sidebar.frame.width < 40
    }
}

/// Even gaps, including the ends, so moves, time, and score stay apart when the toolbar has room.
/// Obstacles, such as the game name, split that space. Labels stay in the pieces that remain.
enum ScoreSpreadLayout {
    static func frames(widths: [CGFloat], heights: [CGFloat], in bounds: CGRect, avoiding obstacles: [CGRect] = []) -> [CGRect] {
        guard !widths.isEmpty, widths.count == heights.count, bounds.width > 1 else { return [] }
        let segments = freeSegments(in: bounds, avoiding: obstacles, padding: 10)
        if segments.count == 1 {
            return spread(widths: widths, heights: heights, in: segments[0])
        }
        if segments.isEmpty {
            return spread(widths: widths, heights: heights, in: bounds)
        }
        return spread(widths: widths, heights: heights, across: segments, bounds: bounds)
    }

    /// Horizontal slices of `bounds` that do not meet an obstacle. Padding keeps text off the obstacle.
    static func freeSegments(in bounds: CGRect, avoiding obstacles: [CGRect], padding: CGFloat) -> [CGRect] {
        var blocked: [(CGFloat, CGFloat)] = []
        for obstacle in obstacles {
            guard obstacle.width > 1, obstacle.height > 1 else { continue }
            guard obstacle.maxY >= bounds.minY - 8, obstacle.minY <= bounds.maxY + 8 else { continue }
            let start = max(bounds.minX, obstacle.minX - padding)
            let end = min(bounds.maxX, obstacle.maxX + padding)
            guard end - start > 1 else { continue }
            blocked.append((start, end))
        }
        blocked.sort { $0.0 < $1.0 }
        var merged: [(CGFloat, CGFloat)] = []
        for span in blocked {
            if let last = merged.last, span.0 <= last.1 + 1 {
                merged[merged.count - 1].1 = max(last.1, span.1)
            } else {
                merged.append(span)
            }
        }
        var segments: [CGRect] = []
        var cursor = bounds.minX
        for (start, end) in merged {
            if start - cursor > 8 {
                segments.append(CGRect(x: cursor, y: bounds.minY, width: start - cursor, height: bounds.height))
            }
            cursor = max(cursor, end)
        }
        if bounds.maxX - cursor > 8 {
            segments.append(CGRect(x: cursor, y: bounds.minY, width: bounds.maxX - cursor, height: bounds.height))
        }
        return segments
    }

    private static func spread(widths: [CGFloat], heights: [CGFloat], in bounds: CGRect) -> [CGRect] {
        let text = widths.reduce(0, +)
        let gap = max(0, (bounds.width - text) / CGFloat(widths.count + 1))
        var x = bounds.minX + gap
        return zip(widths, heights).map { width, height in
            let y = bounds.minY + (bounds.height - height) / 2
            let rect = CGRect(x: x, y: y, width: width, height: height)
            x += width + gap
            return rect
        }
    }

    /// Places labels in order across more than one free slice, skipping the blocked part.
    private static func spread(widths: [CGFloat], heights: [CGFloat], across segments: [CGRect], bounds: CGRect) -> [CGRect] {
        let text = widths.reduce(0, +)
        let free = segments.reduce(CGFloat(0)) { $0 + $1.width }
        let gap = max(0, (free - text) / CGFloat(widths.count + 1))
        var segmentIndex = 0
        var x = segments[0].minX + min(gap, max(0, segments[0].width - (widths.first ?? 0)))
        return zip(widths, heights).map { width, height in
            while segmentIndex < segments.count, x + width > segments[segmentIndex].maxX + 0.5 {
                segmentIndex += 1
                if segmentIndex < segments.count {
                    x = segments[segmentIndex].minX + min(gap, 12)
                }
            }
            let host = segmentIndex < segments.count ? segments[segmentIndex] : segments[segments.count - 1]
            let y = bounds.minY + (bounds.height - height) / 2
            let rect = CGRect(x: min(x, host.maxX - width), y: y, width: width, height: height)
            x = rect.maxX + gap
            return rect
        }
    }
}

/// Drop-target, selection, and hint rings. The drop target stays off gold, light blue, and white.
enum TableHighlight {
    static let selection = (red: 0.98, green: 0.82, blue: 0.28)
    static let hint = (red: 0.55, green: 0.88, blue: 1.0)
    static let destination = (red: 0.95, green: 0.36, blue: 0.05)

    static var selectionColor: Color { color(selection) }
    static var hintColor: Color { color(hint) }
    static var destinationColor: Color { color(destination) }

    private static func color(_ rgb: (red: Double, green: Double, blue: Double)) -> Color {
        Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

/// Light card behind the win title. Opaque so green felt and picture tables do not show through.
enum WinCardChrome {
    static let fill = (red: 0.985, green: 0.975, blue: 0.955)
    static let title = (red: 0.11, green: 0.12, blue: 0.14)
    static let detail = (red: 0.24, green: 0.26, blue: 0.30)

    static var fillColor: Color { Color(red: fill.red, green: fill.green, blue: fill.blue) }
    static var titleColor: Color { Color(red: title.red, green: title.green, blue: title.blue) }
    static var detailColor: Color { Color(red: detail.red, green: detail.green, blue: detail.blue) }
}


struct TableCanvas: View {
    var model: AppModel
    var area: CGSize
    var metalBridge: MetalTableBridge
    var topSafeAreaInset: CGFloat
    var allowsHorizontalScroll: Bool = true

    var body: some View {
        // One snapshot: slot indices and the pile array come from the same game value.
        let game = model.game
        let piles = game.state.piles
        let usable = resolvedArea
        let geometry = model.layout(in: usable)
        let metrics = geometry.metrics
        let held = model.heldCardIDs
        let absent = model.absentCardIDs
        let gatheringIDs = model.gatheringCardIDs
        let geometryCardIDs = Set(geometry.cards.map(\.cardID))
        let home = DragReveal.homeFrames(cards: geometry.cards, piles: piles, held: absent)
        let dealingIDs = model.stockDealIDs
        let lingering = model.lingeringFrames().filter { frame in
            !geometryCardIDs.contains(frame.cardID)
                && !gatheringIDs.contains(frame.cardID)
                && !dealingIDs.contains(frame.cardID)
        }
        let lingeringIDs = Set(lingering.map(\.cardID))
        // A card still leaving the stock is drawn by the stock deal itself; never also reveal it
        // under the waste top (Draw 3: the middle drawn card sits right beneath the last one).
        let revealed = home.filter { frame in
            !geometryCardIDs.contains(frame.cardID)
                && !lingeringIDs.contains(frame.cardID)
                && !dealingIDs.contains(frame.cardID)
        }
        let revealedIDs = Set(revealed.map(\.cardID))
        let gathering = model.suitGather
        let dealing = model.stockDeal
        let board = CGSize(
            width: max(geometry.size.width, usable.width),
            height: max(geometry.size.height, usable.height)
        )
        let scene = buildMetalScene(
            geometry: geometry,
            geometryCardIDs: geometryCardIDs,
            piles: piles,
            held: held,
            absent: absent,
            home: home,
            revealed: revealed,
            lingering: lingering,
            lingeringIDs: lingeringIDs,
            gathering: gathering,
            gatheringIDs: gatheringIDs,
            dealing: dealing,
            dealingIDs: dealingIDs,
            metrics: metrics
        )
        let atlasSource = MetalTableBridge.AtlasSource(
            cardsetID: model.profile.cardsetID,
            cardset: model.activeCardset,
            classicDeckURL: model.classicDeckURL,
            friscoDeckURL: model.friscoDeckURL,
            art: model.art,
            theme: model.theme
        )
        metalBridge.update(scene: scene, atlasSource: atlasSource, topSafeAreaInset: topSafeAreaInset)
        return ZStack(alignment: .topLeading) {
            Color.white.opacity(0.001)
                .frame(
                    minWidth: allowsHorizontalScroll ? board.width : nil,
                    maxWidth: allowsHorizontalScroll ? board.width : .infinity,
                    minHeight: board.height,
                    maxHeight: board.height
                )
            ForEach(geometry.slots) { slot in
                if piles.indices.contains(slot.pile), DragReveal.showsEmptyOutline(piles[slot.pile], held: absent) {
                    metalSlotSymbolView(slot, metrics: metrics)
                }
            }
            // VoiceOver proxies for piles with no card on them (empty foundations, free cells,
            // columns, an empty stock). They draw nothing.
            ForEach(geometry.slots) { slot in
                if piles.indices.contains(slot.pile), piles[slot.pile].cards.isEmpty {
                    accessibilitySlotProxy(slot, metrics: metrics)
                }
            }
            ForEach(lingering) { frame in
                if let card = coveredCard(frame) {
                    metalCardMarker(card, frame: frame, metrics: metrics, role: .linger)
                }
            }
            if let cover = model.stockDealCover,
               !geometryCardIDs.contains(cover.cardID),
               !revealedIDs.contains(cover.cardID),
               !lingeringIDs.contains(cover.cardID),
               !dealingIDs.contains(cover.cardID),
               let card = coveredCard(cover) {
                metalCardMarker(card, frame: cover, metrics: metrics, role: .linger)
            }
            ForEach(geometry.cards) { frame in
                if !gatheringIDs.contains(frame.cardID),
                   !dealingIDs.contains(frame.cardID),
                   !held.contains(frame.cardID),
                   let card = model.card(at: frame) {
                    metalCardMarker(card, frame: frame, metrics: metrics, role: .resting)
                }
            }
            ForEach(dealing) { item in
                Color.clear
                    .frame(width: metrics.width, height: metrics.height)
                    .background { FrameMarker(name: "card.deal.\(item.cardID)") }
                    .position(x: item.rect.midX, y: item.rect.midY)
                    .allowsHitTesting(false)
            }
            ForEach(revealed) { frame in
                if let card = model.card(at: frame) {
                    metalCardMarker(card, frame: frame, metrics: metrics, role: .resting)
                }
            }
            ForEach(geometry.slots) { slot in
                if let badge = model.badge(for: slot) {
                    Text(badge)
                        .font(.system(size: max(9, 11 * metrics.scale), weight: .semibold))
                        .foregroundStyle(Color.clear)
                        .padding(.horizontal, 5 * metrics.scale)
                        .padding(.vertical, 1 * metrics.scale)
                        .background(Color.clear, in: Capsule())
                        .position(x: slot.rect.midX, y: slot.rect.maxY + 8 * metrics.scale)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(
            minWidth: allowsHorizontalScroll ? board.width : nil,
            maxWidth: allowsHorizontalScroll ? board.width : .infinity,
            minHeight: board.height,
            maxHeight: board.height,
            alignment: .topLeading
        )
        .background { TableCanvasAnchorBox(model: model, metalBridge: metalBridge) }
        // Since v1.1.1 the sidebar slide is a SwiftUI animation of the table width. The cards
        // take part in that same animation, so they ease with the sidebar instead of jumping
        // to the final size. (With NavigationSplitView the split moved in AppKit, frame by frame.)
    }

    static func buildMetalScene(model: AppModel, area: CGSize) -> MetalTableScene {
        let canvas = TableCanvas(
            model: model,
            area: area,
            metalBridge: MetalTableBridge(),
            topSafeAreaInset: 0
        )
        let piles = model.game.state.piles
        let usable = canvas.resolvedArea
        let geometry = model.layout(in: usable)
        let metrics = geometry.metrics
        let held = model.heldCardIDs
        let absent = model.absentCardIDs
        let gatheringIDs = model.gatheringCardIDs
        let geometryCardIDs = Set(geometry.cards.map(\.cardID))
        let home = DragReveal.homeFrames(cards: geometry.cards, piles: piles, held: absent)
        let dealingIDs = model.stockDealIDs
        let lingering = model.lingeringFrames().filter { frame in
            !geometryCardIDs.contains(frame.cardID)
                && !gatheringIDs.contains(frame.cardID)
                && !dealingIDs.contains(frame.cardID)
        }
        let lingeringIDs = Set(lingering.map(\.cardID))
        // A card still leaving the stock is drawn by the stock deal itself; never also reveal it
        // under the waste top (Draw 3: the middle drawn card sits right beneath the last one).
        let revealed = home.filter { frame in
            !geometryCardIDs.contains(frame.cardID)
                && !lingeringIDs.contains(frame.cardID)
                && !dealingIDs.contains(frame.cardID)
        }
        return canvas.buildMetalScene(
            geometry: geometry,
            geometryCardIDs: geometryCardIDs,
            piles: piles,
            held: held,
            absent: absent,
            home: home,
            revealed: revealed,
            lingering: lingering,
            lingeringIDs: lingeringIDs,
            gathering: model.suitGather,
            gatheringIDs: gatheringIDs,
            dealing: model.stockDeal,
            dealingIDs: dealingIDs,
            metrics: metrics
        )
    }

    private func buildMetalScene(
        geometry: TableGeometry,
        geometryCardIDs: Set<Int>,
        piles: [Pile],
        held: Set<Int>,
        absent: Set<Int>,
        home: [CardFrame],
        revealed: [CardFrame],
        lingering: [CardFrame],
        lingeringIDs: Set<Int>,
        gathering: [CardFrame],
        gatheringIDs: Set<Int>,
        dealing: [StockDealCard],
        dealingIDs: Set<Int>,
        metrics: CardMetrics
    ) -> MetalTableScene {
        var slots: [SlotInstance] = []
        var slotPileIndices: [Int] = []
        slots.reserveCapacity(geometry.slots.count)
        slotPileIndices.reserveCapacity(geometry.slots.count)
        let showAllSlotsForCascade = model.victoryCelebrationVisible
        let isCathedrale = AppearanceID.isCathedraleCardset(model.profile.cardsetID)
        // Cathédrale uses a crisp square stained-glass panel silhouette (1.5 pt base radius for
        // silky AA & bevel normals); all other decks retain standard rounded card corners.
        let deckCornerRadius: Float = isCathedrale ? Float(max(1.5, 1.5 * metrics.scale)) : Float(metrics.corner)

        for slot in geometry.slots {
            guard slot.rect.width > 0, slot.rect.height > 0,
                  piles.indices.contains(slot.pile),
                  showAllSlotsForCascade
                    || piles[slot.pile].kind == .foundation
                    || DragReveal.showsEmptyOutline(piles[slot.pile], held: absent) else { continue }
            let ring = slotRing(slot)
            let height = min(slot.rect.height, metrics.height)
            slots.append(SlotInstance(
                center: SIMD2(Float(slot.rect.midX), Float(slot.rect.minY + metrics.height / 2)),
                size: SIMD2(Float(slot.rect.width), Float(height)),
                cornerRadius: deckCornerRadius,
                lineWidth: Float((ring == nil ? 1.2 : 2.5) * metrics.scale),
                fillAlpha: 0.16,
                strokeAlpha: 0.38,
                ringColor: ring.map { FeltUniforms.srgbComponents($0) } ?? .zero
            ))
            slotPileIndices.append(slot.pile)
        }

        var slotGlyphs: [TableDecorator] = []
        for slot in geometry.slots {
            guard slot.rect.width > 0, slot.rect.height > 0,
                  piles.indices.contains(slot.pile),
                  showAllSlotsForCascade
                    || piles[slot.pile].kind == .foundation
                    || DragReveal.showsEmptyOutline(piles[slot.pile], held: absent) else { continue }
            let symbol = model.slotPlaceholderSymbol(for: slot)
            guard !symbol.isEmpty else { continue }
            slotGlyphs.append(TableDecorator(
                style: .slotSymbol,
                text: symbol,
                center: SIMD2(Float(slot.rect.midX), Float(slot.rect.minY + metrics.height / 2)),
                scale: Float(metrics.scale),
                pileIndex: slot.pile
            ))
        }
        let absentFromResting = absent.union(dealingIDs).union(gatheringIDs)
        let drawnCountsByPile = Dictionary(grouping: geometry.cards, by: \.pile).mapValues(\.count)
        var stackRestingCounts: [Int: Int] = [:]
        for slot in geometry.slots where piles.indices.contains(slot.pile) {
            let isSingleRectStack = (drawnCountsByPile[slot.pile] ?? 0) <= 1
            if isSingleRectStack {
                stackRestingCounts[slot.pile] = DragReveal.restingCards(piles[slot.pile], held: absentFromResting).count
            }
        }
        // Stock deal in flight: a dealt card still sitting on (or flipping over) the stock counts as
        // part of the stock until it leaves, so the stock keeps its depth instead of flashing thinner.
        // Dealt cards join the waste only when they land, so the waste keeps its previous depth.
        let dealtStillOnStock: [StockDealCard] = dealing.filter { item in
            guard let stockSlot = geometry.slots.first(where: { $0.kind == .talon }) else { return false }
            let dx = abs(item.rect.midX - stockSlot.rect.midX)
            let dy = abs(item.rect.midY - stockSlot.rect.midY)
            return dx < metrics.width * 0.5 && dy < metrics.height * 0.5
        }
        let startedDealIDs = Set(dealing.map(\.cardID))
        let dealtNotStarted = dealingIDs.subtracting(startedDealIDs).count
        if !dealingIDs.isEmpty, let stockSlot = geometry.slots.first(where: { $0.kind == .talon }) {
            stackRestingCounts[stockSlot.pile, default: 0] += dealtStillOnStock.count + dealtNotStarted
        }

        var pileBadges: [TableDecorator] = []
        for slot in geometry.slots {
            guard let badge = model.badge(for: slot) else { continue }
            let stackBottom = CGFloat(PileStackVolume.bottomThickness(for: stackRestingCounts[slot.pile] ?? 0)) * metrics.scale
            pileBadges.append(TableDecorator(
                style: .pileBadge,
                text: badge,
                center: SIMD2(Float(slot.rect.midX), Float(slot.rect.maxY + 8 * metrics.scale + stackBottom)),
                scale: Float(metrics.scale),
                pileIndex: slot.pile
            ))
        }

        let isFrisco = (AppearanceID.isFriscoCardset(model.profile.cardsetID) && model.hasFriscoDeck)
            || AppearanceID.isCathedraleCardset(model.profile.cardsetID)
        let isClassic = model.profile.cardsetID == AppearanceID.classicCardset && model.hasClassicDeck
        let usesPaperBorder = !isFrisco && (isClassic
            || model.profile.cardsetID == AppearanceID.builtinCardset
            || model.activeCardset == nil)
        let borderAlpha: Float = usesPaperBorder ? 0.28 : 0
        let cardScale = Float(metrics.scale)
        let cardSize = SIMD2<Float>(Float(metrics.width), Float(metrics.height))
        let cornerRadius = deckCornerRadius
        let ringWidthBase = Float(max(2, 3 * metrics.scale))

        var entries: [(z: Double, order: Int, instance: CardInstance)] = []
        var cardPiles: [Int32: Int] = [:]
        var cardPileIndices: [Int32: Int] = [:]
        var cardRestingY: [Int32: Float] = [:]
        entries.reserveCapacity(geometry.cards.count + lingering.count + gathering.count + dealing.count + revealed.count)
        var order = 0

        func makeCardInstance(
            _ card: Card,
            frame: CardFrame,
            homeFrames: [CardFrame],
            role: CardRole
        ) -> CardInstance {
            let lifted = role == .hand
            let offset = (role == .keeper || role == .linger) ? .zero : model.presentationOffset(for: frame)
            // Relaxed (Amplo) spacing already shows each covered card's own corner index,
            // so the extra far-right suit mark is only drawn for Compact and Normal.
            let covered = (isClassic || isFrisco) && model.profile.cardSpacing != .relaxed
                && card.faceUp && (role == .resting || role == .gather) && verticallyCovered(frame, among: homeFrames, metrics: metrics)
            let ring: Color? = {
                if model.isSelected(pile: frame.pile, index: frame.index) { return TableHighlight.selectionColor }
                if model.isDestination(pile: frame.pile, index: frame.index) { return TableHighlight.destinationColor }
                if model.isHinted(pile: frame.pile, index: frame.index) { return TableHighlight.hintColor }
                return nil
            }()
            var instance = CardInstance(
                center: SIMD2(Float(frame.rect.midX + offset.width), Float(frame.rect.midY + offset.height)),
                size: cardSize,
                elevation: lifted ? 1 : 0,
                rotationZ: lifted ? Float(2.0 * .pi / 180.0) : 0,
                scaleX: lifted ? 1.04 : 1,
                scaleY: lifted ? 1.04 : 1,
                cornerRadius: cornerRadius,
                sliceIndex: card.faceUp ? CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank) : CardSliceLayout.backSlice,
                overlaySlice: covered ? CardSliceLayout.coveredSuitSlice(suit: card.suit) : CardInstance.noOverlay,
                ringWidth: ring == nil ? 0 : ringWidthBase,
                highlightColor: ring.map { FeltUniforms.srgbComponents($0) } ?? .zero,
                opacity: 1,
                borderAlpha: borderAlpha,
                cardScale: cardScale,
                flags: lifted ? CardInstance.flagHeld : 0
            )
            instance.cardID = Int32(card.id)
            instance.faceSlice = CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank)
            if lifted, let drag = model.drag {
                instance.stackIndex = Int32(max(0, frame.index - drag.anchorIndex))
            }
            cardPiles[instance.cardID] = frame.pile
            cardPileIndices[instance.cardID] = frame.index
            cardRestingY[instance.cardID] = Float(frame.rect.midY)
            return instance
        }

        // Physical deck thickness: crisp under-deck paper-edge slices beneath multi-card stacks
        // (Stock, Waste, Foundations, Reserve). Always stationary, strictly behind pile cards and badges.
        for slot in geometry.slots {
            let restingCount = stackRestingCounts[slot.pile] ?? 0
            let baseCenter = SIMD2<Float>(Float(slot.rect.midX), Float(slot.rect.minY + metrics.height / 2))
            let slices = PileStackVolume.makeEdgeSlices(
                slotCenter: baseCenter,
                cardSize: cardSize,
                cornerRadius: cornerRadius,
                cardScale: cardScale,
                restingCount: restingCount,
                pileIndex: slot.pile
            )
            let count = slices.count
            for (idx, slice) in slices.enumerated() {
                var slice = slice
                if isFrisco { slice.flags |= CardInstance.flagGlassEdge }
                slice.motionPad = Float(restingCount)
                let layer = count - idx
                entries.append((slot.z + 0.1 - Double(layer) * 0.01, order, slice))
                order += 1
            }
        }

        // Frisco Liquid Glass: face-up single-rect piles (waste, foundations) draw the real
        // face of the card directly beneath the top card, so the translucent top card refracts the
        // blurred colors and pips of the card underneath instead of the frosted stack slabs.
        // Face-down piles (stock) never get this, so nothing underneath a back is ever revealed.
        if isFrisco {
            for slot in geometry.slots where piles.indices.contains(slot.pile) {
                guard (drawnCountsByPile[slot.pile] ?? 0) <= 1 else { continue }
                // Cards still marked unlanded by the raise timer have often already landed:
                // the timer lasts flightHold (0.70 s), past the visual landing. Count them as
                // resting for the face underneath once the flight cover / linger is gone, so the
                // card beneath is not missing until that timer expires.
                let heldOnly = held
                let resting = DragReveal.restingCards(piles[slot.pile], held: heldOnly)
                guard resting.count >= 2 else { continue }
                let top = resting[resting.count - 1]
                let beneath = resting[resting.count - 2]
                guard top.faceUp, beneath.faceUp else { continue }
                let drawnTop = geometry.cards.contains(where: { $0.pile == slot.pile && $0.cardID == top.id && !held.contains($0.cardID) })
                let coverTop = model.stockDealCover.map { $0.pile == slot.pile && $0.cardID == top.id } ?? false
                let coverPresent = model.stockDealCover.map { $0.pile == slot.pile } ?? false
                let lingerPresent = lingering.contains(where: { $0.pile == slot.pile })
                let dealingPresent = !dealing.isEmpty && piles[slot.pile].kind == .waste
                // While the previous top is still drawn as the stock-deal cover or a linger, it is
                // already the visible card underneath; don't draw it twice.
                guard drawnTop || coverTop || (!coverPresent && !lingerPresent && !dealingPresent) else { continue }
                let face = CardSliceLayout.faceSlice(suit: beneath.suit, rank: beneath.rank)
                var under = CardInstance(
                    center: SIMD2(Float(slot.rect.midX), Float(slot.rect.minY + metrics.height / 2)),
                    size: cardSize,
                    cornerRadius: cornerRadius,
                    sliceIndex: face,
                    overlaySlice: CardInstance.noOverlay,
                    opacity: 1,
                    borderAlpha: 0,
                    cardScale: cardScale,
                    flags: CardInstance.flagUnderStackFace
                )
                under.cardID = CardInstance.noCardID
                under.faceSlice = face
                under.stackIndex = Int32(slot.pile)
                entries.append((slot.z + 0.3, order, under))
                order += 1
            }
        }

        for frame in lingering {
            if let card = coveredCard(frame) {
                entries.append((frame.z, order, makeCardInstance(card, frame: frame, homeFrames: home, role: .linger)))
                order += 1
            }
        }
        let revealedIDs = Set(revealed.map(\.cardID))
        if let cover = model.stockDealCover,
           !geometryCardIDs.contains(cover.cardID),
           !revealedIDs.contains(cover.cardID),
           !lingeringIDs.contains(cover.cardID),
           !dealingIDs.contains(cover.cardID),
           let card = coveredCard(cover) {
            entries.append((cover.z, order, makeCardInstance(card, frame: cover, homeFrames: home, role: .linger)))
            order += 1
        }
        for frame in geometry.cards {
            if !gatheringIDs.contains(frame.cardID),
               !dealingIDs.contains(frame.cardID),
               !held.contains(frame.cardID),
               let card = model.card(at: frame) {
                entries.append((model.stackOrder(for: frame), order, makeCardInstance(card, frame: frame, homeFrames: home, role: .resting)))
                order += 1
            }
        }
        for frame in gathering {
            if let card = model.card(id: frame.cardID) {
                entries.append((CardStacking.flight + frame.z, order, makeCardInstance(card, frame: frame, homeFrames: gathering, role: .gather)))
                order += 1
            }
        }
        for item in dealing {
            let visual = item.visualCard
            var inst = CardInstance(
                center: SIMD2(Float(item.rect.midX), Float(item.rect.midY)),
                size: cardSize,
                elevation: 0.35,
                rotationZ: 0,
                scaleX: 1,
                scaleY: 1,
                cornerRadius: cornerRadius,
                sliceIndex: visual.faceUp ? CardSliceLayout.faceSlice(suit: visual.suit, rank: visual.rank) : CardSliceLayout.backSlice,
                overlaySlice: CardInstance.noOverlay,
                ringWidth: 0,
                highlightColor: .zero,
                opacity: 1,
                borderAlpha: borderAlpha,
                cardScale: cardScale,
                flags: 0
            )
            inst.cardID = Int32(item.cardID)
            inst.faceSlice = CardSliceLayout.faceSlice(suit: item.card.suit, rank: item.card.rank)
            // Stock draws are built outside makeCardInstance. Record the waste pile so the
            // cascade lift never treats the flying card and the tableau column below the waste
            // as one column just because they share an X.
            if let waste = model.game.layout.waste.first {
                cardPiles[inst.cardID] = waste
            }
            entries.append((CardStacking.flight + 100 + item.z, order, inst))
            order += 1
        }
        // Draw-three: dealt cards whose turn has not started yet still rest face down on the stock.
        if dealtNotStarted > 0, let stockSlot = geometry.slots.first(where: { $0.kind == .talon }) {
            for id in dealingIDs.subtracting(startedDealIDs).sorted() {
                guard let card = model.card(id: id) else { continue }
                var waiting = CardInstance(
                    center: SIMD2(Float(stockSlot.rect.midX), Float(stockSlot.rect.minY + metrics.height / 2)),
                    size: cardSize,
                    cornerRadius: cornerRadius,
                    sliceIndex: CardSliceLayout.backSlice,
                    overlaySlice: CardInstance.noOverlay,
                    opacity: 1,
                    borderAlpha: borderAlpha,
                    cardScale: cardScale,
                    flags: 0
                )
                waiting.cardID = Int32(id)
                waiting.faceSlice = CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank)
                if let talon = model.game.layout.talon.first {
                    cardPiles[waiting.cardID] = talon
                }
                entries.append((stockSlot.z + 0.6, order, waiting))
                order += 1
            }
        }
        for frame in revealed {
            if let card = model.card(at: frame) {
                entries.append((frame.z, order, makeCardInstance(card, frame: frame, homeFrames: home, role: .linger)))
                order += 1
            }
        }
        for frame in geometry.cards {
            if held.contains(frame.cardID), let card = model.card(at: frame) {
                entries.append((model.stackOrder(for: frame), order, makeCardInstance(card, frame: frame, homeFrames: home, role: .hand)))
                order += 1
            }
        }

        // Buried cards of squarely stacked reserve piles (Canfield-style reserves draw only the top
        // card). They join the scene so the opening deal flies every reserve card in one by one
        // instead of popping the whole stack in at the end; at rest they sit exactly under the top card.
        var stackedReserveCards: [Int: [Int32]] = [:]
        let reservePiles = Set(model.game.layout.reserves)
        if !reservePiles.isEmpty {
            var presentIDs = Set(entries.compactMap { $0.instance.cardID == CardInstance.noCardID ? nil : Int($0.instance.cardID) })
            for slot in geometry.slots where reservePiles.contains(slot.pile) && piles.indices.contains(slot.pile) {
                guard (drawnCountsByPile[slot.pile] ?? 0) <= 1 else { continue }
                let pile = piles[slot.pile]
                guard pile.cards.count > 1 else { continue }
                stackedReserveCards[slot.pile] = pile.cards.map { Int32($0.id) }
                for (index, card) in pile.cards.enumerated() where !presentIDs.contains(card.id) && !held.contains(card.id) {
                    presentIDs.insert(card.id)
                    let face = CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank)
                    var inst = CardInstance(
                        center: SIMD2(Float(slot.rect.midX), Float(slot.rect.minY + metrics.height / 2)),
                        size: cardSize,
                        cornerRadius: cornerRadius,
                        sliceIndex: card.faceUp ? face : CardSliceLayout.backSlice,
                        overlaySlice: CardInstance.noOverlay,
                        opacity: 1,
                        borderAlpha: borderAlpha,
                        cardScale: cardScale,
                        flags: 0
                    )
                    inst.cardID = Int32(card.id)
                    inst.faceSlice = face
                    cardPiles[inst.cardID] = slot.pile
                    entries.append((slot.z + 0.2 + Double(index) * 0.001, order, inst))
                    order += 1
                }
            }
        }

        entries.sort { lhs, rhs in
            if lhs.z != rhs.z { return lhs.z < rhs.z }
            return lhs.order < rhs.order
        }
        // Dragged (held) and flying cards sort above CardStacking.flight; they are drawn last,
        // after the pile count badges.
        let instances = entries.map { entry -> CardInstance in
            var instance = entry.instance
            if entry.z >= CardStacking.flight {
                instance.flags |= CardInstance.flagMoving
            }
            return instance
        }
        var scene = MetalTableScene(slots: slots, slotGlyphs: slotGlyphs, cards: instances, pileBadges: pileBadges)
        scene.slotPileIndices = slotPileIndices
        scene.cardPiles = cardPiles
        scene.cardPileIndices = cardPileIndices
        scene.cardRestingY = cardRestingY
        scene.pendingFlightCardIDs = model.pendingFlightCardIDs
        scene.glassAppearance = GlassAppearance(
            glow: model.profile.friscoGlow,
            customGlowHex: model.profile.friscoCustomGlowHex,
            cardsetID: model.profile.cardsetID,
            rayTracing: model.profile.friscoRayTracing
        )
        scene.won = model.victoryCelebrationVisible
        scene.spawnTransitions = model.spawnTransitions
        scene.stockRowDeal = model.stockRowDeal
        scene.dealSerial = model.dealSerial
        scene.dealAnimationEnabled = model.dealAnimationEnabled
        scene.dealOrigin = dealOrigin(geometry: geometry)
        scene.dealStackedPiles = stackedReserveCards
        if model.game.presentsStock, let talon = model.game.layout.talon.first,
           piles.indices.contains(talon), piles[talon].kind == .talon,
           let stockSlot = geometry.slots.first(where: { $0.pile == talon }) {
            scene.stockPileIndex = talon
            if piles[talon].cards.isEmpty {
                scene.emptyStockBadge = TableDecorator(
                    style: .pileBadge,
                    text: "",
                    center: SIMD2(Float(stockSlot.rect.midX), Float(stockSlot.rect.maxY + 8 * metrics.scale)),
                    scale: Float(metrics.scale),
                    pileIndex: talon
                )
            }
        }
        if model.game.presentsWaste, let waste = model.game.layout.waste.first, piles.indices.contains(waste) {
            scene.wastePileIndex = waste
        }
        scene.dealPlan = Self.cachedDealPlan(serial: model.dealSerial, gameID: model.game.metadata.id, dealNumber: model.game.state.dealNumber) {
            buildDealPlan(geometry: geometry, piles: piles)
        }
        scene.canvasSize = SIMD2(Float(max(geometry.size.width, model.tableArea.width)), Float(max(geometry.size.height, model.tableArea.height)))
        if scene.won {
            let cascade = victoryCascadeData(geometry: geometry, cardSize: cardSize, cornerRadius: cornerRadius, borderAlpha: borderAlpha, cardScale: cardScale)
            scene.victoryPiles = cascade.piles
            scene.victoryCards = cascade.launchers
        }
        return scene
    }

    /// The deal plan only matters on the frame where the deal serial changes, so it is built
    /// once per deal serial (and game) instead of on every SwiftUI body evaluation.
    @MainActor private static var dealPlanCache: (serial: Int, gameID: String, dealNumber: Int, plan: [Int32: DealCardPlan])?

    @MainActor static func cachedDealPlan(serial: Int, gameID: String, dealNumber: Int = 0, build: () -> [Int32: DealCardPlan]) -> [Int32: DealCardPlan] {
        if let cached = dealPlanCache, cached.serial == serial, cached.gameID == gameID, cached.dealNumber == dealNumber {
            return cached.plan
        }
        let plan = build()
        dealPlanCache = (serial, gameID, dealNumber, plan)
        return plan
    }

    /// Staged deal plan: Stage 0 = face-down non-waste cards (row-by-row left-to-right),
    /// Stage 1 = face-up non-waste cards (left-to-right), Stage 2 = waste cards (dealt last).
    /// Stock/talon cards stay on the stock and are not part of the flight plan.
    private func buildDealPlan(geometry: TableGeometry, piles: [Pile]) -> [Int32: DealCardPlan] {
        var talonPiles = Set(model.game.layout.talon)
        var wastePiles = Set(model.game.layout.waste)
        for (index, pile) in piles.enumerated() {
            if pile.kind == .talon { talonPiles.insert(index) }
            if pile.kind == .waste { wastePiles.insert(index) }
        }
        var stage0: [CardFrame] = []
        var stage1: [CardFrame] = []
        var stage2: [CardFrame] = []
        for frame in geometry.cards {
            guard !talonPiles.contains(frame.pile) else { continue }
            guard let card = model.card(at: frame) else { continue }
            if wastePiles.contains(frame.pile) {
                stage2.append(frame)
            } else if !card.faceUp {
                stage0.append(frame)
            } else {
                stage1.append(frame)
            }
        }
        let sortRowMajor: (CardFrame, CardFrame) -> Bool = { lhs, rhs in
            if lhs.index != rhs.index { return lhs.index < rhs.index }
            if lhs.pile != rhs.pile { return lhs.pile < rhs.pile }
            return lhs.cardID < rhs.cardID
        }
        // Buried cards of squarely stacked reserve piles are drawn only in the Metal scene, but they
        // fly in with the opening deal too, so they join the plan (bottom card first).
        let planned = Set((stage0 + stage1 + stage2).map(\.cardID))
        let reservePiles = Set(model.game.layout.reserves)
        if !reservePiles.isEmpty {
            let drawnCounts = Dictionary(grouping: geometry.cards, by: \.pile).mapValues(\.count)
            for slot in geometry.slots where reservePiles.contains(slot.pile) && piles.indices.contains(slot.pile) {
                guard (drawnCounts[slot.pile] ?? 0) <= 1 else { continue }
                let base = geometry.cards.first { $0.pile == slot.pile }
                for (index, card) in piles[slot.pile].cards.enumerated() where !planned.contains(card.id) {
                    let frame = CardFrame(
                        cardID: card.id,
                        pile: slot.pile,
                        index: index,
                        count: piles[slot.pile].cards.count - index,
                        rect: base?.rect ?? slot.rect,
                        z: base?.z ?? slot.z
                    )
                    if wastePiles.contains(slot.pile) {
                        stage2.append(frame)
                    } else if !card.faceUp {
                        stage0.append(frame)
                    } else {
                        stage1.append(frame)
                    }
                }
            }
        }
        stage0.sort(by: sortRowMajor)
        stage1.sort(by: sortRowMajor)
        stage2.sort(by: sortRowMajor)

        var plan: [Int32: DealCardPlan] = [:]
        plan.reserveCapacity(stage0.count + stage1.count + stage2.count)
        for (i, frame) in stage0.enumerated() {
            plan[Int32(frame.cardID)] = DealCardPlan(stage: 0, order: i)
        }
        for (i, frame) in stage1.enumerated() {
            plan[Int32(frame.cardID)] = DealCardPlan(stage: 1, order: i)
        }
        for (i, frame) in stage2.enumerated() {
            plan[Int32(frame.cardID)] = DealCardPlan(stage: 2, order: i)
        }
        return plan
    }

    /// Stock / talon slot center, the origin of the staggered initial-deal arcs.
    private func dealOrigin(geometry: TableGeometry) -> SIMD2<Float>? {
        let piles = model.game.state.piles
        let talon = model.game.layout.talon.first ?? piles.firstIndex { $0.kind == .talon }
        if let talon {
            if let slot = geometry.slots.first(where: { $0.pile == talon }) {
                return SIMD2(Float(slot.rect.midX), Float(slot.rect.midY))
            }
            if let card = geometry.cards.first(where: { $0.pile == talon }) {
                return SIMD2(Float(card.rect.midX), Float(card.rect.midY))
            }
        }
        // No stock: deal cleanly from the top-left margin inside the visible canvas.
        let originX = geometry.metrics.margin + geometry.metrics.width / 2
        let originY = geometry.metrics.margin + geometry.metrics.height / 2
        return SIMD2(Float(originX), Float(originY))
    }

    /// Foundation (or fallback) piles and strict top-down round-robin launchers for the victory
    /// cascade: Kings first, then Queens, Jacks, ... down to Aces, emptying every pile cleanly.
    private func victoryCascadeData(
        geometry: TableGeometry,
        cardSize: SIMD2<Float>,
        cornerRadius: Float,
        borderAlpha: Float,
        cardScale: Float
    ) -> (piles: [VictoryPile], launchers: [CardInstance]) {
        let piles = model.game.state.piles
        let metrics = geometry.metrics
        let drawnCountsByPile = Dictionary(grouping: geometry.cards, by: \.pile).mapValues(\.count)
        let frameByCardID = Dictionary(geometry.cards.map { ($0.cardID, $0) }, uniquingKeysWith: { first, _ in first })

        func makeVictoryPile(index: Int, pile: Pile) -> VictoryPile? {
            let slot = geometry.slots.first { $0.pile == index }
            let top = geometry.cards.last { $0.pile == index }
            guard let baseRect = slot?.rect ?? top?.rect else { return nil }
            let slotCenter = SIMD2<Float>(Float(baseRect.midX), Float(baseRect.minY + metrics.height / 2))
            let isSingleRectStack = (drawnCountsByPile[index] ?? 0) <= 1
            let badgeBaseY = Float((slot?.rect.maxY ?? baseRect.maxY) + 8 * metrics.scale)
            var cards: [CardInstance] = []
            cards.reserveCapacity(pile.cards.count)
            for card in pile.cards {
                let center: SIMD2<Float>
                if !isSingleRectStack, let frame = frameByCardID[card.id] {
                    center = SIMD2(Float(frame.rect.midX), Float(frame.rect.midY))
                } else {
                    center = slotCenter
                }
                let face = CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank)
                var inst = CardInstance(
                    center: center,
                    size: cardSize,
                    cornerRadius: cornerRadius,
                    sliceIndex: card.faceUp ? face : CardSliceLayout.backSlice,
                    borderAlpha: borderAlpha,
                    cardScale: cardScale
                )
                inst.cardID = Int32(card.id)
                inst.faceSlice = face
                cards.append(inst)
            }
            return VictoryPile(
                pileIndex: index,
                cards: cards,
                slotCenter: slotCenter,
                cardSize: cardSize,
                cornerRadius: cornerRadius,
                cardScale: cardScale,
                isSingleRectStack: isSingleRectStack,
                badgeBaseY: badgeBaseY
            )
        }

        var victoryPiles: [VictoryPile] = []
        for (index, pile) in piles.enumerated() where pile.kind == .foundation && !pile.cards.isEmpty {
            if let vp = makeVictoryPile(index: index, pile: pile) {
                victoryPiles.append(vp)
            }
        }
        if victoryPiles.isEmpty {
            // Games that finish without cards on foundations (Spider-style gathers, Yukon variants,
            // Pyramid clearance, and similar): launch from every occupied pile instead, tableau
            // columns first, then the remaining piles, so the celebration still plays.
            let order: [PileKind] = [.tableau, .reserve, .freeCell, .waste, .talon]
            for kind in order {
                for (index, pile) in piles.enumerated() where pile.kind == kind && !pile.cards.isEmpty {
                    if let vp = makeVictoryPile(index: index, pile: pile) {
                        victoryPiles.append(vp)
                    }
                }
            }
        }
        guard !victoryPiles.isEmpty else { return ([], []) }

        var launchers: [CardInstance] = []
        let deepest = victoryPiles.map { $0.cards.count }.max() ?? 0
        for depth in 0..<deepest {
            for vp in victoryPiles {
                let i = vp.cards.count - 1 - depth
                guard i >= 0 else { continue }
                var inst = vp.cards[i]
                inst.sliceIndex = inst.faceSlice
                launchers.append(inst)
            }
        }
        return (victoryPiles, launchers)
    }

    /// Invisible accessibility copy of the empty-slot glyph. The glyph itself is drawn inside
    /// the Metal pass, under every card, so a dragged card never shows a slot symbol through it.
    @ViewBuilder
    private func metalSlotSymbolView(_ slot: SlotFrame, metrics: CardMetrics) -> some View {
        let symbol = model.placeholder(for: slot)
        if !symbol.isEmpty {
            Text(symbol)
                .font(.system(size: (symbol.count > 1 ? 18 : 26) * metrics.scale, weight: .semibold, design: .serif))
                .foregroundStyle(Color.clear)
                .frame(width: slot.rect.width, height: min(slot.rect.height, metrics.height))
                .position(x: slot.rect.midX, y: slot.rect.minY + metrics.height / 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Invisible layout marker and accessibility proxy for a Metal-rendered card.
    @ViewBuilder
    private func metalCardMarker(_ card: Card, frame: CardFrame, metrics: CardMetrics, role: CardRole) -> some View {
        let offset = role == .linger ? .zero : model.presentationOffset(for: frame)
        Color.clear
            .frame(width: metrics.width, height: metrics.height)
            .background {
                if role == .resting {
                    FrameMarker(name: "card.\(frame.pile).\(frame.index)")
                } else if role == .linger {
                    FrameMarker(name: "card.linger.\(frame.cardID)")
                }
            }
            .position(x: frame.rect.midX, y: frame.rect.midY)
            .offset(offset)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityCardLabel(card, frame: frame))
            .modifier(TableCardAccessibilityActions(model: model, frame: frame, enabled: role == .resting))
    }

    private func accessibilityCardLabel(_ card: Card, frame: CardFrame) -> String {
        let piles = model.game.state.piles
        guard piles.indices.contains(frame.pile) else {
            return card.faceUp ? card.named(model.catalogLanguage) : StringCatalog.text("card.faceDown", model.catalogLanguage)
        }
        return TableAccessibilityCopy.cardLabel(
            card: card,
            pile: piles[frame.pile],
            index: frame.index,
            selected: model.accessibilityIsSelected(frame),
            language: model.catalogLanguage
        )
    }

    /// Invisible VoiceOver proxy for an empty pile: label with the pile name, and a drop action
    /// while a selection can land there. Stock slots deal.
    private func accessibilitySlotProxy(_ slot: SlotFrame, metrics: CardMetrics) -> some View {
        let piles = model.game.state.piles
        let label = piles.indices.contains(slot.pile)
            ? TableAccessibilityCopy.slotLabel(pile: piles[slot.pile], language: model.catalogLanguage)
            : ""
        return Color.clear
            .frame(width: slot.rect.width, height: min(slot.rect.height, metrics.height))
            .position(x: slot.rect.midX, y: slot.rect.minY + metrics.height / 2)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .modifier(TableSlotAccessibilityActions(model: model, slot: slot))
    }

    private var resolvedArea: CGSize {
        area.width > 40 && area.height > 40 ? area : model.tableArea
    }

    private enum CardRole {
        /// Sitting on the table, including a card revealed under the hand.
        case resting
        /// The original view, kept in place while the hand copy follows the pointer. It does not paint.
        case keeper
        /// The copy that follows the pointer.
        case hand
        /// A card the next card is covering. It stays fully drawn until the card on top has arrived.
        case linger
        /// A completed Spider suit gathering on its column, then the Ace flying home.
        case gather
    }

    /// A covered card is still in its pile, just no longer the one the layout draws.
    private func coveredCard(_ frame: CardFrame) -> Card? {
        if let card = model.card(at: frame) { return card }
        for pile in model.game.state.piles {
            if let card = pile.cards.first(where: { $0.id == frame.cardID }) {
                return card
            }
        }
        return nil
    }

    private func slotRing(_ slot: SlotFrame) -> Color? {
        if model.isDestination(pile: slot.pile, index: nil) { return TableHighlight.destinationColor }
        if model.isHinted(pile: slot.pile, index: nil) { return TableHighlight.hintColor }
        return nil
    }

    /// A later card in the same column hides everything below the fan offset.
    /// Cards in the hand are not in `home`, so the card they covered is drawn in full.
    private func verticallyCovered(_ frame: CardFrame, among home: [CardFrame], metrics: CardMetrics) -> Bool {
        guard let below = home.first(where: { $0.pile == frame.pile && $0.index == frame.index + 1 }) else {
            return false
        }
        let dy = below.rect.minY - frame.rect.minY
        let sameColumn = abs(below.rect.minX - frame.rect.minX) < max(2, metrics.width * 0.02)
        return sameColumn && dy > 1 && dy < metrics.height
    }
}

struct FeltBackground: View {
    var theme: FeltTheme
    var tile: NSImage?
    var scale: TileScale

    var body: some View {
        GeometryReader { proxy in
            let bounds = proxy.size
            ZStack {
                RadialGradient(
                    colors: [theme.highlight, theme.base],
                    center: .center,
                    startRadius: 40,
                    endRadius: 980
                )
                if let tile {
                    tileView(tile, in: bounds)
                }
            }
            .frame(width: bounds.width, height: bounds.height)
            .clipped()
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func tileView(_ tile: NSImage, in bounds: CGSize) -> some View {
        switch scale {
        case .tile:
            Image(nsImage: tile)
                .resizable(resizingMode: .tile)
                .frame(width: bounds.width, height: bounds.height)
        case .stretch:
            Image(nsImage: tile)
                .resizable()
                .frame(width: bounds.width, height: bounds.height)
        case .aspect:
            let frame = TableTileFrame.cover(imageSize: tile.size, bounds: bounds)
            Image(nsImage: tile)
                .resizable()
                .frame(width: frame.width, height: frame.height)
                .frame(width: bounds.width, height: bounds.height)
                .clipped()
        }
    }
}

/// A native picker, so the menu (sidebar popup or menu bar submenu) marks the active choice
/// with the system checkmark. A custom label with a checkmark image lost that mark.
struct CardsetPicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    private var selection: Binding<String> {
        Binding(
            get: { model.profile.cardsetID },
            set: { id in
                MainActor.assumeIsolated {
                    model.selectCardset(id)
                }
            }
        )
    }

    var body: some View {
        Picker(model.text("toolbar.cardset"), selection: selection) {
            if model.hasClassicDeck {
                Text(model.text("settings.classicCards")).tag(AppearanceID.classicCardset)
            }
            if model.hasFriscoDeck {
                Divider()
                ForEach(FriscoVariation.allCases, id: \.self) { variation in
                    Text(model.text(variation.localizationKey)).tag(variation.cardsetID)
                }
            }
            Divider()
            Text(model.text("settings.cathedrale")).tag(AppearanceID.cathedrale)
            let discovered = model.library.cardsets.filter {
                $0.id != AppearanceID.builtinCardset
                    && $0.id != AppearanceID.classicCardset
                    && !AppearanceID.isFriscoCardset($0.id)
                    && !AppearanceID.isCathedraleCardset($0.id)
            }
            if !discovered.isEmpty {
                Divider()
                ForEach(discovered) { cardset in
                    Text(cardset.name).tag(cardset.id)
                }
            }
        }
        .modifier(SidebarMenuChrome(inSidebar: inSidebar, marker: "sidebar.cardset"))
    }
}

struct TablePicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    private static let customTag = "custom.image"

    private var selection: Binding<String> {
        Binding(
            get: { model.hasCustomTableBackground ? Self.customTag : model.profile.tableID },
            set: { id in
                MainActor.assumeIsolated {
                    if id == Self.customTag { return }
                    if let theme = FeltTheme.allCases.first(where: { AppearanceID.felt($0.rawValue) == id }) {
                        model.selectFelt(theme)
                    } else if let tile = model.library.tiles.first(where: { AppearanceID.tile($0.id) == id }) {
                        model.selectTile(tile)
                    }
                }
            }
        )
    }

    var body: some View {
        Picker(model.text("toolbar.table"), selection: selection) {
            Section(model.text("settings.feltThemes")) {
                ForEach(FeltTheme.allCases) { theme in
                    Text(model.feltTitle(theme)).tag(AppearanceID.felt(theme.rawValue))
                }
            }
            if !model.library.tiles.isEmpty {
                Section(model.text("settings.tiles")) {
                    ForEach(model.library.tiles) { tile in
                        Text(tile.name).tag(AppearanceID.tile(tile.id))
                    }
                }
            }
            if model.hasCustomTableBackground {
                Divider()
                Text(model.text("settings.customTableImage")).tag(Self.customTag)
            }
        }
        .modifier(SidebarMenuChrome(inSidebar: inSidebar, marker: "sidebar.table"))
        if !inSidebar {
            HStack(spacing: 8) {
                Spacer()
                Button(model.text("settings.chooseTableImage")) {
                    model.chooseCustomTableBackground()
                }
                if model.hasCustomTableBackground {
                    Button(model.text("settings.removeTableImage")) {
                        model.clearCustomTableBackground()
                    }
                }
            }
        } else {
            Button(model.text("settings.chooseTableImage")) {
                model.chooseCustomTableBackground()
            }
            if model.hasCustomTableBackground {
                Button(model.text("settings.removeTableImage")) {
                    model.clearCustomTableBackground()
                }
            }
        }
    }
}

struct SoundPicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    var body: some View {
        if inSidebar {
            SettingsSwitchRow(
                title: model.text("toolbar.sound"),
                help: model.text("toolbar.sound"),
                isOn: model.profile.soundEnabled,
                marker: "sidebar.sound"
            ) { model.setSoundEnabled($0) }
        } else {
            Toggle(
                model.text("toolbar.sound"),
                isOn: Binding(
                    get: { model.profile.soundEnabled },
                    set: { value in
                        MainActor.assumeIsolated {
                            model.setSoundEnabled(value)
                        }
                    }
                )
            )
        }
    }
}

struct TallColumnBehaviorPicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    private var selection: Binding<TallColumnBehavior> {
        Binding(
            get: { model.profile.tallColumnBehavior },
            set: { behavior in
                MainActor.assumeIsolated {
                    model.setTallColumnBehavior(behavior)
                }
            }
        )
    }

    var body: some View {
        Picker(model.text("settings.tallColumns"), selection: selection) {
            ForEach(TallColumnBehavior.allCases, id: \.self) { behavior in
                Text(model.tallColumnBehaviorTitle(behavior)).tag(behavior)
            }
        }
        .help(model.text("settings.tallColumnsHelp"))
        .modifier(SidebarMenuChrome(inSidebar: inSidebar, marker: "sidebar.tallColumns"))
    }
}

struct CardSpacingPicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    private var selection: Binding<CardSpacing> {
        Binding(
            get: { model.profile.cardSpacing },
            set: { spacing in
                MainActor.assumeIsolated {
                    model.setCardSpacing(spacing)
                }
            }
        )
    }

    var body: some View {
        Picker(model.text("settings.cardSpacing"), selection: selection) {
            ForEach(CardSpacing.allCases, id: \.self) { spacing in
                Text(model.cardSpacingTitle(spacing)).tag(spacing)
            }
        }
        .help(model.text("settings.cardSpacingHelp"))
        .modifier(SidebarMenuChrome(inSidebar: inSidebar, marker: "sidebar.cardSpacing"))
    }
}

struct SoundSetPicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    private var selection: Binding<CardSoundSet> {
        Binding(
            get: { model.profile.soundSet },
            set: { set in
                MainActor.assumeIsolated {
                    model.setSoundSet(set)
                }
            }
        )
    }

    var body: some View {
        Picker(model.text("settings.soundSet"), selection: selection) {
            ForEach(CardSoundSet.allCases, id: \.self) { set in
                Text(model.soundSetTitle(set)).tag(set)
            }
        }
        .modifier(SidebarMenuChrome(inSidebar: inSidebar, marker: "sidebar.soundSet"))
    }
}

struct HintModePicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    var body: some View {
        if inSidebar {
            SettingsSwitchRow(
                title: model.text("settings.automaticHints"),
                help: model.text("settings.automaticHintsHelp"),
                isOn: model.profile.automaticHints,
                marker: "sidebar.automaticHints"
            ) { model.setAutomaticHints($0) }
        } else {
            Toggle(
                model.text("settings.automaticHints"),
                isOn: Binding(
                    get: { model.profile.automaticHints },
                    set: { value in
                        MainActor.assumeIsolated {
                            model.setAutomaticHints(value)
                        }
                    }
                )
            )
        }
    }
}

struct DoubleClickAssistPicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    private var selection: Binding<DoubleClickAssistMode> {
        Binding(
            get: { model.profile.doubleClickAssist },
            set: { value in
                MainActor.assumeIsolated {
                    model.setDoubleClickAssist(value)
                }
            }
        )
    }

    var body: some View {
        Picker(model.text("settings.doubleClick"), selection: selection) {
            ForEach(DoubleClickAssistMode.allCases, id: \.self) { mode in
                Text(model.doubleClickAssistTitle(mode)).tag(mode)
            }
        }
        .modifier(SidebarMenuChrome(inSidebar: inSidebar, marker: "sidebar.doubleClick"))
    }
}

struct AutomaticAutoCompletePicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    var body: some View {
        if inSidebar {
            SettingsSwitchRow(
                title: model.text("settings.automaticAutoComplete"),
                help: model.text("settings.automaticAutoCompleteHelp"),
                isOn: model.profile.automaticAutoComplete,
                marker: "sidebar.automaticAutoComplete"
            ) { model.setAutomaticAutoComplete($0) }
        } else {
            Toggle(
                model.text("settings.automaticAutoComplete"),
                isOn: Binding(
                    get: { model.profile.automaticAutoComplete },
                    set: { value in
                        MainActor.assumeIsolated {
                            model.setAutomaticAutoComplete(value)
                        }
                    }
                )
            )
        }
    }
}

/// The name of a setting on the left, and the system I/O switch on the right.
struct SettingsSwitchRow: View {
    var title: String
    var help: String
    var isOn: Bool
    var enabled: Bool = true
    var marker: String
    var set: @MainActor (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .foregroundStyle(Color(nsColor: enabled ? .labelColor : .secondaryLabelColor))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(
                title,
                isOn: Binding(
                    get: { isOn },
                    set: { value in
                        MainActor.assumeIsolated {
                            set(value)
                        }
                    }
                )
            )
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.regular)
            .disabled(!enabled)
            .accessibilityLabel(title)
        }
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .center)
        .padding(.horizontal, 12)
        .help(help)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(marker)
        .background(FrameMarker(name: marker))
    }
}

/// A chooser keeps its native menu picker. In the sidebar it spans the column at the regular size.
/// No glass is drawn behind it: the sidebar is already Liquid Glass, and glass on glass muddies both.
private struct SidebarMenuChrome: ViewModifier {
    var inSidebar: Bool
    var marker: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if inSidebar {
            content
                .pickerStyle(.menu)
                .controlSize(.regular)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FrameMarker(name: marker))
        } else {
            content
        }
    }
}

/// A written table message. Milky and large, centered, so it can be read over the felt and the cards.
enum TableStatusChrome {
    /// A callout is 16 points. The message is larger than that.
    static let fontSize: CGFloat = 22
    /// The previous plate was black at 28% opacity.
    static let fillOpacity: CGFloat = 1
    static let fillRed: CGFloat = 0.98
    static let fillGreen: CGFloat = 0.98
    static let fillBlue: CGFloat = 0.96
    static let textRed: CGFloat = 0.07
    static let textGreen: CGFloat = 0.08
    static let textBlue: CGFloat = 0.10
    static let cornerRadius: CGFloat = 18
    /// Review 25f: a light tint on the regular glass, so the hint plate is less transparent than
    /// the other glass plates and the dark text stays easy to read over the cards and the felt.
    static let plateTint = Color.white.opacity(0.5)
    static let maxTextWidth: CGFloat = 460
    static let alignment: Alignment = .center

    static var fill: Color {
        Color(red: fillRed, green: fillGreen, blue: fillBlue)
    }

    static var foreground: Color {
        Color(red: textRed, green: textGreen, blue: textBlue)
    }
}

struct TableStatusMessage: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: TableStatusChrome.fontSize, weight: .semibold))
            .foregroundStyle(TableStatusChrome.foreground)
            .multilineTextAlignment(.center)
            .lineSpacing(2)
            .lineLimit(4)
            .frame(maxWidth: TableStatusChrome.maxTextWidth)
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            // Review 25c: Liquid Glass plate; the text keeps its dark ink.
            // Review 25d: regular glass without the light tint. Clear glass let the card faces show through and hurt the text.
            .glassEffect(.regular.tint(TableStatusChrome.plateTint), in: RoundedRectangle(cornerRadius: TableStatusChrome.cornerRadius, style: .continuous))
            .environment(\.colorScheme, .light)
            .background(FrameMarker(name: "table.status"))
    }
}

/// A written settings row. The title is the control, so a menu and the sidebar show the same words.
struct SettingsLabel: View {
    var title: String

    var body: some View {
        Text(title)
            .foregroundStyle(Color(nsColor: .labelColor))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WinOverlay: View {
    var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            WinSparkle(animated: TableAccessibilityCopy.animatesVictoryRain(reduceMotion: reduceMotion))
                .allowsHitTesting(false)
            VStack(spacing: 8) {
                Text(model.text("win.title"))
                    .font(.system(size: 36, weight: .semibold, design: .serif))
                    .foregroundStyle(WinCardChrome.titleColor)
                Text(model.winDetail())
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(WinCardChrome.detailColor)
                Button(model.text("toolbar.newDeal")) { model.newDealFromWinCard() }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.capsule)
                    .keyboardShortcut(.defaultAction)
                    .padding(.top, 4)
            }
            .padding(28)
            // Review 25c: Liquid Glass card.
            .glassEffect(.regular.tint(WinCardChrome.fillColor.opacity(0.35)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .environment(\.colorScheme, .light)
        }
    }
}

/// Falling suit rain on victory. With Reduce Motion (`animated == false`) the same suits stay
/// still in a ring, so the celebration remains without continuous movement.
private struct WinSparkle: View {
    var animated: Bool = true
    @State private var start: Date?
    @State private var settled = false
    /// The rain plays at 120 fps for this long, then settles with every suit faded out.
    private static let settleDuration: TimeInterval = 6
    /// Length of the final fade, in seconds.
    private static let fadeDuration: TimeInterval = 1.2

    var body: some View {
        if animated {
            if settled {
                // Settled: nothing is drawn and no timeline runs.
                Color.clear
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 120.0)) { timeline in
                    rain(time: timeline.date.timeIntervalSinceReferenceDate,
                         opacity: fade(at: timeline.date))
                }
                .onAppear { if start == nil { start = Date() } }
                .task {
                    try? await Task.sleep(for: .seconds(Self.settleDuration))
                    settled = true
                }
            }
        } else {
            Canvas { context, size in
                let symbols = ["♠", "♥", "♦", "♣"]
                let radius = min(size.width, size.height) * 0.32
                for index in 0..<12 {
                    let angle = Double(index) / 12 * 2 * Double.pi - Double.pi / 2
                    let point = CGPoint(
                        x: size.width / 2 + CGFloat(cos(angle)) * radius * 1.4,
                        y: size.height / 2 + CGFloat(sin(angle)) * radius
                    )
                    context.draw(
                        Text(symbols[index % symbols.count])
                            .font(.system(size: 22))
                            .foregroundStyle(.white.opacity(0.35)),
                        at: point
                    )
                }
            }
        }
    }

    private func fade(at date: Date) -> Double {
        guard let start else { return 1 }
        let elapsed = date.timeIntervalSince(start)
        let fadeStart = Self.settleDuration - Self.fadeDuration
        guard elapsed > fadeStart else { return 1 }
        return max(0, 1 - (elapsed - fadeStart) / Self.fadeDuration)
    }

    private func rain(time: TimeInterval, opacity: Double = 1) -> some View {
    Canvas { context, size in
            let symbols = ["♠", "♥", "♦", "♣"]
            for index in 0..<16 {
                let phase = time * 0.35 + Double(index) * 0.55
                let x = (sin(phase) * 0.42 + 0.5) * size.width
                let travel = (time * 36 + Double(index) * 48).truncatingRemainder(dividingBy: size.height + 40)
                let y = travel - 20
                let symbol = symbols[index % symbols.count]
                let alpha = 0.28 + 0.25 * abs(sin(phase))
                context.draw(
                    Text(symbol)
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(alpha * opacity)),
                    at: CGPoint(x: x, y: y)
                )
            }
        }
    }
}
