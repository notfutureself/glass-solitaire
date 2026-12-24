import AppKit
import Foundation
import Metal
@testable import GlassSolitaireEngine
import Testing
@testable import GlassSolitaireApp

@MainActor
@Suite struct Batch1AuditFixesTests {
    @Test func metalFrameSchedulerPausesAtRestAfterSetContinuousFalse() {
        var s = MetalFrameScheduler()
        // Simulate MetalTableNSView.metalDisplayLink on a single idle request.
        s.requestFrame()
        #expect(!s.isPaused)
        let drew1 = s.shouldDraw()
        #expect(drew1)
        s.setContinuous(false)
        s.didDraw()
        #expect(s.isPaused, "setContinuous(false) when already non-continuous must not schedule another frame")
        #expect(s.drawnFrames == 1)
        let drew2 = s.shouldDraw()
        #expect(!drew2)

        // Transitioning true -> false schedules exactly one settling frame, then pauses.
        s.setContinuous(true)
        let drew3 = s.shouldDraw()
        #expect(drew3)
        s.didDraw()
        #expect(!s.isPaused)

        s.setContinuous(false)
        #expect(!s.isPaused)
        let drew4 = s.shouldDraw()
        #expect(drew4)
        s.setContinuous(false)
        s.didDraw()
        #expect(s.isPaused, "after settling frame, scheduler must pause at rest")
    }

    @Test func clockFormatClampsExtremeAndNonFiniteDurations() {
        #expect(ClockFormat.string(seconds: .nan) == "0:00")
        #expect(ClockFormat.string(seconds: .infinity) == "0:00")
        #expect(ClockFormat.string(seconds: -.infinity) == "0:00")
        #expect(ClockFormat.string(seconds: -42) == "0:00")
        #expect(!ClockFormat.string(seconds: 1e300).isEmpty)
        #expect(ClockFormat.string(seconds: 125) == "2:05")
    }

    @Test func appModelQuarantinesCorruptedSessionAndOpensSafely() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pysol-corrupt-session-(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = GameStore(directory: dir)

        let corrupt = SavedSession(
            gameID: "aces-up",
            state: GameState(piles: [], moveCount: 0, dealNumber: 1),
            history: UndoRedoStack(),
            nextMoveID: 1,
            elapsedSeconds: 12,
            resultRecorded: false
        )
        try store.saveSession(corrupt)

        let model = AppModel(storeDirectory: dir)
        model.cancelSolverSearch()
        _ = model.canDealStock
        #expect(!model.game.state.piles.isEmpty)
        let quarantined = dir.appendingPathComponent(GameStore.invalidSessionFileName)
        #expect(FileManager.default.fileExists(atPath: quarantined.path))
    }

    @Test func appModelSyncPersistWinsOverQueuedAsyncPersist() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pysol-persist-order-(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        model.cancelSolverSearch()

        model.selectGame("klondike")
        model.schedulePersist(delay: .milliseconds(5))
        // Immediately switch game and synchronously persist.
        model.selectGame("freecell")
        model.persist()

        try await Task.sleep(for: .milliseconds(80))
        let store = GameStore(directory: dir)
        let onDisk = try store.loadSession()
        #expect(onDisk?.gameID == "freecell")
    }

    @Test func tileCacheAndCardArtEnforceBoundedCaps() throws {
        let renderer = try MetalTableRenderer()
        for i in 0..<(MetalTableRenderer.maxCachedTiles + 4) {
            let img = NSImage(size: NSSize(width: 16, height: 16))
            img.lockFocus()
            NSColor(hue: CGFloat(i) / 10.0, saturation: 0.8, brightness: 0.8, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 16, height: 16).fill()
            img.unlockFocus()
            _ = renderer.texture(for: img)
        }
        #expect(renderer.tileCacheCount <= MetalTableRenderer.maxCachedTiles)

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pysol-cardart-cap-(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let art = CardArt(maxCachedImages: 3)
        for i in 0..<6 {
            let img = NSImage(size: NSSize(width: 8, height: 8))
            img.lockFocus()
            NSColor.blue.setFill()
            NSRect(x: 0, y: 0, width: 8, height: 8).fill()
            img.unlockFocus()
            let tiff = try #require(img.tiffRepresentation)
            let rep = try #require(NSBitmapImageRep(data: tiff))
            let png = try #require(rep.representation(using: .png, properties: [:]))
            let url = dir.appendingPathComponent("card-\(i).png")
            try png.write(to: url)
            #expect(art.image(at: url) != nil)
        }
        #expect(art.cachedCount <= 3)
        art.clear()
        #expect(art.cachedCount == 0)
    }

    @Test func columnSpanViewTearsDownAndDoesNotLeak() async {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }

        weak var weakView: ColumnSpanView?
        autoreleasepool {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            let view = ColumnSpanView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
            weakView = view
            window.contentView?.addSubview(view)
            #expect(view.hasActiveDisplayLink)
            view.tearDown()
            #expect(!view.hasActiveDisplayLink)
            #expect(view.isDisplayLinkPaused)
            view.removeFromSuperview()
            window.contentView = nil
            window.close()
        }
        #expect(weakView == nil, "ColumnSpanView must not leak through CADisplayLink")
    }

    @Test func solverModelClearsTaskAndStopsAutomaticOnWindowClose() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pysol-solver-cancel-(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        model.beginSolver(budget: SolverBudget(maxNodes: 500_000, maxSeconds: 5, maxTableEntries: 200_000), manual: false)
        #expect(model.solverRunning)
        #expect(model.solverTask != nil)

        model.stopAutomaticSolverOnWindowClose()
        #expect(!model.solverRunning)
        #expect(model.solverTask == nil)
        #expect(model.solverControl == nil)
    }

    @Test func solverCoordinatorPeakConcurrencyIsBoundedAndSafe() async {
        let coordinator = SolverCoordinator()
        let game = GameCatalog.make(id: "klondike", dealNumber: 1)!
        let budget = SolverBudget(maxNodes: 500, maxSeconds: 0.1, maxTableEntries: 500)
        var handles: [SolverHandle] = []
        for _ in 0..<4 {
            let h = await coordinator.start(game: game, budget: budget, control: SolverControl(), progress: { _ in })
            handles.append(h)
        }
        for h in handles {
            _ = await h.value()
        }
        let peak = await coordinator.peakConcurrency()
        #expect(peak <= 1)
    }
}
