import AppKit
import Foundation
import Metal
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// Headless coverage added by the v1.1.1 regression-coverage audit:
/// RT stationary-board cache invalidation, stock/waste luminance through real Klondike scenes
/// (including undo and the Draw 3 waste fan), ink edge anti-aliasing across collections and
/// Frisco variations, and the fullscreen chrome policy applied to a real window that is never ordered front.
@MainActor
@Suite("Glass Solitaire v1.1.1 Coverage Audit (headless)")
struct V111CoverageAuditTests {
    static let friscoDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources/FriscoDeck")

    static func atlas(_ renderer: MetalTableRenderer, _ id: String = AppearanceID.friscoClassic, theme: FeltTheme) throws -> CardTextureAtlas {
        try #require(renderer.cardAtlas(cardsetID: id, cardset: nil, classicDeckURL: nil, friscoDeckURL: friscoDir, art: CardArt(), theme: theme, backingScale: 2))
    }

    static func lum(_ b: [UInt8], _ w: Int, _ h: Int, _ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> Double {
        var sum = 0.0, n = 0
        for y in max(0, y0)..<min(h, y1) {
            for x in max(0, x0)..<min(w, x1) {
                let i = (y * w + x) * 4
                sum += 0.2126 * Double(b[i + 2]) / 255 + 0.7152 * Double(b[i + 1]) / 255 + 0.0722 * Double(b[i]) / 255
                n += 1
            }
        }
        return n > 0 ? sum / Double(n) : 0
    }

    static func meanAbsDiff(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return .infinity }
        var s = 0.0
        var n = 0
        for i in 0..<a.count where i % 4 != 3 {
            s += abs(Double(a[i]) - Double(b[i]))
            n += 1
        }
        return n > 0 ? s / Double(n) : 0
    }

    // MARK: - RT stationary cache invalidation

    struct Board {
        var slots: [SlotInstance] = []
        var cards: [CardInstance] = []
    }

    static func board(stationaryShift: Float = 0) -> Board {
        var b = Board()
        let w: Float = 92, h: Float = 132, gap: Float = 18
        for c in 0..<6 {
            let x = 80 + Float(c) * (w + gap)
            b.slots.append(SlotInstance(center: SIMD2(x, 90), size: SIMD2(w, h), cornerRadius: 10))
            for row in 0..<(c % 3 + 1) {
                let y = 250 + Float(row) * 28
                let slice = UInt32((c * 5 + row) % 52)
                b.cards.append(CardInstance(center: SIMD2(x + (c == 3 ? stationaryShift : 0), y), size: SIMD2(w, h), cornerRadius: 10, sliceIndex: slice, cardScale: w / 86, flags: 0, cardID: Int32(c * 10 + row + 1), faceSlice: slice))
            }
        }
        return b
    }

    static func withDrag(_ b: Board, offset: Float) -> [CardInstance] {
        var cards = b.cards
        cards.append(CardInstance(center: SIMD2(420 + offset, 420), size: SIMD2(92, 132), elevation: 1, cornerRadius: 10, sliceIndex: 30, cardScale: 92 / 86, flags: CardInstance.flagMoving | CardInstance.flagHeld, cardID: 900, faceSlice: 30))
        return cards
    }

    /// Since the v1.1.1 RT pacing change the stationary board cache is bypassed while Ray Tracing is on
    /// (moving cards change the RT lighting), so every RT frame is a miss. The theme check still proves
    /// a theme change renders the new table.
    @Test func rayTracingStationaryCacheInvalidatesOnThemeResizeStationaryMoveAndRTToggle() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let renderer = try MetalTableRenderer(device: device)
        guard renderer.supportsRayTracing else { return }

        let pw = 1600, ph = 1000
        let pts = CGSize(width: 800, height: 500)
        func uniforms(_ theme: FeltTheme, _ size: CGSize) -> FeltUniforms {
            FeltUniforms.make(theme: theme, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: size, pixelsPerPoint: 2)
        }
        let rt = GlassAppearance(glow: .goldenGate, rayTracing: true)
        let noRT = GlassAppearance(glow: .goldenGate, rayTracing: false)
        var log: [String] = []

