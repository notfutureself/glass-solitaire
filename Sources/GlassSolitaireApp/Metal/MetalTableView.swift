import AppKit
import Metal
import GlassSolitaireEngine
import QuartzCore
import SwiftUI

/// Connects the SwiftUI TableCanvas (which owns layout, pointer anchor, and scene assembly)
/// with the MetalTableNSView sitting behind the ScrollView.
@MainActor
final class MetalTableBridge {
    struct AtlasSource {
        var cardsetID: String
        var cardset: CardsetInfo?
        var classicDeckURL: URL?
        var friscoDeckURL: URL? = nil
        var art: CardArt
        var theme: FeltTheme
    }

    private(set) var scene = MetalTableScene()
    private(set) var atlasSource: AtlasSource?
    private(set) var topSafeAreaInset: CGFloat = 0
    weak var canvasAnchor: TableCanvasAnchor? {
        didSet { requestRedraw() }
    }
    weak var metalView: MetalTableNSView?
    /// Receives the motion engine's sound cues (initial-deal departures and landings).
    var onMotionSoundCues: (([CardMotionSoundCue]) -> Void)?

    func update(scene: MetalTableScene, atlasSource: AtlasSource, topSafeAreaInset: CGFloat) {
        let atlasChanged = self.atlasSource?.cardsetID != atlasSource.cardsetID
            || self.atlasSource?.theme != atlasSource.theme
            || self.atlasSource?.cardset?.id != atlasSource.cardset?.id
        let insetChanged = abs(self.topSafeAreaInset - topSafeAreaInset) > 0.25
        let sceneChanged = self.scene != scene
        self.scene = scene
        self.atlasSource = atlasSource
        self.topSafeAreaInset = topSafeAreaInset
        metalView?.applyFrameRateRange()
        if sceneChanged || atlasChanged || insetChanged {
            metalView?.requestFrame()
        }
    }

    func requestRedraw() {
        metalView?.requestFrame()
    }
}

/// SwiftUI wrapper that puts the Metal felt behind the table, in place of FeltBackground.
/// Falls back to the SwiftUI FeltBackground when Metal or the shaders are unavailable.
struct MetalFeltBackground: View {
    var theme: FeltTheme
    var tile: NSImage?
    var scale: TileScale
    var bridge: MetalTableBridge? = nil

    var body: some View {
        if MetalTableSupport.isAvailable {
            MetalFeltRepresentable(theme: theme, tile: tile, scale: scale, bridge: bridge)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            FeltBackground(theme: theme, tile: tile, scale: scale)
        }
    }
}

@MainActor
enum MetalTableSupport {
    /// Created once. nil when there is no Metal device or the shaders cannot be loaded.
    static let renderer: MetalTableRenderer? = {
        do {
            return try MetalTableRenderer()
        } catch {
            NSLog("GlassSolitaire: Metal table unavailable, using SwiftUI fallback. \(error)")
            return nil
        }
    }()

    static var isAvailable: Bool { renderer != nil }
}

private struct MetalFeltRepresentable: NSViewRepresentable {
    var theme: FeltTheme
    var tile: NSImage?
    var scale: TileScale
    var bridge: MetalTableBridge?

    func makeNSView(context: Context) -> MetalTableNSView {
        let view = MetalTableNSView(frame: .zero)
        view.bridge = bridge
        bridge?.metalView = view
        view.update(theme: theme, tile: tile, scale: scale)
        return view
    }

    func updateNSView(_ view: MetalTableNSView, context: Context) {
        view.bridge = bridge
        bridge?.metalView = view
        view.update(theme: theme, tile: tile, scale: scale)
    }

    static func dismantleNSView(_ view: MetalTableNSView, coordinator: ()) {
        view.stop()
    }
}

