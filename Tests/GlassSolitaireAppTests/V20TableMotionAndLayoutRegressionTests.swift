import AppKit
import SwiftUI
import Testing
@testable import GlassSolitaireApp
@testable import GlassSolitaireEngine

@Suite(.serialized)
@MainActor
struct V20TableMotionAndLayoutRegressionTests {
    private func makeModel() -> (AppModel, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("v20-motion-layout-\(UUID().uuidString)")
        return (AppModel(storeDirectory: dir), dir)
    }

    // MARK: - 1. Sidebar toggle / resize reflow keeps foundation slots locked to tableau columns

    @Test func sidebarReflowKeepsFoundationSlotsAlignedAcrossGameLayouts() {
        let gameIDs = ["russian-solitaire", "klondike", "freecell", "spider", "yukon", "forty-thieves"]
        let narrow = CGSize(width: 908, height: 800)
        let wide = CGSize(width: 1200, height: 774)

        for gameID in gameIDs {
            let (model, dir) = makeModel()
            defer { try? FileManager.default.removeItem(at: dir) }
            model.selectGame(gameID)
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(false)

            let sceneNarrow = TableCanvas.buildMetalScene(model: model, area: narrow)
            _ = engine.step(scene: sceneNarrow, at: 1.0)

            let sceneWide = TableCanvas.buildMetalScene(model: model, area: wide)
            let midCards = engine.step(scene: sceneWide, at: 1.08)
            let midSlots = engine.activeSlots(for: sceneWide)
            let midGlyphs = engine.activeSlotGlyphs(for: sceneWide)

            #expect(midSlots.count == sceneWide.slots.count)
            #expect(midGlyphs.count == sceneWide.slotGlyphs.count)

            // Every card in a pure layout reflow must glide flat on the felt without lifting.
            for card in midCards where card.cardID != CardInstance.noCardID {
                #expect((card.flags & CardInstance.flagMoving) == 0)
                #expect(card.elevation < 0.01)
            }

            // In Russian Solitaire, foundation 0 sits directly above tableau column 3 at every frame.
            if gameID == "russian-solitaire",
               let f0Pile = model.game.layout.foundations.first,
               let f0Idx = sceneWide.slotPileIndices.firstIndex(of: f0Pile),
               model.game.layout.tableau.indices.contains(3) {
                let col3Pile = model.game.layout.tableau[3]
                if let col3Card = midCards.first(where: { sceneWide.cardPiles[$0.cardID] == col3Pile }) {
                    let f0CenterX = midSlots[f0Idx].center.x
                    #expect(abs(f0CenterX - col3Card.center.x) < 1.0)
                }
            }

            // After settling, slots, glyphs, and cards reach their exact final targets.
            var t = 1.08
            for _ in 0..<90 {
                t += 1.0 / 60.0
                _ = engine.step(scene: sceneWide, at: t)
            }
            let finalSlots = engine.activeSlots(for: sceneWide)
            for (actual, expected) in zip(finalSlots, sceneWide.slots) {
                #expect(abs(actual.center.x - expected.center.x) < 0.2)
                #expect(abs(actual.center.y - expected.center.y) < 0.2)
                #expect(abs(actual.size.x - expected.size.x) < 0.2)
            }
            #expect(!engine.hasActiveMotion)
        }
    }

    // MARK: - 2. Closing the sidebar does not overflow horizontally or flash a horizontal scrollbar

    @Test func closingSidebarDoesNotOverflowHorizontalScrollView() async {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }

        let gameIDs = ["russian-solitaire", "klondike", "freecell", "spider", "yukon", "forty-thieves"]
        for gameID in gameIDs {
            let (model, dir) = makeModel()
            defer { try? FileManager.default.removeItem(at: dir) }
            model.selectGame(gameID)
            model.columnVisibility = NavigationSplitViewVisibility.all
            model.measuredSidebarHidden = false

            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
                styleMask: [.titled, .closable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            let host = NSHostingView(rootView: TableScreen(model: model))
            host.frame = NSRect(x: 0, y: 0, width: 908, height: 800)
            window.contentView = host
            host.layoutSubtreeIfNeeded()

            // Close sidebar and widen table to full window width.
            model.toggleSidebar()
            host.frame = NSRect(x: 0, y: 0, width: 1200, height: 800)
            host.layoutSubtreeIfNeeded()

            let scrollViews = collectScrollViews(in: host)
            #expect(!scrollViews.isEmpty)
            for sv in scrollViews {
                if let doc = sv.documentView {
                    #expect(doc.frame.width <= sv.contentView.bounds.width + 1.5)
                }
            }
            window.orderOut(nil)
            window.close()
        }
    }

    // MARK: - 3A. Russian Solitaire click-to-select + immediate drag (clickCount >= 2) stays responsive

