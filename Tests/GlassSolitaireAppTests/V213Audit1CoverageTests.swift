import AppKit
import SwiftUI
import simd
import Testing
@testable import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// Focused coverage added by the 2.1.3 regression audit.
@Suite(.serialized)
@MainActor
struct V213Audit1CoverageTests {
    private func scene(_ entries: [(id: Int32, x: Float, y: Float, pile: Int)], pending: Set<Int32> = []) -> MetalTableScene {
        var result = MetalTableScene(cards: [])
        var counts: [Int: Int] = [:]
        for e in entries {
            var card = CardInstance(center: SIMD2(e.x, e.y), size: SIMD2(86, 120), cornerRadius: 8, sliceIndex: 1, cardScale: 1)
            card.cardID = e.id
            result.cards.append(card)
            result.cardPiles[e.id] = e.pile
            result.cardPileIndices[e.id] = counts[e.pile, default: 0]
            counts[e.pile, default: 0] += 1
            result.cardRestingY[e.id] = e.y
        }
        result.pendingFlightCardIDs = pending
        return result
    }

    /// Deterministic frames: a card leaves a compressed column, the column expands, the card
    /// returns and the column compresses again, and finally the same card flies to another pile.
    @Test(arguments: [true, false])
    func columnSlidesStayFlatWhileCrossingCardFlies(holdBeforeFlight: Bool) throws {
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var time: CFTimeInterval = 1
        func step(_ s: MetalTableScene) -> [CardInstance] {
            time += 1.0 / 60
            return engine.step(scene: s, at: time)
        }
        func isMoving(_ c: CardInstance) -> Bool { (c.flags & CardInstance.movingPassMask) != 0 }

        let start = scene([
            (1, 400, 240, 4),
            (2, 400, 280, 4),
            (3, 400, 320, 4)
        ])
        let above = scene([
            (3, 400, 200, 0),
            (1, 400, 255, 4),
            (2, 400, 330, 4)
        ])
        _ = step(start)
        for _ in 0..<5 { _ = step(start) }

        for (number, destination) in [above, start, above].enumerated() {
            var held = destination
            held.pendingFlightCardIDs = holdBeforeFlight ? [1, 2, 3] : []
            var failures: [String] = []
            var travelFrames = 0
            var slideFrames = 0
            for frame in 0..<120 {
                let current = frame < 4 ? held : destination
                let out = step(current)
                let flyer = try #require(out.first { $0.cardID == 3 })
                let target = try #require(current.cards.first { $0.cardID == 3 })
                if simd_distance(flyer.center, target.center) > 1 || current.pendingFlightCardIDs.contains(3) {
                    travelFrames += 1
                    if !isMoving(flyer) { failures.append("frame \(frame): crossing card left the moving pass") }
                    let covering = FlyingCardCompressionZOrderTests.covering(3, in: out)
                    if !covering.isEmpty { failures.append("frame \(frame): covered by \(covering)") }
                }
                for id: Int32 in [1, 2] {
                    let card = try #require(out.first { $0.cardID == id })
                    if isMoving(card) { failures.append("frame \(frame): column card \(id) entered the moving pass") }
                    if card.elevation > 0.01 { failures.append("frame \(frame): column card \(id) lifted") }
                }
                let second = try #require(out.first { $0.cardID == 2 })
                let secondTarget = try #require(destination.cards.first { $0.cardID == 2 })
                if abs(second.center.y - secondTarget.center.y) > 1 { slideFrames += 1 }
            }
            #expect(failures.isEmpty, Comment(rawValue: "transition \(number): " + failures.prefix(8).joined(separator: "; ")))
            #expect(travelFrames > 0)
            #expect(slideFrames > 0)
            let final = step(destination)
            for card in destination.cards {
                let drawn = try #require(final.first { $0.cardID == card.cardID })
                #expect(simd_distance(drawn.center, card.center) < 1)
                #expect(!isMoving(drawn))
            }
        }
    }