/// NSView hosting a CAMetalLayer driven by a CAMetalDisplayLink that pauses when idle,
/// paired with an opaque static CALayer snapshot when the app is inactive or occluded.
///
/// Freezing to a plain CGImage CALayer while inactive/occluded releases the 3K Retina
/// CAMetalLayer IOSurfaces so WindowServer does not continuously re-composite Metal
/// drawables behind translucent apps or during macOS Full Screen Space swipes.
///
/// Resize recipe: sync contentsScale with the window backing scale, sync drawableSize on
/// every size change, and present inside the Core Animation transaction (presentsWithTransaction)
/// while the window is in live resize, Full Screen transition, or sidebar animation, so the
/// Metal frame lands in the same frame as the window edge. Normal drawing is asynchronous.
@MainActor
final class MetalTableNSView: NSView, @preconcurrency CAMetalDisplayLinkDelegate {
    weak var bridge: MetalTableBridge?
    private(set) var metalLayer: CAMetalLayer?
    private(set) var snapshotLayer: CALayer?
    private var displayLink: CAMetalDisplayLink?
    private(set) var scheduler = MetalFrameScheduler()
    private var theme: FeltTheme = .itanhaem
    private var tile: NSImage?
    private var tileScale: TileScale = .tile
    private var transactionUntil: CFTimeInterval = 0
    private var observers: [NSObjectProtocol] = []
    private var lastBoundsSize: CGSize = .zero
    /// True when something asked for a frame that has not been presented yet.
    private var redrawPending = false
    /// True after at least one frame reached the layer.
    private var hasPresentedFrame = false
    /// Set when the app resigns active and the link was paused because nothing was moving.
    private var pausedForInactiveApp = false
    /// True while the CAMetalLayer is detached/shrunk and replaced by the static CGImage snapshot.
    private(set) var isFrozen = false
    /// Set if the app resigned active mid-animation so we freeze as soon as motion settles.
    private var freezeWhenMotionSettles = false
    /// True between willEnter/ExitFullScreen and didEnter/ExitFullScreen.
    private var inFullScreenTransition = false
    /// Frames drawn through the display link or synchronously. Tests read this.
    private(set) var renderedFrames = 0
    /// Phase 3 motion: springs, drag tilt, stack lag, 3D flips, and the victory cascade.
    let motion = CardMotionEngine()

