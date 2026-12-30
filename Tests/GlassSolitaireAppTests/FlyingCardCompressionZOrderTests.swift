import AppKit
import SwiftUI
import simd
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// Double Russian Solitaire, deal 3, a tall compressed column (31 cards) whose bottom card
/// is the 2♠. Double-clicking it flies it up to the spade foundation while the column
/// expands (auto-fit spacing). The cards left in that column slide inside their own pile;
/// before the fix they were treated as flights and painted over the flying 2♠.
@Suite struct FlyingCardCompressionZOrderTests {
    static let area = CGSize(width: 1180, height: 760)

    @MainActor
    static func prepared() throws -> (AppModel, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-flying-z-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let model = AppModel(storeDirectory: dir)
        model.cancelSolverSearch()
        model.reduceMotionOverride = false
        model.installGame(try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 3)))
        model.updateTableArea(area)
        var rng = UInt64(868 * 7919 + 17)
        for _ in 0..<21 {
            let moves = model.legalMoves
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            _ = model.accessibilityApply(moves[Int(rng >> 33) % moves.count])
            model.clearFlight()
        }
        return (model, dir)
    }

    static func painted(_ cards: [CardInstance]) -> [CardInstance] {
        cards.filter { ($0.flags & CardInstance.movingPassMask) == 0 } + cards.filter { ($0.flags & CardInstance.movingPassMask) != 0 }
    }

    /// Cards painted after `id` whose rectangle overlaps it.
    static func covering(_ id: Int, in out: [CardInstance]) -> [Int32] {
        let painted = painted(out)
        guard let c = out.first(where: { Int($0.cardID) == id }),
              let idx = painted.firstIndex(where: { Int($0.cardID) == id }) else { return [] }
        var result: [Int32] = []
        for (j, o) in painted.enumerated() where j > idx && o.cardID != c.cardID && o.cardID != CardInstance.noCardID {
            if abs(o.center.x - c.center.x) < (c.size.x + o.size.x) * 0.5,
               abs(o.center.y - c.center.y) < (c.size.y + o.size.y) * 0.5 {
                result.append(o.cardID)
            }
        }
        return result
    }

    @MainActor
    @Test func doubleClickFlightStaysAboveCompressedColumn() async throws {
        let (model, dir) = try Self.prepared()
        defer { try? FileManager.default.removeItem(at: dir) }
        let pile = model.game.layout.tableau[8]
        let column = model.game.state.piles[pile].cards
        let last = try #require(column.last)
        #expect(last.rank == .two && last.suit == .spades)
        #expect(column.count > 20)
        let frame = try #require(model.layout(in: Self.area).cards.first { $0.cardID == last.id })

        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var time: CFTimeInterval = 1
        for _ in 0..<200 { time += 1.0 / 60; _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: Self.area), at: time) }

        let before = model.game.state
        model.doubleClick(.card(frame))
        #expect(model.game.state != before)

        var framesInFlight = 0
        var failures: [String] = []
        for i in 0..<34 {
            try await Task.sleep(for: .milliseconds(12))
            time += 1.0 / 60
            let out = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: Self.area), at: time)
            guard let c = out.first(where: { Int($0.cardID) == last.id }) else { continue }
            let moving = (c.flags & CardInstance.movingPassMask) != 0
            if moving { framesInFlight += 1 }
            let covering = Self.covering(last.id, in: out)
            if moving && !covering.isEmpty {
                failures.append("frame \(i): \(covering)")
            }
        }
        #expect(framesInFlight > 10)
        #expect(failures.isEmpty, "flying 2♠ painted under \(failures)")
    }

    @MainActor
    @Test func undoOfFoundationMoveStaysAboveCompressedColumn() async throws {
        let (model, dir) = try Self.prepared()
        defer { try? FileManager.default.removeItem(at: dir) }
        let pile = model.game.layout.tableau[8]
        let last = try #require(model.game.state.piles[pile].cards.last)
        let frame = try #require(model.layout(in: Self.area).cards.first { $0.cardID == last.id })
        let engine = CardMotionEngine()
        engine.setReduceMotionForTesting(false)
        var time: CFTimeInterval = 1
        for _ in 0..<200 { time += 1.0 / 60; _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: Self.area), at: time) }
        model.doubleClick(.card(frame))
        for _ in 0..<90 { time += 1.0 / 60; _ = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: Self.area), at: time) }
        model.undo()
        var failures: [String] = []
        var movingFrames = 0
        for i in 0..<34 {
            try await Task.sleep(for: .milliseconds(12))
            time += 1.0 / 60
            let out = engine.step(scene: TableCanvas.buildMetalScene(model: model, area: Self.area), at: time)
            guard let c = out.first(where: { Int($0.cardID) == last.id }) else { continue }
            if (c.flags & CardInstance.movingPassMask) != 0 {
                movingFrames += 1
                let covering = Self.covering(last.id, in: out)
                if !covering.isEmpty { failures.append("frame \(i): \(covering)") }
            }
        }
        #expect(movingFrames > 5)
        #expect(failures.isEmpty, "undo flight painted under \(failures)")
    }
}

@Suite struct TallColumnBehaviorSettingsTests {
    @MainActor
    static func model() throws -> (AppModel, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gs-tall-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let model = AppModel(storeDirectory: dir)
        model.cancelSolverSearch()
        return (model, dir)
    }

    @MainActor
    @Test func defaultShrinksAndFixedSpacingKeepsNaturalHeight() throws {
        let (model, dir) = try Self.model()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(model.profile.tallColumnBehavior == .shrinkToFit)
        let area = CGSize(width: 1180, height: 760)
        model.installGame(try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 3)))
        model.updateTableArea(area)
        var rng = UInt64(868 * 7919 + 17)
        for _ in 0..<21 {
            let moves = model.legalMoves
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            _ = model.accessibilityApply(moves[Int(rng >> 33) % moves.count])
            model.clearFlight()
        }
        let shrunk = model.layout(in: area)
        #expect(shrunk.size.height <= area.height + 1)

        model.setTallColumnBehavior(.fixedSpacingScroll)
        let fixed = model.layout(in: area)
        #expect(fixed.size.height > area.height + 1)

        model.setTallColumnBehavior(.shrinkToFit)
        let again = model.layout(in: area)
        #expect(abs(again.size.height - shrunk.size.height) < 0.5)
    }

    @MainActor
    @Test func preferencePersistsAndDecodesDefault() throws {
        let (model, dir) = try Self.model()
        defer { try? FileManager.default.removeItem(at: dir) }
        model.setTallColumnBehavior(.fixedSpacingScroll)
        let reloaded = AppModel(storeDirectory: dir)
        #expect(reloaded.profile.tallColumnBehavior == .fixedSpacingScroll)

        let encoded = try JSONEncoder().encode(PlayerProfile())
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "tallColumnBehavior")
        let legacy = try JSONDecoder().decode(PlayerProfile.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(legacy.tallColumnBehavior == .shrinkToFit)
    }

    @MainActor
    @Test func titlesAreLocalized() throws {
        let (model, dir) = try Self.model()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(!model.text("settings.tallColumns").isEmpty)
        #expect(model.text("settings.tallColumns") != "settings.tallColumns")
        #expect(model.tallColumnBehaviorTitle(.shrinkToFit) != model.tallColumnBehaviorTitle(.fixedSpacingScroll))
    }
}
