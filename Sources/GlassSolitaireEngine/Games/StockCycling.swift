import Foundation

/// Shared stock and waste turning for games that draw onto a waste pile.
enum StockCycling {
    static func canDraw(talonCount: Int, wasteCount: Int, round: Int, maxRounds: Int) -> Bool {
        if talonCount > 0 {
            return true
        }
        return wasteCount > 0 && (maxRounds < 0 || round < maxRounds)
    }

    static func draw(
        state: inout GameState,
        talon: Int,
        waste: Int,
        count: Int,
        keepTalonTopFaceUp: Bool
    ) {
        if !state.piles[talon].cards.isEmpty {
            let draws = min(count, state.piles[talon].cards.count)
            for _ in 0..<draws {
                var card = state.piles[talon].cards.removeLast()
                card.faceUp = true
                state.piles[waste].cards.append(card)
            }
        } else {
            while !state.piles[waste].cards.isEmpty {
                var card = state.piles[waste].cards.removeLast()
                card.faceUp = false
                state.piles[talon].cards.append(card)
            }
            state.round = DealNumberLimits.incremented(state.round)
        }
        if keepTalonTopFaceUp, let top = state.piles[talon].cards.indices.last {
            state.piles[talon].cards[top].faceUp = true
        }
    }
}
