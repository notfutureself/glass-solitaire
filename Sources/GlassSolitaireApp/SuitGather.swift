import CoreGraphics
import Foundation
import GlassSolitaireEngine

/// A completed Spider suit leaves the column as one pile. The rules move the
/// thirteen cards at once. The table still has to show them gathering.
enum SuitGatherPlan {
    struct Removal: Equatable {
        var column: Int
        var foundation: Int
        var cards: [Card]
    }

    /// Foundations that just received a King-to-Ace suit, and the column that suit left.
    static func removals(before: GameState, after: GameState, layout: LayoutMap, move: Move) -> [Removal] {
        var found: [Removal] = []
        for foundation in layout.foundations {
            guard before.piles.indices.contains(foundation), after.piles.indices.contains(foundation) else { continue }
            let previous = Set(before.piles[foundation].cards.map(\.id))
            let added = after.piles[foundation].cards.filter { !previous.contains($0.id) }
            guard added.count == 13, RulePrimitives.isCompleteSuit(added) else { continue }
            guard let column = column(holding: added, before: before, after: after, layout: layout, move: move) else { continue }
            found.append(Removal(column: column, foundation: foundation, cards: added))
        }
        return found
    }

    private static func column(
        holding cards: [Card],
        before: GameState,
        after: GameState,
        layout: LayoutMap,
        move: Move
    ) -> Int? {
        let ids = Set(cards.map(\.id))
        if case .transfer(_, let to, _) = move.action, layout.tableau.contains(to) {
            return to
        }
        for column in layout.tableau {
            guard before.piles.indices.contains(column), after.piles.indices.contains(column) else { continue }
            let afterIDs = Set(after.piles[column].cards.map(\.id))
            guard ids.isDisjoint(with: afterIDs) else { continue }
            let beforeIDs = Set(before.piles[column].cards.map(\.id))
            if !ids.isDisjoint(with: beforeIDs) {
                return column
            }
        }
        return nil
    }
}
