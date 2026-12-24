import CoreGraphics
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Suite(.serialized)
struct AllVariantsVisualRegressionTests {

    private func makeModel(name: String) -> (AppModel, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-visual-reg-\(name)-\(UUID().uuidString)", isDirectory: true)
        let model = AppModel(storeDirectory: dir)
        model.suitGatherPace = 0.08
        model.stockFlightPace = 0.08
        model.victoryCelebrationPace = 0.08
        model.reduceMotionOverride = false
        return (model, dir)
    }

    // MARK: - 1. Initial deal & layout geometry across ALL registered variants

    @Test func allVariantsInitialDealAndLayoutGeometry() throws {
        let (model, dir) = makeModel(name: "layout")
        defer { try? FileManager.default.removeItem(at: dir) }

        let all = GameCatalog.allMetadata
        #expect(!all.isEmpty)

        let sizes = [
            CGSize(width: 1280, height: 800),
            CGSize(width: 960, height: 640),
        ]

        for meta in all {
            let game = try #require(GameCatalog.make(id: meta.id, dealNumber: 1), "Missing game \(meta.id)")
            let allCards = game.state.allCards
            #expect(allCards.count == meta.decks * 52, "\(meta.id): expected \(meta.decks * 52) cards, got \(allCards.count)")
            #expect(Set(allCards.map(\.id)).count == allCards.count, "\(meta.id): duplicate card IDs in engine")

            model.installGame(game)

            for area in sizes {
                model.updateTableArea(area)
                let geom = model.layout(in: area)
                #expect(geom.size.width.isFinite && geom.size.width > 0, "\(meta.id) @ \(area): invalid geometry width")
                #expect(geom.size.height.isFinite && geom.size.height > 0, "\(meta.id) @ \(area): invalid geometry height")
                #expect(!geom.slots.isEmpty, "\(meta.id) @ \(area): empty slots")

                // Every card frame is finite, positive-sized, and within geometry bounds.
                for card in geom.cards {
                    #expect(card.rect.origin.x.isFinite && card.rect.origin.y.isFinite, "\(meta.id): NaN card origin")
                    #expect(card.rect.width.isFinite && card.rect.width > 0, "\(meta.id): invalid card width")
                    #expect(card.rect.height.isFinite && card.rect.height > 0, "\(meta.id): invalid card height")
                    #expect(card.rect.minX >= -1 && card.rect.minY >= -1, "\(meta.id): card out of min bounds \(card.rect)")
                    #expect(card.rect.maxX <= geom.size.width + 1 && card.rect.maxY <= geom.size.height + 1,
                            "\(meta.id): card out of max bounds \(card.rect) vs \(geom.size)")
                }

                // Slot frames are finite, in bounds, and non-overlapping (excluding intentionally overlapped
                // Pyramid/TriPeaks special piles and Royal Marriage's horizontal gap-closing strip).
                let isMarriage = meta.id == RoyalMarriageGame.metadata.id
                let specialSet = Set(game.layout.special)
                var nonOverlapSlots: [(pile: Int, rect: CGRect)] = []

                for slot in geom.slots {
                    #expect(slot.rect.origin.x.isFinite && slot.rect.origin.y.isFinite, "\(meta.id): NaN slot origin")
                    #expect(slot.rect.width.isFinite && slot.rect.height.isFinite, "\(meta.id): NaN slot size")
                    if slot.rect.width == 0 && slot.rect.height == 0 {
                        #expect(isMarriage && slot.kind == .tableau, "\(meta.id): unexpected zero-size slot \(slot.pile)")
                        continue
                    }
                    #expect(slot.rect.width > 0 && slot.rect.height > 0, "\(meta.id): non-positive slot \(slot.rect)")
                    #expect(slot.rect.minX >= -1 && slot.rect.minY >= -1, "\(meta.id): slot out of min bounds \(slot.rect)")
                    #expect(slot.rect.maxX <= geom.size.width + 1 && slot.rect.maxY <= geom.size.height + 1,
                            "\(meta.id): slot out of max bounds \(slot.rect) vs \(geom.size)")

                    let baseRect = CGRect(
                        x: slot.rect.minX,
                        y: slot.rect.minY,
                        width: slot.rect.width,
                        height: min(slot.rect.height, geom.metrics.height)
                    )
                    let intentionallyOverlapping = specialSet.contains(slot.pile) || (isMarriage && slot.kind == .tableau)
                    if !intentionallyOverlapping {
                        nonOverlapSlots.append((slot.pile, baseRect))
                    }
                }

                for i in 0..<nonOverlapSlots.count {
                    for j in (i + 1)..<nonOverlapSlots.count {
                        let a = nonOverlapSlots[i].rect.insetBy(dx: 0.5, dy: 0.5)
                        let b = nonOverlapSlots[j].rect.insetBy(dx: 0.5, dy: 0.5)
                        #expect(!a.intersects(b),
                                "\(meta.id) @ \(area): overlapping slots \(nonOverlapSlots[i].pile) \(a) and \(nonOverlapSlots[j].pile) \(b)")
                    }
                }