    private static let disabledLayerActions: [String: CAAction] = [
        "bounds": NSNull(),
        "position": NSNull(),
        "frame": NSNull(),
        "hidden": NSNull(),
        "contents": NSNull(),
        "sublayers": NSNull(),
        "onOrderIn": NSNull(),
        "onOrderOut": NSNull(),
    ]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize
        layerContentsPlacement = .topLeft
    }

    override var isFlipped: Bool { true }

    private func makeMetalLayer() -> CAMetalLayer {
        let metal = CAMetalLayer()
        if let renderer = MetalTableSupport.renderer {
            metal.device = renderer.device
        }
        metal.pixelFormat = MetalTableRenderer.pixelFormat
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.framebufferOnly = true
        metal.isOpaque = true
        metal.maximumDrawableCount = 3
        metal.presentsWithTransaction = false
        metal.actions = Self.disabledLayerActions
        metal.frame = bounds
        return metal
    }

    override func makeBackingLayer() -> CALayer {
        let root = CALayer()
        root.isOpaque = true
        root.masksToBounds = true
        root.actions = Self.disabledLayerActions

        let metal = makeMetalLayer()

        let snapshot = CALayer()
        snapshot.isOpaque = true
        snapshot.contentsGravity = .resize
        snapshot.isHidden = true
        snapshot.actions = Self.disabledLayerActions
        snapshot.frame = bounds

        root.addSublayer(metal)
        root.addSublayer(snapshot)
        metalLayer = metal
        snapshotLayer = snapshot
        return root
    }

    /// The Metal surface never takes clicks; TablePointerRouter and SwiftUI above it handle input.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Only invoked during AppKit software snapshots (e.g. NSView.cacheDisplay in tests).
    /// Renders the real Metal pipeline offscreen into the snapshot context so snapshot tests
    /// verify the exact Metal pixels. Never called during live CAMetalDisplayLink presentation.
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current, !ctx.isDrawingToScreen else { return }
        guard let (image, _) = captureSnapshotImage(opaque: false) else { return }
        let cg = ctx.cgContext
        cg.saveGState()
        cg.translateBy(x: 0, y: bounds.height)
        cg.scaleBy(x: 1, y: -1)
        cg.draw(image, in: bounds)
        cg.restoreGState()
    }

    override func layout() {
        super.layout()
        syncSublayerFrames()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeObservers()
        guard let window else {
            // Detached from any window: drop the link instead of leaving it on the main run loop.
            // startDisplayLinkIfNeeded() recreates it if the view joins a window again.
            displayLink?.invalidate()
            displayLink = nil
            snapshotLayer?.contents = nil
            snapshotLayer?.isHidden = true
            isFrozen = false
            freezeWhenMotionSettles = false
            inFullScreenTransition = false
            motion.reset()
            return
        }
        syncScale()
        syncSublayerFrames()
        startDisplayLinkIfNeeded()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.didChangeBackingPropertiesNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.syncScale()
                if self.isFrozen {
                    self.redrawPending = true
                } else {
                    self.updateDrawableSize(transactional: true)
                    self.requestFrame()
                }
            }
        })
        observers.append(center.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.syncScale()
                if self.isFrozen {
                    self.redrawPending = true
                } else {
                    self.updateDrawableSize(transactional: true)
                    self.requestFrame()
                }
            }
        })
        observers.append(center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.window?.occlusionState.contains(.visible) == true {
                    DiagnosticsService.shared.recordWindowEvent("window visible")
                    if self.isFrozen {
                        if NSApp.isActive {
                            self.thawMetalSurface()
                        }
                    } else {
                        self.redrawIfSurfaceNeedsIt()
                    }
                } else {
                    DiagnosticsService.shared.recordWindowEvent("window occluded")
                    self.freezeMetalSurface()
                }
            }
        })
        observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.freezeMetalSurface()
            }
        })
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.freezeWhenMotionSettles = false
                if self.isFrozen {
                    self.thawMetalSurface()
                } else {
                    self.resumeDisplayLinkAfterBecomingActive()
                }
            }
        })
        observers.append(center.addObserver(forName: NSWindow.willEnterFullScreenNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.beginFullScreenTransition()
            }
        })
        observers.append(center.addObserver(forName: NSWindow.didEnterFullScreenNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                DiagnosticsService.shared.recordWindowEvent("entered native full screen")
                self?.endFullScreenTransition()
            }
        })
        observers.append(center.addObserver(forName: NSWindow.willExitFullScreenNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.beginFullScreenTransition()
            }
        })
        observers.append(center.addObserver(forName: NSWindow.didExitFullScreenNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                DiagnosticsService.shared.recordWindowEvent("exited native full screen")
                self?.endFullScreenTransition()
            }
        })
        updateDrawableSize(transactional: false)
        requestFrame()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        syncScale()
        if isFrozen {
            redrawPending = true
        } else {
            updateDrawableSize(transactional: true)
            requestFrame()
        }
    }

    override func viewWillStartLiveResize() {
        super.viewWillStartLiveResize()
        transactionUntil = .infinity
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        transactionUntil = 0
        metalLayer?.presentsWithTransaction = false
        if !isFrozen {
            requestFrame()
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size
        super.setFrameSize(newSize)
        if changed {
            syncSublayerFrames()
            scheduleResizeDraw()
        }
    }

    private var resizeDrawScheduled = false

    private func scheduleResizeDraw() {
        guard !resizeDrawScheduled else { return }
        resizeDrawScheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.resizeDrawScheduled = false
                self.noteSizeChange()
            }
        }
    }

    private func noteSizeChange() {
        lastBoundsSize = bounds.size
        syncSublayerFrames()
        if isFrozen {
            redrawPending = true
            return
        }
        if !inLiveResize && !inFullScreenTransition {
            transactionUntil = max(transactionUntil, CACurrentMediaTime() + 0.4)
        }
        let transactional = inLiveResize || inFullScreenTransition || CACurrentMediaTime() < transactionUntil
        if updateDrawableSize(transactional: transactional) == false, transactional {
            renderSynchronously(transactional: true)
        }
    }

    private func beginFullScreenTransition() {
        inFullScreenTransition = true
        transactionUntil = .infinity
        if isFrozen {
            thawMetalSurface()
        }
    }

    private func endFullScreenTransition() {
        inFullScreenTransition = false
        transactionUntil = 0
        metalLayer?.presentsWithTransaction = false
        syncScale()
        syncSublayerFrames()
        if !isFrozen {
            updateDrawableSize(transactional: true)
            requestFrame()
        }
    }

    func update(theme: FeltTheme, tile: NSImage?, scale: TileScale) {
        let changed = theme != self.theme || tile !== self.tile || scale != tileScale
        self.theme = theme
        self.tile = tile
        self.tileScale = scale
        if changed {
            requestFrame()
        }
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        snapshotLayer?.contents = nil
        removeObservers()
    }

    private func removeObservers() {
        for o in observers { NotificationCenter.default.removeObserver(o) }
        observers.removeAll()
    }

    private func syncSublayerFrames() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metalLayer?.frame = bounds
        snapshotLayer?.frame = bounds
        CATransaction.commit()
    }

    /// Frame pacing is split by rendering mode. With Ray Tracing the full, uniform RT frame
    /// costs more GPU time than a 60 fps budget allows at large Retina sizes, so RT runs at a
    /// locked 30 fps. Without Ray Tracing the table runs at a locked 60 fps. Locking minimum,
    /// maximum and preferred to the same value avoids switching between rates.
    /// The springs integrate real presentation timestamps, so motion looks the same at either rate.
    static let rayTracingFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30)
    static let classicFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
    static let frameRateRange = classicFrameRateRange

    static func frameRateRange(rayTracing: Bool) -> CAFrameRateRange {
        rayTracing ? rayTracingFrameRateRange : classicFrameRateRange
    }

    /// Applies the pacing for the current scene's Ray Tracing setting. Idle pausing is unchanged.
    func applyFrameRateRange() {
        guard let displayLink else { return }
        let rayTracing = (bridge?.scene.glassAppearance.rayTracing ?? false) && (MetalTableSupport.renderer?.supportsRayTracing ?? false)
        let range = Self.frameRateRange(rayTracing: rayTracing)
        let current = displayLink.preferredFrameRateRange
        if current.minimum != range.minimum || current.maximum != range.maximum || current.preferred != range.preferred {
            displayLink.preferredFrameRateRange = range
        }
    }
    private func startDisplayLinkIfNeeded() {
        guard !isFrozen, displayLink == nil, let metalLayer, MetalTableSupport.renderer != nil else { return }
        let link = CAMetalDisplayLink(metalLayer: metalLayer)
        link.delegate = self
        link.preferredFrameRateRange = Self.frameRateRange
        link.preferredFrameLatency = 2
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        displayLink = link
        applyFrameRateRange()
    }

    private func syncScale() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        if layer?.contentsScale != scale {
            layer?.contentsScale = scale
        }
        if metalLayer?.contentsScale != scale {
            metalLayer?.contentsScale = scale
        }
        if snapshotLayer?.contentsScale != scale {
            snapshotLayer?.contentsScale = scale
        }
    }

    /// Returns true when the drawable size changed.
    @discardableResult
    private func updateDrawableSize(transactional: Bool) -> Bool {
        guard !isFrozen, let metalLayer else { return false }
        let scale = max(metalLayer.contentsScale, 1)
        let size = CGSize(width: max(1, (bounds.width * scale).rounded()), height: max(1, (bounds.height * scale).rounded()))
        guard metalLayer.drawableSize != size else { return false }
        metalLayer.drawableSize = size
        renderSynchronously(transactional: transactional)
        return true
    }

    /// Captures a crisp 1:1 sRGB CGImage of the current Metal table state.
    private func captureSnapshotImage(opaque: Bool) -> (CGImage, CGFloat)? {
        guard let renderer = MetalTableSupport.renderer, bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = max(window?.backingScaleFactor ?? metalLayer?.contentsScale ?? 2, 1)
        let pixelW = max(1, Int((bounds.width * scale).rounded()))
        let pixelH = max(1, Int((bounds.height * scale).rounded()))
        let tileTex = renderer.texture(for: tile)
        let uniforms = FeltUniforms.make(
            theme: theme,
            tile: tile,
            tileTexture: tileTex,
            scale: tileScale,
            viewportPoints: bounds.size,
            pixelsPerPoint: scale
        )
        let (canvasOrigin, clipPixels) = resolvedCanvasGeometry(scale: scale, pixelWidth: pixelW, pixelHeight: pixelH)
        let atlas = resolveCardAtlas(renderer: renderer, scale: scale)
        let scene = bridge?.scene ?? MetalTableScene()
        let cards = motion.step(scene: scene, at: CACurrentMediaTime())
        let slots = motion.activeSlots(for: scene)
        let slotGlyphs = motion.activeSlotGlyphs(for: scene)
        let badges = motion.activePileBadges(for: scene)

        inFlightSemaphore.wait()
        defer { inFlightSemaphore.signal() }
        guard let image = renderer.renderCGImage(
            uniforms: uniforms,
            tile: tileTex,
            slots: slots,
            slotGlyphs: slotGlyphs,
            cards: cards,
            pileBadges: badges,
            cardAtlas: atlas,
            canvasOrigin: canvasOrigin,
            contentClipPixels: clipPixels,
            pixelWidth: pixelW,
            pixelHeight: pixelH,
            glass: scene.glassAppearance,
            opaque: opaque
        ) else { return nil }
        return (image, scale)
    }

    /// Freezes the Metal table into a plain opaque CALayer snapshot and releases the
    /// CAMetalLayer's 3K IOSurface drawables and CAMetalDisplayLink while inactive or occluded.
    func freezeMetalSurface() {
        guard !isFrozen, !inFullScreenTransition else { return }
        guard !motion.hasActiveMotion else {
            freezeWhenMotionSettles = true
            return
        }
        guard let metalLayer, let snapshotLayer,
              window != nil,
              bounds.width > 0, bounds.height > 0,
              hasPresentedFrame else {
            pauseDisplayLinkIfIdleInBackground()
            return
        }
        guard let (image, scale) = captureSnapshotImage(opaque: true) else {
            pauseDisplayLinkIfIdleInBackground()
            return
        }

        displayLink?.invalidate()
        displayLink = nil

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        snapshotLayer.frame = bounds
        snapshotLayer.contentsScale = scale
        snapshotLayer.contents = image
        snapshotLayer.isHidden = false
        metalLayer.isHidden = true
        metalLayer.removeFromSuperlayer()
        CATransaction.commit()

        // Release the CAMetalLayer completely (never set metalLayer.contents = nil, which breaks
        // CAMetalLayer's internal CAImageQueue if reused). ARC deallocates its 3K IOSurfaces.
        self.metalLayer = nil
        isFrozen = true
        if FrameTelemetry.shared.isCollecting {
            FrameTelemetry.shared.setSurfaceFrozen(true)
        }
        pausedForInactiveApp = true
        freezeWhenMotionSettles = false
        DiagnosticsService.shared.flushMetalSummary()
        DiagnosticsService.shared.recordWindowEvent("metal surface frozen")
    }

    /// Creates a fresh live CAMetalLayer behind the static snapshot, renders one synchronous
    /// transactional frame, and hides the snapshot in the same CA transaction for zero flash.
    func thawMetalSurface() {
        guard isFrozen, let snapshotLayer, let root = self.layer, window != nil else { return }
        let scale = max(window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2, 1)
        let targetSize = CGSize(
            width: max(1, (bounds.width * scale).rounded()),
            height: max(1, (bounds.height * scale).rounded())
        )

        let metal = makeMetalLayer()
        metal.contentsScale = scale
        metal.drawableSize = targetSize
        self.metalLayer = metal

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.insertSublayer(metal, below: snapshotLayer)
        if let drawable = metal.nextDrawable() {
            draw(drawable: drawable, transactional: true)
        }
        snapshotLayer.isHidden = true
        snapshotLayer.contents = nil
        CATransaction.commit()

        metal.presentsWithTransaction = false
        isFrozen = false
        if FrameTelemetry.shared.isCollecting {
            FrameTelemetry.shared.setSurfaceFrozen(false)
        }
        pausedForInactiveApp = false
        freezeWhenMotionSettles = false
        DiagnosticsService.shared.recordWindowEvent("metal surface thawed")

        startDisplayLinkIfNeeded()
        displayLink?.isPaused = !(redrawPending || motion.hasActiveMotion || !scheduler.isPaused)
    }

    /// Ask for a frame. Wakes the paused display link when active; stays frozen if inactive/occluded.
    func requestFrame() {
        redrawPending = true
        scheduler.requestFrame()
        guard window != nil else { return }
        if isFrozen {
            if NSApp.isActive && window?.occlusionState.contains(.visible) == true {
                thawMetalSurface()
            }
            return
        }
        startDisplayLinkIfNeeded()
        pausedForInactiveApp = false
        displayLink?.isPaused = scheduler.isPaused
    }

    /// Becoming visible again only redraws when a frame is still owed, or when the layer
    /// has no presented content to show. An unchanged surface stays as it was.
    private func redrawIfSurfaceNeedsIt() {
        let surfaceMissing = metalLayer == nil
        guard redrawPending || !hasPresentedFrame || surfaceMissing || motion.hasActiveMotion else { return }
        requestFrame()
    }

    /// In the background, stop the display link when the table is idle. Motion that is
    /// still running keeps its link so the animation can finish.
    private func pauseDisplayLinkIfIdleInBackground() {
        guard !motion.hasActiveMotion else { return }
        displayLink?.isPaused = true
        pausedForInactiveApp = true
    }

    private func resumeDisplayLinkAfterBecomingActive() {
        guard pausedForInactiveApp else { return }
        pausedForInactiveApp = false
        guard window != nil else { return }
        if redrawPending || !scheduler.isPaused || motion.hasActiveMotion {
            startDisplayLinkIfNeeded()
            displayLink?.isPaused = false
        }
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        guard !isFrozen, scheduler.shouldDraw() else {
            link.isPaused = true
            return
        }
        let transactional = inLiveResize || inFullScreenTransition || CACurrentMediaTime() < transactionUntil
        draw(drawable: update.drawable, transactional: transactional, presentationTime: update.targetPresentationTimestamp)
        // Keep the link running while springs, flips, drags, or the cascade are active;
        // otherwise pause it (0% GPU at rest).
        scheduler.setContinuous(motion.hasActiveMotion)
        scheduler.didDraw()
        if scheduler.isPaused {
            link.isPaused = true
        }
        if !transactional, transactionUntil != .infinity, transactionUntil != 0, CACurrentMediaTime() >= transactionUntil {
            transactionUntil = 0
        }
        if freezeWhenMotionSettles && !motion.hasActiveMotion && !NSApp.isActive {
            freezeMetalSurface()
        }
    }

    private func renderSynchronously(transactional: Bool) {
        guard !isFrozen, let metalLayer, window != nil else { return }
        let hadLink = displayLink != nil
        if hadLink {
            displayLink?.invalidate()
            displayLink = nil
        }
        if let drawable = metalLayer.nextDrawable() {
            draw(drawable: drawable, transactional: transactional)
        }
        if hadLink {
            startDisplayLinkIfNeeded()
            displayLink?.isPaused = scheduler.isPaused
        }
    }

    private func resolvedCanvasGeometry(scale: CGFloat, pixelWidth: Int, pixelHeight: Int) -> (SIMD2<Float>, MTLScissorRect?) {
        var origin = SIMD2<Float>(0, Float(bridge?.topSafeAreaInset ?? 0))
        var clipPixels: MTLScissorRect? = nil

        if let anchor = bridge?.canvasAnchor, anchor.window != nil, anchor.window === window {
            let pt = anchor.convert(NSPoint.zero, to: self)
            origin = SIMD2(Float(pt.x), Float(pt.y))
            if let clipView = anchor.enclosingScrollView?.contentView {
                let rectInSelf = convert(clipView.bounds, from: clipView).intersection(bounds)
                if rectInSelf.width > 1, rectInSelf.height > 1 {
                    let x = Int((rectInSelf.minX * scale).rounded(.down))
                    let y = Int((rectInSelf.minY * scale).rounded(.down))
                    let maxX = Int((rectInSelf.maxX * scale).rounded(.up))
                    let maxY = Int((rectInSelf.maxY * scale).rounded(.up))
                    clipPixels = MTLScissorRect(
                        x: max(0, x),
                        y: max(0, y),
                        width: max(1, min(pixelWidth, maxX) - max(0, x)),
                        height: max(1, min(pixelHeight, maxY) - max(0, y))
                    )
                }
            }
        } else if let topInset = bridge?.topSafeAreaInset, topInset > 0.5 {
            let y = min(pixelHeight - 1, max(0, Int((topInset * scale).rounded(.down))))
            clipPixels = MTLScissorRect(x: 0, y: y, width: pixelWidth, height: max(1, pixelHeight - y))
        }
        return (origin, clipPixels)
    }

    private func resolveCardAtlas(renderer: MetalTableRenderer, scale: CGFloat) -> CardTextureAtlas? {
        guard let src = bridge?.atlasSource else { return nil }
        return renderer.cardAtlas(
            cardsetID: src.cardsetID,
            cardset: src.cardset,
            classicDeckURL: src.classicDeckURL,
            friscoDeckURL: src.friscoDeckURL,
            art: src.art,
            theme: src.theme,
            backingScale: scale
        )
    }

    /// Paces CPU encoding against the 3-slot ring buffers (TLAS, instance/info, card instances)
    /// and maximumDrawableCount = 3, so the CPU can never lap the GPU and rewrite a buffer that
    /// an in-flight frame still reads (Apple: "Synchronizing CPU and GPU work").
    private let inFlightSemaphore = DispatchSemaphore(value: 3)

    private func draw(drawable: CAMetalDrawable, transactional: Bool, presentationTime: CFTimeInterval = CACurrentMediaTime()) {
        guard let renderer = MetalTableSupport.renderer, let metalLayer else { return }
        let recordDiagnostics = DiagnosticsService.shared.isEnabled
        let collectHUD = FrameTelemetry.shared.isCollecting
        let frameEncodeStart = recordDiagnostics ? CACurrentMediaTime() : 0
        inFlightSemaphore.wait()
        if metalLayer.presentsWithTransaction != transactional {
            metalLayer.presentsWithTransaction = transactional
        }
        guard let commandBuffer = renderer.commandQueue.makeCommandBuffer() else {
            inFlightSemaphore.signal()
            return
        }
        let semaphore = inFlightSemaphore
        commandBuffer.addCompletedHandler { _ in semaphore.signal() }
        let scale = max(metalLayer.contentsScale, 1)
        let viewportPoints = CGSize(
            width: CGFloat(drawable.texture.width) / scale,
            height: CGFloat(drawable.texture.height) / scale
        )
        let tileTexture = renderer.texture(for: tile)
        let uniforms = FeltUniforms.make(
            theme: theme,
            tile: tile,
            tileTexture: tileTexture,
            scale: tileScale,
            viewportPoints: viewportPoints,
            pixelsPerPoint: scale
        )
        let (canvasOrigin, clipPixels) = resolvedCanvasGeometry(
            scale: scale,
            pixelWidth: drawable.texture.width,
            pixelHeight: drawable.texture.height
        )
        let atlas = resolveCardAtlas(renderer: renderer, scale: scale)
        let scene = bridge?.scene ?? MetalTableScene()
        let cards = motion.step(scene: scene, at: presentationTime)
        let cues = motion.drainSoundCues()
        if !cues.isEmpty {
            bridge?.onMotionSoundCues?(cues)
        }
        renderer.encode(
            into: drawable.texture,
            commandBuffer: commandBuffer,
            uniforms: uniforms,
            tile: tileTexture,
            slots: motion.activeSlots(for: scene),
            slotGlyphs: motion.activeSlotGlyphs(for: scene),
            cards: cards,
            pileBadges: motion.activePileBadges(for: scene),
            cardAtlas: atlas,
            viewportPoints: viewportPoints,
            canvasOrigin: canvasOrigin,
            contentClipPixels: clipPixels,
            glass: scene.glassAppearance
        )
        if recordDiagnostics {
            let cpuEncodeMs = max(0, (CACurrentMediaTime() - frameEncodeStart) * 1000.0)
            let rayTracingActive = scene.glassAppearance.rayTracing && renderer.supportsRayTracing
            let drawableWidth = drawable.texture.width
            let drawableHeight = drawable.texture.height
            commandBuffer.addCompletedHandler { buffer in
                let gpuMs: Double
                if buffer.gpuEndTime > buffer.gpuStartTime {
                    gpuMs = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000.0
                } else {
                    gpuMs = 0
                }
                DiagnosticsService.shared.recordMetalFrame(
                    gpuMs: gpuMs,
                    cpuEncodeMs: cpuEncodeMs,
                    rayTracing: rayTracingActive,
                    drawableWidth: drawableWidth,
                    drawableHeight: drawableHeight
                )
            }
        }
        if collectHUD {
            // Real GPU time for this frame, read once the GPU finishes it.
            let rayTracingActive = renderer.lastFrameUsedRayTracing
            commandBuffer.addCompletedHandler { buffer in
                guard buffer.gpuEndTime > buffer.gpuStartTime else { return }
                FrameTelemetry.shared.recordGPU(
                    milliseconds: (buffer.gpuEndTime - buffer.gpuStartTime) * 1000.0,
                    rayTracing: rayTracingActive
                )
            }
            // Real presentation time on the display. 0 means the frame was not presented.
            drawable.addPresentedHandler { presented in
                FrameTelemetry.shared.recordPresented(presented.presentedTime)
            }
        }
        if transactional {
            commandBuffer.commit()
            commandBuffer.waitUntilScheduled()
            drawable.present()
        } else {
            commandBuffer.present(drawable)
            commandBuffer.commit()
        }
        renderedFrames += 1
        hasPresentedFrame = true
        // A request that arrived while this frame was being drawn is still owed.
        redrawPending = scheduler.needsFrame
    }
}