    @Test func russianSolitaireSelectedStackStartsDragEvenWithinDoubleClickInterval() {
        let (model, dir) = makeModel()
        defer { try? FileManager.default.removeItem(at: dir) }
        model.selectGame("russian-solitaire")
        let area = CGSize(width: 1200, height: 800)
        model.updateTableArea(area)
        let geom = model.layout(in: area)

        let pile4 = model.game.layout.tableau[3]
        var faceUpFrames: [CardFrame] = []
        for frame in geom.cards where frame.pile == pile4 {
            if model.game.canPickUp(pile: frame.pile, at: frame.index) {
                faceUpFrames.append(frame)
            }
        }
        faceUpFrames.sort { $0.index < $1.index }
        guard let target = faceUpFrames.first else {
            Issue.record("Expected a draggable face-up stack on Russian Solitaire column 4")
            return
        }
        let pressPoint = CGPoint(x: target.rect.midX, y: target.rect.minY + 10)

        // Second rapid press (clickCount == 2) followed by drag must start a drag, not swallow it.
        model.pointerDown(at: pressPoint, clickCount: 2)
        model.pointerDragged(to: CGPoint(x: pressPoint.x - 24, y: pressPoint.y + 18))
        #expect(model.drag != nil)
        #expect(model.drag?.pile == target.pile)
        #expect(model.drag?.anchorIndex == target.index)

        model.pointerUp(at: CGPoint(x: pressPoint.x - 24, y: pressPoint.y + 18))
        #expect(model.drag == nil)
    }

    // MARK: - 3B. Large dragged stack stays cohesive and strictly ordered (no whip explosion)