                // Metal scene integrity: finite instances, zero duplicate card IDs.
                let scene = TableCanvas.buildMetalScene(model: model, area: area)
                let realCards = scene.cards.filter { $0.cardID != CardInstance.noCardID }
                let uniqueIDs = Set(realCards.map(\.cardID))
                #expect(uniqueIDs.count == realCards.count, "\(meta.id) @ \(area): duplicate card IDs in Metal scene")
                for inst in realCards {
                    #expect(inst.center.x.isFinite && inst.center.y.isFinite, "\(meta.id): non-finite Metal card center")
                    #expect(inst.size.x.isFinite && inst.size.x > 0 && inst.size.y.isFinite && inst.size.y > 0,
                            "\(meta.id): invalid Metal card size")
                }
                for slot in scene.slots {
                    #expect(slot.center.x.isFinite && slot.center.y.isFinite, "\(meta.id): non-finite Metal slot center")
                    #expect(slot.size.x.isFinite && slot.size.x > 0 && slot.size.y.isFinite && slot.size.y > 0,
                            "\(meta.id): invalid Metal slot size")
                }
            }
        }
    }

    // MARK: - 2. Foundation & empty-slot placeholder persistence across ALL variants

    @Test func allVariantsFoundationAndEmptySlotPlaceholdersPersist() throws {
        let (model, dir) = makeModel(name: "placeholders")
        defer { try? FileManager.default.removeItem(at: dir) }

        let area = CGSize(width: 1280, height: 800)

        for meta in GameCatalog.allMetadata {
            let game = try #require(GameCatalog.make(id: meta.id, dealNumber: 1))
            model.installGame(game)
            model.updateTableArea(area)

            let geom = model.layout(in: area)
            let scene = TableCanvas.buildMetalScene(model: model, area: area)

            for slot in geom.slots {
                guard game.state.piles.indices.contains(slot.pile) else { continue }
                let pile = game.state.piles[slot.pile]
                guard pile.kind == .foundation || pile.kind == .freeCell || pile.kind == .talon || pile.kind == .reserve else {
                    continue
                }
                let expectedCenter = SIMD2<Float>(
                    Float(slot.rect.midX),
                    Float(slot.rect.minY + geom.metrics.height / 2)
                )
                let shouldShowSlot = pile.kind == .foundation || pile.cards.isEmpty
                if shouldShowSlot {
                    let hasSlot = scene.slots.contains {
                        abs($0.center.x - expectedCenter.x) < 1.5 && abs($0.center.y - expectedCenter.y) < 1.5
                    }
                    #expect(hasSlot, "\(meta.id): missing Metal slot outline for \(pile.kind) pile \(slot.pile)")

                    let symbol = model.slotPlaceholderSymbol(for: slot)
                    if !symbol.isEmpty {
                        let hasGlyph = scene.slotGlyphs.contains {
                            $0.text == symbol
                                && abs($0.center.x - expectedCenter.x) < 1.5
                                && abs($0.center.y - expectedCenter.y) < 1.5
                        }
                        #expect(hasGlyph, "\(meta.id): missing slot glyph '\(symbol)' for \(pile.kind) pile \(slot.pile)")
                    }
                }
            }

            // If there is a legal move onto an empty foundation/freeCell/reserve, verify the empty slot
            // outline & glyph persist while the card is in flight AND immediately after Undo.
            let targetKinds: Set<PileKind> = [.foundation, .freeCell, .reserve]
            if let move = game.proposedMoves().first(where: { move in
                if case .transfer(_, let to, _) = move.action,
                   game.state.piles.indices.contains(to),
                   targetKinds.contains(game.state.piles[to].kind),
                   game.state.piles[to].cards.isEmpty {
                    return true
                }
                return false
            }), case .transfer(_, let toPile, _) = move.action,
               let targetSlot = geom.slots.first(where: { $0.pile == toPile }) {
                let expectedCenter = SIMD2<Float>(
                    Float(targetSlot.rect.midX),
                    Float(targetSlot.rect.minY + geom.metrics.height / 2)
                )
                #expect(model.accessibilityApply(move), "\(meta.id): failed applying move to \(toPile)")
                let duringSymbol = model.slotPlaceholderSymbol(for: targetSlot)
                let duringScene = TableCanvas.buildMetalScene(model: model, area: area)
                let hasSlotDuring = duringScene.slots.contains {
                    abs($0.center.x - expectedCenter.x) < 1.5 && abs($0.center.y - expectedCenter.y) < 1.5
                }
                #expect(hasSlotDuring, "\(meta.id): slot outline disappeared during flight to pile \(toPile)")
                if !duringSymbol.isEmpty {
                    let hasGlyphDuring = duringScene.slotGlyphs.contains {
                        $0.text == duringSymbol
                            && abs($0.center.x - expectedCenter.x) < 1.5
                            && abs($0.center.y - expectedCenter.y) < 1.5
                    }
                    #expect(hasGlyphDuring, "\(meta.id): glyph '\(duringSymbol)' disappeared during flight to pile \(toPile)")
                }

                model.undo()
                let undoSymbol = model.slotPlaceholderSymbol(for: targetSlot)
                let afterUndoScene = TableCanvas.buildMetalScene(model: model, area: area)
                let hasSlotUndo = afterUndoScene.slots.contains {
                    abs($0.center.x - expectedCenter.x) < 1.5 && abs($0.center.y - expectedCenter.y) < 1.5
                }
                #expect(hasSlotUndo, "\(meta.id): slot outline disappeared after Undo from pile \(toPile)")
                if !undoSymbol.isEmpty {
                    let hasGlyphUndo = afterUndoScene.slotGlyphs.contains {
                        $0.text == undoSymbol
                            && abs($0.center.x - expectedCenter.x) < 1.5
                            && abs($0.center.y - expectedCenter.y) < 1.5
                    }
                    #expect(hasGlyphUndo, "\(meta.id): glyph '\(undoSymbol)' disappeared after Undo from pile \(toPile)")
                }
            }
        }
    }

    // MARK: - 3. Move & Undo visual integrity across ALL variants

    @Test func allVariantsMoveAndUndoVisualIntegrity() throws {
        let (model, dir) = makeModel(name: "move-undo")
        defer { try? FileManager.default.removeItem(at: dir) }

        let area = CGSize(width: 1280, height: 800)

        for meta in GameCatalog.allMetadata {
            var chosenGame: PlayableGame?
            var chosenMove: Move?

            for deal in 1...5 {
                let candidate = try #require(GameCatalog.make(id: meta.id, dealNumber: deal))
                if let move = candidate.proposedMoves().first {
                    chosenGame = candidate
                    chosenMove = move
                    break
                } else if candidate.canDealStock() {
                    chosenGame = candidate
                    chosenMove = Move(action: .stockDeal, label: "Deal")
                    break
                }
            }

            let game = try #require(chosenGame, "\(meta.id): no legal move or stock deal in deals 1..5")
            let move = try #require(chosenMove)

            model.installGame(game)
            model.updateTableArea(area)

            let beforeGeom = model.layout(in: area)
            let beforeRects = Dictionary(uniqueKeysWithValues: beforeGeom.cards.map { ($0.cardID, $0.rect) })
            let initialCount = game.state.allCards.count

            #expect(model.accessibilityApply(move), "\(meta.id): failed to apply \(move.action)")
            #expect(model.game.state.allCards.count == initialCount, "\(meta.id): card count changed after move")

            // Verify Metal scene immediately after move: no duplicate card IDs, valid face-up/down slices.
            let afterMoveScene = TableCanvas.buildMetalScene(model: model, area: area)
            let moveRealCards = afterMoveScene.cards.filter { $0.cardID != CardInstance.noCardID }
            #expect(Set(moveRealCards.map(\.cardID)).count == moveRealCards.count,
                    "\(meta.id): duplicate/ghost card IDs after move")

            let stockDealingIDs = Set(model.stockDeal.map(\.cardID))
            let engineCardsAfterMove = Dictionary(uniqueKeysWithValues: model.game.state.allCards.map { ($0.id, $0) })
            for inst in moveRealCards {
                let id = Int(inst.cardID)
                guard !stockDealingIDs.contains(id) else { continue }
                let card = try #require(engineCardsAfterMove[id], "\(meta.id): Metal card \(id) missing from engine")
                let expectedSlice = card.faceUp
                    ? CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank)
                    : CardSliceLayout.backSlice
                #expect(inst.sliceIndex == expectedSlice,
                        "\(meta.id): faceUp mismatch for card \(id) after move")
            }

            // Undo and verify complete visual restoration.
            model.undo()
            #expect(model.game.state.moveCount == 0, "\(meta.id): moveCount not restored after Undo")
            #expect(model.game.state.allCards.count == initialCount, "\(meta.id): card count changed after Undo")

            let afterUndoGeom = model.layout(in: area)
            let afterUndoRects = Dictionary(uniqueKeysWithValues: afterUndoGeom.cards.map { ($0.cardID, $0.rect) })
            #expect(afterUndoRects.count == beforeRects.count, "\(meta.id): visible card frame count mismatch after Undo")
            for (id, oldRect) in beforeRects {
                let restoredRect = try #require(afterUndoRects[id], "\(meta.id): card \(id) missing from layout after Undo")
                #expect(abs(restoredRect.minX - oldRect.minX) < 0.5 && abs(restoredRect.minY - oldRect.minY) < 0.5,
                        "\(meta.id): card \(id) rect \(restoredRect) did not return to \(oldRect) after Undo")
            }

            let afterUndoScene = TableCanvas.buildMetalScene(model: model, area: area)
            let undoRealCards = afterUndoScene.cards.filter { $0.cardID != CardInstance.noCardID }
            #expect(Set(undoRealCards.map(\.cardID)).count == undoRealCards.count,
                    "\(meta.id): duplicate/ghost card IDs after Undo")
            let engineCardsAfterUndo = Dictionary(uniqueKeysWithValues: model.game.state.allCards.map { ($0.id, $0) })
            for inst in undoRealCards {
                let id = Int(inst.cardID)
                let card = try #require(engineCardsAfterUndo[id], "\(meta.id): Metal card \(id) missing after Undo")
                let expectedSlice = card.faceUp
                    ? CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank)
                    : CardSliceLayout.backSlice
                #expect(inst.sliceIndex == expectedSlice,
                        "\(meta.id): faceUp mismatch for card \(id) after Undo")
            }
        }
    }

    // MARK: - 4. Premature victory gating (Spider 8th run, Klondike, FreeCell, Undo/NewDeal cancel, Reduce Motion)

    @Test func spiderEighthRunDefersVictoryCelebrationUntilGatherLands() async throws {
        let (model, dir) = makeModel(name: "spider-win-timing")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.suitGatherPace = 0.25

        let planted = try plantedSpiderWinningRun(variantID: "spider-1")
        model.installGame(planted.game)
        let area = CGSize(width: 1200, height: 800)
        model.updateTableArea(area)

        let geom = model.layout(in: area)
        let ace = try #require(geom.cards.first { $0.cardID == planted.aceID })
        let destSlot = try #require(geom.slots.first { $0.pile == planted.targetColumn })

        model.updateDrag(frame: ace, translation: CGSize(width: 16, height: 8))
        model.endDrag(at: CGPoint(x: destSlot.rect.midX + 12, y: destSlot.rect.maxY - 8), area: area)

        // Immediately after dropping the winning Ace: logical state is won, 8th run is still flying,
        // so the visual celebration (WinOverlay, WinSparkle, Metal cascade) MUST NOT fire yet!
        #expect(model.game.state.won)
        #expect(model.suitGather.count == 13)
        #expect(!model.victoryCelebrationVisible)
        let sceneMidFlight = TableCanvas.buildMetalScene(model: model, area: area)
        #expect(!sceneMidFlight.won)
        #expect(sceneMidFlight.victoryCards.isEmpty)
        #expect(sceneMidFlight.victoryPiles.isEmpty)

        // Wait for the 8th run to finish landing on the 8th foundation.
        var celebrated = false
        for _ in 0..<80 {
            if model.victoryCelebrationVisible {
                celebrated = true
                break
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(celebrated)
        #expect(model.suitGather.isEmpty)

        let sceneAfterLand = TableCanvas.buildMetalScene(model: model, area: area)
        #expect(sceneAfterLand.won)
        #expect(sceneAfterLand.victoryPiles.count == 8)
        #expect(sceneAfterLand.victoryCards.count == 104)
    }

    @Test func klondikeAndFreecellDeferVictoryUntilFinalCardLands() async throws {
        let (model, dir) = makeModel(name: "klondike-freecell-win-timing")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.victoryCelebrationPace = 0.20

        let area = CGSize(width: 1200, height: 800)

        for variantID in ["klondike", "freecell"] {
            let planted = try plantedOneMoveWin(variantID: variantID)
            model.installGame(planted.game)
            model.updateTableArea(area)

            #expect(model.accessibilityApply(planted.winningMove), "\(variantID): failed winning move")

            // Logical win is immediate, but final King is still flying -> celebration deferred!
            #expect(model.game.state.won, "\(variantID): should be logically won")
            #expect(!model.victoryCelebrationVisible, "\(variantID): celebration fired prematurely during flight")
            let midScene = TableCanvas.buildMetalScene(model: model, area: area)
            #expect(!midScene.won, "\(variantID): Metal scene.won fired prematurely")
            #expect(midScene.victoryCards.isEmpty, "\(variantID): Metal cascade started prematurely")

            var celebrated = false
            for _ in 0..<60 {
                if model.victoryCelebrationVisible {
                    celebrated = true
                    break
                }
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(celebrated, "\(variantID): deferred celebration never fired after landing")
            let landedScene = TableCanvas.buildMetalScene(model: model, area: area)
            #expect(landedScene.won, "\(variantID): Metal scene.won should be true after landing")
            #expect(landedScene.victoryCards.count == 52, "\(variantID): expected 52 cascade launchers")
        }
    }

    @Test func newDealAndUndoCancelDeferredVictoryCelebration() async throws {
        let (model, dir) = makeModel(name: "cancel-deferred-win")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.victoryCelebrationPace = 0.25
        model.suitGatherPace = 0.25
        let area = CGSize(width: 1200, height: 800)

        // 1. Cancel via New Deal before Klondike winning card lands.
        let klondike = try plantedOneMoveWin(variantID: "klondike")
        model.installGame(klondike.game)
        model.updateTableArea(area)
        #expect(model.accessibilityApply(klondike.winningMove))
        #expect(model.game.state.won)
        #expect(!model.victoryCelebrationVisible)

        model.newDeal()
        #expect(!model.game.state.won)
        #expect(!model.victoryCelebrationVisible)
        try await Task.sleep(for: .milliseconds(250))
        #expect(!model.victoryCelebrationVisible)
        #expect(!TableCanvas.buildMetalScene(model: model, area: area).won)

        // 2. Cancel via Undo before Spider 8th run lands.
        let spider = try plantedSpiderWinningRun(variantID: "spider-1")
        model.installGame(spider.game)
        model.updateTableArea(area)
        let geom = model.layout(in: area)
        let ace = try #require(geom.cards.first { $0.cardID == spider.aceID })
        let destSlot = try #require(geom.slots.first { $0.pile == spider.targetColumn })
        model.updateDrag(frame: ace, translation: CGSize(width: 16, height: 8))
        model.endDrag(at: CGPoint(x: destSlot.rect.midX + 12, y: destSlot.rect.maxY - 8), area: area)
        #expect(model.game.state.won)
        #expect(!model.victoryCelebrationVisible)

        model.undo()
        #expect(!model.game.state.won)
        #expect(!model.victoryCelebrationVisible)
        try await Task.sleep(for: .milliseconds(250))
        #expect(!model.victoryCelebrationVisible)
        #expect(!TableCanvas.buildMetalScene(model: model, area: area).won)
    }

    @Test func reduceMotionCelebratesImmediatelyWithoutHanging() throws {
        let (model, dir) = makeModel(name: "reduce-motion-win")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.reduceMotionOverride = true
        let area = CGSize(width: 1200, height: 800)

        let klondike = try plantedOneMoveWin(variantID: "klondike")
        model.installGame(klondike.game)
        model.updateTableArea(area)
        #expect(model.accessibilityApply(klondike.winningMove))

        #expect(model.game.state.won)
        #expect(model.victoryCelebrationVisible)
        #expect(TableCanvas.buildMetalScene(model: model, area: area).won)
    }

    // MARK: - 5. Spider 1/2/4-suit K->A gather origin & foundation "A" placeholder fidelity

    @Test func spider124GatherStartsSpreadAndPreservesFoundationAcePlaceholder() throws {
        let (model, dir) = makeModel(name: "spider-124-gather")
        defer { try? FileManager.default.removeItem(at: dir) }
        model.suitGatherPace = 1.0
        let area = CGSize(width: 1200, height: 800)

        for variantID in ["spider-1", "spider-2", "spider-4"] {
            let planted = try plantedSpiderMidGameRun(variantID: variantID)
            model.installGame(planted.game)
            model.updateTableArea(area)

            let foundation = try #require(model.game.layout.foundations.first)
            let beforeGeom = model.layout(in: area)
            let foundationSlot = try #require(beforeGeom.slots.first { $0.pile == foundation })
            let destSlot = try #require(beforeGeom.slots.first { $0.pile == planted.targetColumn })
            let ace = try #require(beforeGeom.cards.first { $0.cardID == planted.aceID })

            model.updateDrag(frame: ace, translation: CGSize(width: 18, height: 10))
            model.endDrag(at: CGPoint(x: destSlot.rect.midX + 14, y: destSlot.rect.maxY - 8), area: area)

            #expect(model.suitGather.count == 13, "\(variantID): expected 13 gathering cards")
            let distinctYs = Set(model.suitGather.map { Int($0.rect.minY.rounded()) })
            #expect(distinctYs.count == 13, "\(variantID): K->A run collapsed instead of starting spread")
            let kingFrame = try #require(model.suitGather.min { $0.index < $1.index })
            #expect(kingFrame.rect.minY > destSlot.rect.minY + 4,
                    "\(variantID): King snapped to column top instead of staying below existing card")

            let expectedCenter = SIMD2<Float>(
                Float(foundationSlot.rect.midX),
                Float(foundationSlot.rect.minY + beforeGeom.metrics.height / 2)
            )
            let duringScene = TableCanvas.buildMetalScene(model: model, area: area)
            #expect(duringScene.slots.contains {
                abs($0.center.x - expectedCenter.x) < 1.5 && abs($0.center.y - expectedCenter.y) < 1.5
            }, "\(variantID): foundation slot disappeared during gather")
            #expect(duringScene.slotGlyphs.contains {
                $0.text == "A" && abs($0.center.x - expectedCenter.x) < 1.5 && abs($0.center.y - expectedCenter.y) < 1.5
            }, "\(variantID): foundation 'A' glyph disappeared during gather")

            model.undo()
            let undoScene = TableCanvas.buildMetalScene(model: model, area: area)
            #expect(undoScene.slots.contains {
                abs($0.center.x - expectedCenter.x) < 1.5 && abs($0.center.y - expectedCenter.y) < 1.5
            }, "\(variantID): foundation slot disappeared after Undo")
            #expect(undoScene.slotGlyphs.contains {
                $0.text == "A" && abs($0.center.x - expectedCenter.x) < 1.5 && abs($0.center.y - expectedCenter.y) < 1.5
            }, "\(variantID): foundation 'A' glyph disappeared after Undo")
        }
    }

    // MARK: - Helpers

    private struct PlantedSpider {
        var game: PlayableGame
        var targetColumn: Int
        var aceID: Int
    }

    private func plantedSpiderMidGameRun(variantID: String) throws -> PlantedSpider {
        var game = try #require(GameCatalog.make(id: variantID, dealNumber: 2))
        for i in game.state.piles.indices {
            game.state.piles[i].cards = []
        }
        let tableau = game.layout.tableau
        var nextID = 1
        var run: [Card] = []
        for rank in Rank.allCases.reversed() where rank != .ace {
            run.append(Card(id: nextID, suit: .spades, rank: rank, faceUp: true))
            nextID += 1
        }
        // Put a blocking card above the King so we verify King does not snap to column top.
        game.state.piles[tableau[0]].cards = [Card(id: 900, suit: .spades, rank: .five, faceUp: true)] + run
        let ace = Card(id: 13, suit: .spades, rank: .ace, faceUp: true)
        game.state.piles[tableau[1]].cards = [ace]
        for col in tableau.dropFirst(2) {
            game.state.piles[col].cards = [Card(id: 1000 + col, suit: .spades, rank: .nine, faceUp: true)]
        }
        game.state.won = false
        game.state.score = 0
        game.state.moveCount = 0
        return PlantedSpider(game: game, targetColumn: tableau[0], aceID: ace.id)
    }

    private func plantedSpiderWinningRun(variantID: String) throws -> PlantedSpider {
        var game = try #require(GameCatalog.make(id: variantID, dealNumber: 2))
        for i in game.state.piles.indices {
            game.state.piles[i].cards = []
        }
        var nextID = 1
        // Fill first 7 foundations with complete K->A runs (91 cards).
        for f in game.layout.foundations.prefix(7) {
            var stack: [Card] = []
            for rank in Rank.allCases.reversed() {
                stack.append(Card(id: nextID, suit: .spades, rank: rank, faceUp: true))
                nextID += 1
            }
            game.state.piles[f].cards = stack
        }
        // 8th run: K..2 on tableau[0], Ace on tableau[1].
        let tableau = game.layout.tableau
        var run: [Card] = []
        for rank in Rank.allCases.reversed() where rank != .ace {
            run.append(Card(id: nextID, suit: .spades, rank: rank, faceUp: true))
            nextID += 1
        }
        game.state.piles[tableau[0]].cards = run
        let ace = Card(id: nextID, suit: .spades, rank: .ace, faceUp: true)
        game.state.piles[tableau[1]].cards = [ace]
        game.state.won = false
        game.state.score = 7 * 13
        game.state.moveCount = 7
        return PlantedSpider(game: game, targetColumn: tableau[0], aceID: ace.id)
    }

    private struct PlantedOneMoveWin {
        var game: PlayableGame
        var winningMove: Move
    }

    private func plantedOneMoveWin(variantID: String) throws -> PlantedOneMoveWin {
        var game = try #require(GameCatalog.make(id: variantID, dealNumber: 1))
        for i in game.state.piles.indices {
            game.state.piles[i].cards = []
        }
        let foundations = game.layout.foundations
        let tableau = game.layout.tableau
        var nextID = 1
        for (idx, f) in foundations.enumerated() {
            let suit = Suit.allCases[idx % Suit.allCases.count]
            let ranks = idx == foundations.count - 1
                ? Array(Rank.allCases.dropLast()) // A..Q on last foundation
                : Rank.allCases
            game.state.piles[f].cards = ranks.map { rank in
                defer { nextID += 1 }
                return Card(id: nextID, suit: suit, rank: rank, faceUp: true)
            }
        }
        let lastSuit = Suit.allCases[(foundations.count - 1) % Suit.allCases.count]
        let lastKing = Card(id: nextID, suit: lastSuit, rank: .king, faceUp: true)
        game.state.piles[tableau[0]].cards = [lastKing]
        game.state.won = false
        game.state.moveCount = 51
        let move = Move(action: .transfer(from: tableau[0], to: foundations[foundations.count - 1], count: 1), label: "Win")
        return PlantedOneMoveWin(game: game, winningMove: move)
    }
}