    /// Starts the same deal and plays into a tall column, keeping the card scale of the opening deal.
    private func playTallColumn(_ model: AppModel, area: CGSize) throws {
        model.installGame(try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 3)))
        model.updateTableArea(area)
        var rng = UInt64(868 * 7919 + 17)
        for _ in 0..<21 {
            let moves = model.legalMoves
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            _ = model.accessibilityApply(moves[Int(rng >> 33) % moves.count])
            model.clearFlight()
        }
    }

    private func column(_ g: TableGeometry, _ pile: Int) -> [CardFrame] {
        g.cards.filter { $0.pile == pile }.sorted { $0.index < $1.index }
    }

    /// Distance between consecutive cards of a column, measured in card heights, independent of scaling.
    private func normalizedSteps(_ g: TableGeometry, _ pile: Int) -> [CGFloat] {
        let frames = column(g, pile)
        return zip(frames, frames.dropFirst()).map { ($0.1.rect.minY - $0.0.rect.minY) / g.metrics.height }
    }

    private func expectNaturalFan(_ g: TableGeometry, model: AppModel, spacing: CardSpacing) {
        let pile = model.game.layout.tableau[8]
        let design = TableGeometry.build(game: model.game, metrics: .design, spacing: spacing)
        let actual = normalizedSteps(g, pile)
        let expected = normalizedSteps(design, pile)
        #expect(actual.count > 20)
        #expect(actual.count == expected.count)
        let mismatches = zip(actual, expected).filter { a, b in abs(a - b) > 0.001 }.count
        #expect(mismatches == 0, "Fixed Spacing must keep the chosen card fan")
    }

    @Test(arguments: CardSpacing.allCases)
    func bothModesApplyToEveryCardSpacing(spacing: CardSpacing) throws {
        let (model, dir) = try TallColumnBehaviorSettingsTests.model()
        defer { model.cancelSolverSearch(); try? FileManager.default.removeItem(at: dir) }
        let area = FlyingCardCompressionZOrderTests.area
        model.setCardSpacing(spacing)
        try playTallColumn(model, area: area)
        let pile = model.game.layout.tableau[8]

        let shrunk = model.layout(in: area)
        let shortColumn = column(shrunk, pile)
        let shortTop = try #require(shortColumn.first)
        let shortBottom = try #require(shortColumn.last)
        #expect(shortColumn.count > 20)
        #expect(shortBottom.rect.maxY <= area.height + 1)

        model.setTallColumnBehavior(.fixedSpacingScroll)
        let fixed = model.layout(in: area)
        expectNaturalFan(fixed, model: model, spacing: spacing)
        let longColumn = column(fixed, pile)
        let longTop = try #require(longColumn.first)
        let longBottom = try #require(longColumn.last)
        if longBottom.rect.maxY > area.height - fixed.metrics.margin + 0.5 {
            #expect(longBottom.rect.minY - longTop.rect.minY > shortBottom.rect.minY - shortTop.rect.minY)
        } else {
            #expect(normalizedSteps(shrunk, pile) == normalizedSteps(fixed, pile))
        }
        if spacing == .relaxed {
            #expect(longBottom.rect.maxY > area.height)
            #expect(fixed.size.height > area.height + 1)
        }
        #expect(shrunk.metrics.size == fixed.metrics.size, "shrinking changes spacing, not card size")
        #expect(fixed.hit(CGPoint(x: longBottom.rect.midX, y: longBottom.rect.maxY - 2)) == .card(longBottom))

        model.setTallColumnBehavior(.shrinkToFit)
        #expect(model.layout(in: area) == shrunk)
    }

    @Test func returningToDefaultPersistsAndInvalidValueFallsBack() throws {
        let (model, dir) = try FlyingCardCompressionZOrderTests.prepared()
        defer { model.cancelSolverSearch(); try? FileManager.default.removeItem(at: dir) }
        let area = FlyingCardCompressionZOrderTests.area
        let spacing = model.profile.cardSpacing
        model.setTallColumnBehavior(.fixedSpacingScroll)

        let restored = AppModel(storeDirectory: dir)
        defer { restored.cancelSolverSearch() }
        #expect(restored.profile.tallColumnBehavior == .fixedSpacingScroll)
        #expect(restored.profile.cardSpacing == spacing)
        try playTallColumn(restored, area: area)
        let restoredFixed = restored.layout(in: area)
        expectNaturalFan(restoredFixed, model: restored, spacing: spacing)
        #expect(restoredFixed.size.height > area.height + 1)
        #expect(restoredFixed == model.layout(in: area))

        restored.setTallColumnBehavior(.shrinkToFit)
        let again = AppModel(storeDirectory: dir)
        defer { again.cancelSolverSearch() }
        #expect(again.profile.tallColumnBehavior == .shrinkToFit)
        try playTallColumn(again, area: area)
        #expect(again.layout(in: area).size.height <= area.height + 1)
        #expect(try GameStore(directory: dir).loadProfile().cardSpacing == spacing)

        let encoded = try JSONEncoder().encode(restored.profile)
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(object["tallColumnBehavior"] as? String == "shrinkToFit")
        object["tallColumnBehavior"] = "unknown-future-value"
        let unknown = try JSONDecoder().decode(PlayerProfile.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(unknown.tallColumnBehavior == .shrinkToFit)
        #expect(unknown.cardSpacing == spacing)
    }

    private func scrollViews(in root: NSView) -> [NSScrollView] {
        var result: [NSScrollView] = []
        if let scroll = root as? NSScrollView { result.append(scroll) }
        for child in root.subviews { result.append(contentsOf: scrollViews(in: child)) }
        return result
    }

    @Test func hostedTableScrollsToBottomCardOnlyInFixedSpacingMode() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }

        let (model, dir) = try FlyingCardCompressionZOrderTests.prepared()
        defer { model.cancelSolverSearch(); try? FileManager.default.removeItem(at: dir) }
        model.reduceMotionOverride = true
        model.columnVisibility = .all
        model.measuredSidebarHidden = false

        let bounds = NSRect(x: 0, y: 0, width: 1180, height: 760)
        let window = NSWindow(contentRect: bounds, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        let host = NSHostingView(rootView: TableScreen(model: model))
        host.frame = bounds
        window.contentView = host
        defer {
            window.contentView = nil
            window.orderOut(nil)
            window.close()
        }

        func settle() async {
            for _ in 0..<6 {
                host.layoutSubtreeIfNeeded()
                try? await Task.sleep(for: .milliseconds(20))
            }
            host.layoutSubtreeIfNeeded()
        }
        func tableScroll() throws -> (NSScrollView, NSView) {
            let scroll = try #require(scrollViews(in: host).first { $0.documentView != nil })
            return (scroll, try #require(scroll.documentView))
        }

        await settle()
        do {
            let (scroll, doc) = try tableScroll()
            #expect(doc.frame.height <= scroll.contentView.bounds.height + 1.5, "Shrink to Fit should not need vertical scrolling")
        }

        model.setTallColumnBehavior(.fixedSpacingScroll)
        await settle()
        do {
            let (scroll, doc) = try tableScroll()
            let clip = scroll.contentView
            #expect(doc.frame.height > clip.bounds.height + 20, "Fixed Spacing should make the table taller than the viewport")

            let pile = model.game.layout.tableau[8]
            let area = model.tableArea
            let geometry = model.layout(in: area)
            let last = try #require(geometry.cards.filter { $0.pile == pile }.max { $0.index < $1.index })

            let bottomY = doc.isFlipped ? doc.frame.maxY - clip.bounds.height : doc.frame.minY
            clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: bottomY))
            scroll.reflectScrolledClipView(clip)
            await settle()

            let visible = clip.documentVisibleRect
            #expect(abs(visible.height - clip.bounds.height) < 1)
            if doc.isFlipped {
                #expect(visible.minY > 20)
                #expect(visible.maxY >= doc.frame.maxY - 2)
                #expect(last.rect.maxY <= visible.maxY + 2)
                #expect(last.rect.minY >= visible.minY - 2, "the bottom card should be reachable after scrolling")
            } else {
                #expect(visible.minY <= doc.frame.minY + 2)
                let bottomFromTop = doc.frame.height - visible.minY
                #expect(bottomFromTop >= last.rect.maxY - 2)
                #expect(doc.frame.height - visible.maxY <= last.rect.minY + 2)
            }

        }

        model.setTallColumnBehavior(.shrinkToFit)
        await settle()
        do {
            let (scroll, doc) = try tableScroll()
            #expect(doc.frame.height <= scroll.contentView.bounds.height + 1.5, "switching back should remove the extra scrolling")
        }
    }

    /// A completed Spider suit starts its flight from the positions of the chosen Tall Columns mode.
    @Test(arguments: TallColumnBehavior.allCases)
    func spiderGatherStartsFromChosenColumnSpacing(behavior: TallColumnBehavior) throws {
        let (model, dir) = try TallColumnBehaviorSettingsTests.model()
        defer { model.cancelSolverSearch(); try? FileManager.default.removeItem(at: dir) }
        model.suitGatherPace = 1
        model.setTallColumnBehavior(behavior)

        var game = try #require(GameCatalog.make(id: "spider-1", dealNumber: 2))
        for index in game.state.piles.indices { game.state.piles[index].cards = [] }
        let tableau = game.layout.tableau
        var column: [Card] = []
        for i in 0..<24 {
            column.append(Card(id: 300 + i, suit: .hearts, rank: i % 2 == 0 ? .king : .queen, faceUp: true))
        }
        var nextID = 1
        for rank in Rank.allCases.reversed() where rank != .ace {
            column.append(Card(id: nextID, suit: .spades, rank: rank, faceUp: true))
            nextID += 1
        }
        game.state.piles[tableau[0]].cards = column
        for pile in tableau.dropFirst() {
            game.state.piles[pile].cards = [Card(id: 100 + pile, suit: .spades, rank: .eight, faceUp: true)]
        }
        let talon = try #require(game.layout.talon.first)
        var stock: [Card] = []
        for pile in tableau.dropFirst().reversed() {
            stock.append(Card(id: 200 + pile, suit: .spades, rank: .seven, faceUp: false))
        }
        stock.append(Card(id: 13, suit: .spades, rank: .ace, faceUp: false))
        game.state.piles[talon].cards = stock
        game.state.won = false
        game.state.score = 0

        let area = CGSize(width: 1100, height: 700)
        model.installGame(game)
        model.updateTableArea(area)
        let before = model.layout(in: area)
        model.dealStock()

        let gathered = model.suitGather.sorted { $0.index < $1.index }
        try #require(gathered.count == 13)
        let king = try #require(gathered.first)
        let ace = try #require(gathered.last)
        if behavior == .shrinkToFit {
            #expect(ace.rect.maxY <= area.height + 1)
        } else {
            #expect(ace.rect.maxY > area.height + 1)
            let step = model.profile.cardSpacing.fanFactor * Double(CardMetrics.design.fanUp) * Double(before.metrics.scale)
            #expect(abs(Double(ace.rect.minY - king.rect.minY) - 12 * step) < 2,
                    "fixed spacing keeps the chosen fan: \(ace.rect.minY - king.rect.minY)")
        }
    }
}