        func render(_ label: String, theme: FeltTheme, size: (Int, Int), points: CGSize, shift: Float = 0, drag: Float, glass: GlassAppearance, atlas: CardTextureAtlas) throws -> (hit: Bool, bytes: [UInt8]) {
            let b = Self.board(stationaryShift: shift)
            let before = renderer.stationaryCacheHits
            let res = try #require(renderer.renderOffscreenTimed(uniforms: uniforms(theme, points), tile: nil, slots: b.slots, cards: Self.withDrag(b, offset: drag), cardAtlas: atlas, pixelWidth: size.0, pixelHeight: size.1, glass: glass, readPixels: true))
            let hit = renderer.stationaryCacheHits > before
            log.append(String(format: "@%.3f", CACurrentMediaTime()))
            log.append("\(label):\(hit ? "hit" : "miss")")
            return (hit, res.bytes)
        }

        let atlasA = try Self.atlas(renderer, theme: .itanhaem)
        _ = try render("populate", theme: .itanhaem, size: (pw, ph), points: pts, drag: 0, glass: rt, atlas: atlasA)
        let steady = try render("steady", theme: .itanhaem, size: (pw, ph), points: pts, drag: 12, glass: rt, atlas: atlasA)
        #expect(!steady.hit, "RT renders the full scene every frame, so the stationary cache does not hit")

        let atlasB = try Self.atlas(renderer, theme: .obsidian)
        let themed = try render("theme", theme: .obsidian, size: (pw, ph), points: pts, drag: 24, glass: rt, atlas: atlasB)
        #expect(!themed.hit, "RT cache must miss after a table theme change")

        let steadyB = try render("steadyObsidian", theme: .obsidian, size: (pw, ph), points: pts, drag: 30, glass: rt, atlas: atlasB)
        #expect(!steadyB.hit)

        let pts2 = CGSize(width: 700, height: 450)
        let resized = try render("resize", theme: .obsidian, size: (1400, 900), points: pts2, drag: 36, glass: rt, atlas: atlasB)
        #expect(!resized.hit, "RT cache must miss after a viewport resize")
        let steadyR = try render("steadyResized", theme: .obsidian, size: (1400, 900), points: pts2, drag: 40, glass: rt, atlas: atlasB)
        #expect(!steadyR.hit)

        let moved = try render("stationaryMoved", theme: .obsidian, size: (1400, 900), points: pts2, shift: 14, drag: 44, glass: rt, atlas: atlasB)
        #expect(!moved.hit, "RT cache must miss after a stationary card moves")
        let steadyM = try render("steadyMoved", theme: .obsidian, size: (1400, 900), points: pts2, shift: 14, drag: 48, glass: rt, atlas: atlasB)
        #expect(!steadyM.hit)

        let off = try render("rtOff", theme: .obsidian, size: (1400, 900), points: pts2, shift: 14, drag: 52, glass: noRT, atlas: atlasB)
        #expect(!off.hit, "Turning RT off must not reuse the RT stationary board")
        let off2 = try render("rtOff2", theme: .obsidian, size: (1400, 900), points: pts2, shift: 14, drag: 56, glass: noRT, atlas: atlasB)
        #expect(!off2.hit, "Metallic table without RT must bypass the stationary cache")
        let on = try render("rtOn", theme: .obsidian, size: (1400, 900), points: pts2, shift: 14, drag: 60, glass: rt, atlas: atlasB)
        #expect(!on.hit, "Turning RT back on must rebuild the stationary board")
        let on2 = try render("rtOn2", theme: .obsidian, size: (1400, 900), points: pts2, shift: 14, drag: 64, glass: rt, atlas: atlasB)
        #expect(!on2.hit, "RT still bypasses the stationary cache after being turned back on")
        let freshRenderer = try MetalTableRenderer(device: device)
        let freshAtlas = try Self.atlas(freshRenderer, theme: .obsidian)
        let b = Self.board()
        let fresh = try #require(freshRenderer.renderOffscreen(uniforms: uniforms(.obsidian, pts), tile: nil, slots: b.slots, cards: Self.withDrag(b, offset: 24), cardAtlas: freshAtlas, pixelWidth: pw, pixelHeight: ph, glass: rt))
        let themeDiff = Self.meanAbsDiff(themed.bytes, fresh)
        #expect(themeDiff < 1.0, "Frame after theme change differs from a fresh render of the new theme (mean abs diff \(themeDiff))")
        let oldThemeDiff = Self.meanAbsDiff(steady.bytes, fresh)
        #expect(oldThemeDiff > 2.0, "Theme change should visibly change the board (diff \(oldThemeDiff))")