    @Test func largeDraggedStackStaysCohesiveDuringFastDrag() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)

        func makeHeldStack(origin: SIMD2<Float>, count: Int) -> MetalTableScene {
            var cards: [CardInstance] = []
            var piles: [Int32: Int] = [:]
            for i in 0..<count {
                var c = CardInstance(
                    center: SIMD2(origin.x, origin.y + Float(i) * 24),
                    size: SIMD2(86, 120),
                    elevation: 1,
                    cornerRadius: 8,
                    sliceIndex: UInt32(i),
                    cardScale: 1,
                    flags: CardInstance.flagHeld | CardInstance.flagMoving
                )
                c.cardID = Int32(100 + i)
                c.stackIndex = Int32(i)
                cards.append(c)
                piles[c.cardID] = 4
            }
            var scene = MetalTableScene(cards: cards)
            scene.cardPiles = piles
            return scene
        }

        _ = engine.step(scene: makeHeldStack(origin: SIMD2(600, 300), count: 10), at: 0.0)
        var lastCards: [CardInstance] = []
        for step in 1...6 {
            let t = Double(step) * (1.0 / 60.0)
            let x = 600 - Float(step) * 45
            let y = 300 + Float(step) * 35
            lastCards = engine.step(scene: makeHeldStack(origin: SIMD2(x, y), count: 10), at: t)
        }

        let byID = Dictionary(uniqueKeysWithValues: lastCards.map { ($0.cardID, $0) })
        guard let leader = byID[100], let tail = byID[109] else {
            Issue.record("Missing held cards")
            return
        }
        for i in 0..<9 {
            let upper = byID[Int32(100 + i)]!
            let lower = byID[Int32(100 + i + 1)]!
            #expect(lower.center.y > upper.center.y)
        }
        let expectedTailX = leader.center.x
        let expectedTailY = leader.center.y + 9 * 24
        // Fluid lag restored (0.014 s per card, gentle 0.12 s cap): the 10th card trails the
        // leader by about 79 x 61 pt on this fast drag, still ordered and far from the old whip.
        #expect(abs(tail.center.x - expectedTailX) < 100)
        #expect(abs(tail.center.y - expectedTailY) < 100)
    }

    // MARK: - 4. Move-to-pile z-index stays above stationary destination cards during settleOffsets hold

    @Test func incomingCardDuringSettleHoldNeverRendersBehindDestinationPile() {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)

        func makeCard(id: Int32, centerY: Float, moving: Bool) -> CardInstance {
            var c = CardInstance(
                center: SIMD2(400, centerY),
                size: SIMD2(86, 120),
                cornerRadius: 8,
                sliceIndex: 1,
                cardScale: 1,
                flags: moving ? CardInstance.flagMoving : 0
            )
            c.cardID = id
            return c
        }

        var scene = MetalTableScene(cards: [
            makeCard(id: 10, centerY: 240, moving: false),
            makeCard(id: 11, centerY: 264, moving: false),
            makeCard(id: 99, centerY: 140, moving: true),
        ])
        scene.cardPiles = [10: 4, 11: 4, 99: 4]
        scene.cardPileIndices = [10: 0, 11: 1, 99: 2]
        scene.cardRestingY = [10: 240, 11: 264, 99: 288]
        scene.pendingFlightCardIDs = [99]

        let drawn = engine.step(scene: scene, at: 1.0)
        guard let idx10 = drawn.firstIndex(where: { $0.cardID == 10 }),
              let idx11 = drawn.firstIndex(where: { $0.cardID == 11 }),
              let idx99 = drawn.firstIndex(where: { $0.cardID == 99 }) else {
            Issue.record("Missing cards in composed output")
            return
        }
        #expect((drawn[idx99].flags & CardInstance.flagMoving) != 0)
        #expect(idx99 > idx10)
        #expect(idx99 > idx11)
        #expect((drawn[idx10].flags & CardInstance.flagDrawWithMoving) == 0)
        #expect((drawn[idx11].flags & CardInstance.flagDrawWithMoving) == 0)
    }

    // MARK: - 5. What's New 2.0.0 sheet height fits content naturally without a 720 pt void

    @Test func whatsNewSheetHeightFits200ContentNaturally() {
        for language in [CatalogLanguage.en, .ptBR] {
            let (model, dir) = makeModel()
            defer { try? FileManager.default.removeItem(at: dir) }
            model.languageOverride = language
            let host = NSHostingView(rootView: WhatsNewSheet(model: model))
            host.layoutSubtreeIfNeeded()
            let size = host.fittingSize
            #expect(abs(size.width - 560) < 2)
            #expect(size.height > 320 && size.height < 600)
        }
    }

    private func collectScrollViews(in root: NSView) -> [NSScrollView] {
        var result: [NSScrollView] = []
        if let sv = root as? NSScrollView { result.append(sv) }
        for child in root.subviews {
            result.append(contentsOf: collectScrollViews(in: child))
        }
        return result
    }

    // MARK: - 6. After an animated opening deal, undo/redo keeps cascade order inside a column

    @Test func cascadeOrderHoldsAfterAnimatedOpeningDeal() {
        let area = CGSize(width: 1200, height: 820)
        var sawInversion = false
        var exercised = 0
        for deal in [2, 4, 5, 7, 8, 10, 12] {
            let (model, dir) = makeModel()
            defer { try? FileManager.default.removeItem(at: dir) }
            model.installGame(GameCatalog.make(id: "russian-solitaire", dealNumber: deal)!)
            model.updateTableArea(area)
            let engine = CardMotionEngine()
            engine.setReduceMotionForTesting(false)
            var t: CFTimeInterval = 1
            _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
            // Animate the opening deal, as on launch or New Deal.
            model.newDeal()
            for _ in 0..<500 {
                t += 1.0 / 120
                _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: area), at: t)
            }
            func painted(_ cards: [CardInstance]) -> [CardInstance] {
                cards.filter { ($0.flags & CardInstance.movingPassMask) == 0 } + cards.filter { ($0.flags & CardInstance.movingPassMask) != 0 }
            }
            for step in 0..<14 {
                let multi = model.legalMoves.filter { if case .transfer(_, _, let c) = $0.action { return c >= 2 }; return false }
                guard let move = multi.first ?? model.legalMoves.first else { break }
                if step % 3 == 2 { model.undo() } else { _ = model.accessibilityApply(move) }
                exercised += 1
                for k in 0..<100 {
                    let scene = TableCanvas.buildMetalScene(model: model, area: area)
                    t += 1.0 / 120
                    let p = painted(engine.step(scene: scene, at: t))
                    var byPile: [Int: [(Int, Int)]] = [:]
                    for (i, c) in p.enumerated() where c.cardID != CardInstance.noCardID {
                        guard let pile = scene.cardPiles[c.cardID], let idx = scene.cardPileIndices[c.cardID],
                              model.game.state.piles[pile].kind == .tableau else { continue }
                        byPile[pile, default: []].append((idx, i))
                    }
                    for (pile, arr) in byPile {
                        let sorted = arr.sorted { $0.0 < $1.0 }
                        for i in 0..<sorted.count {
                            for j in (i + 1)..<sorted.count where sorted[j].1 < sorted[i].1 {
                                let ca = p[sorted[i].1], cb = p[sorted[j].1]
                                guard abs(ca.center.x - cb.center.x) < ca.size.x * 0.9, abs(ca.center.y - cb.center.y) < ca.size.y else { continue }
                                if !sawInversion {
                                    Issue.record("deal \(deal) step \(step) frame \(k): pile \(pile) card \(sorted[i].0) painted over card \(sorted[j].0)")
                                }
                                sawInversion = true
                            }
                        }
                    }
                }
            }
        }
        #expect(exercised > 20)
        #expect(!sawInversion)
    }
}