        print("CACHE_AUDIT " + log.joined(separator: " ") + String(format: " themeDiff=%.3f oldThemeDiff=%.3f", themeDiff, oldThemeDiff))
    }

    // MARK: - Stock / waste luminance through real scenes

    static func model(_ id: String) throws -> (AppModel, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-audit-flash-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let m = AppModel(storeDirectory: dir)
        m.cancelSolverSearch()
        m.selectCardset(AppearanceID.friscoClassic)
        m.setFriscoRayTracing(true)
        m.installGame(try #require(GameCatalog.make(id: id, dealNumber: 1)))
        m.updateTableArea(CGSize(width: 1200, height: 820))
        m.clearFlight()
        return (m, dir)
    }

    @MainActor
    final class FlashSampler {
        let renderer: MetalTableRenderer
        let atlas: CardTextureAtlas
        let engine = CardMotionEngine()
        let model: AppModel
        let area = CGSize(width: 1200, height: 820)
        let pw = 2400, ph = 1640
        var t: CFTimeInterval = 1
        let stockRect: CGRect
        let wasteRect: CGRect
        let uniforms: FeltUniforms

        init(model: AppModel) throws {
            self.model = model
            let device = try #require(MTLCreateSystemDefaultDevice())
            renderer = try MetalTableRenderer(device: device)
            atlas = try V111CoverageAuditTests.atlas(renderer, theme: model.theme)
            engine.setReduceMotionForTesting(false)
            let geo = model.layout(in: area)
            let talon = model.game.layout.talon.first ?? -1
            let waste = model.game.layout.waste.first ?? -1
            stockRect = try #require(geo.slots.first { $0.pile == talon }).rect
            let wasteCards = geo.cards.filter { $0.pile == waste }
            let slot = try #require(geo.slots.first { $0.pile == waste }).rect
            wasteRect = wasteCards.map(\.rect).reduce(slot) { $0.union($1) }
            uniforms = FeltUniforms.make(theme: model.theme, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: area, pixelsPerPoint: 2)
            _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
        }

        func frame() throws -> (stock: Double, waste: Double) {
            let scene = TableCanvas.buildMetalScene(model: model, area: area)
            let out = engine.step(scene: scene, at: t)
            let bytes = try #require(renderer.renderOffscreen(uniforms: uniforms, tile: nil, slots: scene.slots, slotGlyphs: scene.slotGlyphs, cards: out, pileBadges: scene.pileBadges, cardAtlas: atlas, pixelWidth: pw, pixelHeight: ph, glass: scene.glassAppearance))
            func px(_ r: CGRect) -> Double {
                V111CoverageAuditTests.lum(bytes, pw, ph, Int(r.minX * 2) + 12, Int(r.minY * 2) + 12, Int(r.maxX * 2) - 12, Int(r.maxY * 2) - 12)
            }
            return (px(stockRect), px(wasteRect))
        }

        func run(_ frames: Int, baseline: (stock: Double, waste: Double)) throws -> (stock: Double, waste: Double, trace: [String], transientStock: Double, transientWaste: Double, changed: Bool) {
            var ms = 0.0, mw = 0.0
            var trace: [String] = []
            var stocks: [Double] = [], wastes: [Double] = []
            for _ in 0..<frames {
                t += 1.0 / 60.0
                let f = try frame()
                ms = max(ms, f.stock - baseline.stock)
                mw = max(mw, f.waste - baseline.waste)
                stocks.append(f.stock); wastes.append(f.waste)
                trace.append(String(format: "%.3f/%.3f", f.stock, f.waste))
            }
            func transient(_ v: [Double]) -> Double {
                var m = 0.0
                for i in 1..<(v.count - 1) { m = max(m, v[i] - max(v[i - 1], v[i + 1])) }
                if v.count > 1 { m = max(m, v[0] - v[1]) }
                return m
            }
            trace.append(String(format: "transient stock %.4f waste %.4f", transient(stocks), transient(wastes)))
            trace.append("ALL " + stocks.indices.map { String(format: "%.3f/%.3f", stocks[$0], wastes[$0]) }.joined(separator: " "))
            let changed = (stocks.map { abs($0 - baseline.stock) }.max() ?? 0) > 0.002 || (wastes.map { abs($0 - baseline.waste) }.max() ?? 0) > 0.002
            return (ms, mw, trace, transient(stocks), transient(wastes), changed)
        }

        func settle(_ frames: Int) throws -> (stock: Double, waste: Double) {
            var last = (stock: 0.0, waste: 0.0)
            for _ in 0..<frames {
                t += 1.0 / 60.0
                last = try frame()
            }
            return last
        }
    }

    @Test(arguments: ["klondike", "klondike-draw3"])
    func realStockDealUndoAndRecycleHaveNoLuminanceFlash(game: String) throws {
        guard let device = MTLCreateSystemDefaultDevice(), device.supportsRaytracing else { return }
        let (model, dir) = try Self.model(game)
        defer { try? FileManager.default.removeItem(at: dir) }
        let s = try FlashSampler(model: model)
        guard s.renderer.supportsRayTracing else { return }
        var base = try s.settle(10)
        var report: [String] = []

        func check(_ label: String) throws {
            let r = try s.run(40, baseline: base)
            report.append(String(format: "%@ transient stock %.4f waste %.4f (level change stock %+.3f waste %+.3f)", label, r.transientStock, r.transientWaste, r.stock, r.waste))
            #expect(r.changed, "\(game) \(label): the rendered stock/waste did not change, so the action was not exercised")
            // A 1-frame flash is a frame brighter than both neighbours. Level changes from cards
            // arriving or leaving are gradual or persist, so they are not counted.
            #expect(r.transientStock < 0.025, "\(game) \(label): 1-frame luminance flash on stock +\(r.transientStock) \(r.trace.suffix(1))")
            #expect(r.transientWaste < 0.045, "\(game) \(label): 1-frame luminance flash on waste +\(r.transientWaste) \(r.trace.suffix(1))")
        }

        model.dealStock()
        try check("deal1")
        base = try s.settle(20)
        model.dealStock()
        try check("deal2")
        base = try s.settle(20)
        model.undo()
        try check("undoDeal")
        base = try s.settle(20)
        model.redo()
        try check("redoDeal")
        base = try s.settle(20)

        var recycled = false
        for _ in 0..<40 {
            let talon = model.game.layout.talon.first ?? -1
            let before = model.game.state.piles[talon].cards.count
            let wastePile = model.game.layout.waste.first ?? -1
            let wasteBefore = model.game.state.piles[wastePile].cards.count
            model.dealStock()
            if before == 0 {
                recycled = wasteBefore > 0
                try check("recycle")
                break
            }
            _ = try s.settle(40)
            base = try s.settle(1)
        }
        #expect(recycled, "\(game): recycle was not reached")
        print("FLASH_AUDIT \(game) " + report.joined(separator: " | "))
    }

    // MARK: - Ink edge anti-aliasing

    @Test func friscoInkEdgesStayAntiAliasedAcrossCollectionsAndVariations() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let renderer = try MetalTableRenderer(device: device)
        let pw = 600, ph = 400
        let pts = CGSize(width: 300, height: 200)
        var summary: [String] = []
        for (deckName, deck) in [("classic", AppearanceID.friscoClassic), ("monochrome", AppearanceID.friscoMonochrome), ("etched", AppearanceID.friscoEtched)] {
            for theme in FeltTheme.allCases {
                let atlas = try Self.atlas(renderer, deck, theme: theme)
                let glass = GlassAppearance(glow: .goldenGate, variation: FriscoVariation.from(cardsetID: deck), rayTracing: renderer.supportsRayTracing)
                let uniforms = FeltUniforms.make(theme: theme, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: pts, pixelsPerPoint: 2)
                let slice = CardSliceLayout.faceSlice(suit: .spades, rank: .ace)
                let card = CardInstance(center: SIMD2(150, 100), size: SIMD2(150, 216), cornerRadius: 12, sliceIndex: slice, cardScale: 150 / 86, cardID: 1, faceSlice: slice)
                let bytes = try #require(renderer.renderOffscreen(uniforms: uniforms, tile: nil, cards: [card], cardAtlas: atlas, pixelWidth: pw, pixelHeight: ph, glass: glass))
                let x0 = 210, x1 = 390, y0 = 90, y1 = 310
                var values: [Double] = []
                for y in y0..<y1 {
                    for x in x0..<x1 {
                        let i = (y * pw + x) * 4
                        values.append(0.2126 * Double(bytes[i + 2]) / 255 + 0.7152 * Double(bytes[i + 1]) / 255 + 0.0722 * Double(bytes[i]) / 255)
                    }
                }
                let lo = values.min() ?? 0, hi = values.max() ?? 1
                let range = hi - lo
                var partial = 0
                let width = x1 - x0
                for v0 in values {
                    let v = (v0 - lo) / max(range, 0.001)
                    if v > 0.2 && v < 0.8 { partial += 1 }
                }
                _ = width
                summary.append(String(format: "%@/%@ contrast=%.2f partial=%d", deckName, theme.rawValue, range, partial))
                #expect(range > 0.25, "\(deckName) on \(theme.rawValue): ink/glass contrast too low (\(range))")
                #expect(partial > 20, "\(deckName) on \(theme.rawValue): ink edges have too few anti-aliased partial pixels (\(partial))")
            }
        }
        print("INK_AUDIT " + summary.joined(separator: " | "))
    }

    // MARK: - Fullscreen chrome applied to a real window (never ordered front)

    @Test func fullscreenChromePolicyIsAppliedToWindowToolbarAndSplitItems() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700), styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let split = NSSplitViewController()
        let sidebar = NSSplitViewItem(sidebarWithViewController: NSViewController())
        sidebar.viewController.view = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 700))
        let detail = NSSplitViewItem(viewController: NSViewController())
        detail.viewController.view = NSView(frame: NSRect(x: 0, y: 0, width: 780, height: 700))
        split.addSplitViewItem(sidebar)
        split.addSplitViewItem(detail)
        window.contentViewController = split
        let toolbar = NSToolbar(identifier: "audit.fullscreen.chrome")
        window.toolbar = toolbar
        defer { window.contentViewController = nil; window.close() }
        #expect(!window.isVisible)

        let initialSeparator = window.titlebarSeparatorStyle
        let initialTransparent = window.titlebarAppearsTransparent
        let initialToolbarVisible = toolbar.isVisible
        #expect(initialToolbarVisible)
        let initialItems = split.splitViewItems.map(\.titlebarSeparatorStyle)

        _ = (initialSeparator, initialTransparent, initialToolbarVisible, initialItems)
        GameWindowChrome.attach(to: window)
        // Since v1.1.1 the toolbar is removed in windowed mode too (zero top bar).
        #expect(window.toolbar == nil, "windowed mode has no toolbar")
        #expect(window.titlebarAppearsTransparent)
        NotificationCenter.default.post(name: NSWindow.willEnterFullScreenNotification, object: window)
        #expect(window.titlebarSeparatorStyle == .none)
        #expect(window.toolbar == nil, "fullscreen keeps no toolbar")
        #expect(window.titlebarAppearsTransparent, "fullscreen keeps the transparent title bar")
        // Re-syncing while fullscreen (sidebar toggle, resize) keeps the toolbar removed.
        GameWindowChrome.sync(window: window)
        #expect(window.toolbar == nil)
        for item in split.splitViewItems {
            #expect(item.titlebarSeparatorStyle == .none, "split item separator should be .none in fullscreen")
        }

        NotificationCenter.default.post(name: NSWindow.didExitFullScreenNotification, object: window)
        #expect(window.titlebarSeparatorStyle == .none, "windowed mode keeps no title-bar separator")
        #expect(window.titlebarAppearsTransparent, "leaving fullscreen keeps the transparent title bar")
        #expect(window.toolbar == nil, "leaving fullscreen must not bring the toolbar back")
        #expect(split.splitViewItems.allSatisfy { $0.titlebarSeparatorStyle == .none })
        #expect(!window.isVisible)
    }
}
