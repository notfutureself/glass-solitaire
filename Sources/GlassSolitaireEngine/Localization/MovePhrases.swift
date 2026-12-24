import Foundation

/// Turns a move into the sentence shown by Hint. The stored label stays English so a saved game does not change.
public enum MovePhrases {
    public static func describe(_ move: Move, state: GameState, language: CatalogLanguage) -> String {
        switch move.action {
        case .stockDeal:
            return StringCatalog.text(stockKey(move.label), language)
        case .transfer(let from, let to, let count):
            return transfer(from: from, to: to, count: count, label: move.label, state: state, language: language)
        case .pairRemove(let first, let second):
            guard let left = top(first, state), let right = top(second, state) else { return move.label }
            return StringCatalog.format("hint.pair", language, left.named(language), right.named(language))
        case .singleRemove(let pile):
            guard let card = top(pile, state) else { return move.label }
            if move.label.hasPrefix("Remove the King") {
                return StringCatalog.format("hint.removeKing", language, card.suit.localizedName(language))
            }
            return StringCatalog.format("hint.discard", language, card.named(language))
        case .accordion(let from, let to):
            guard state.piles.indices.contains(AccordionGame.rowIndex) else { return move.label }
            let row = state.piles[AccordionGame.rowIndex].cards
            guard row.indices.contains(from), row.indices.contains(to) else { return move.label }
            return StringCatalog.format(
                "hint.moveOnto",
                language,
                row[from].named(language),
                row[to].named(language)
            )
        }
    }

    private static func transfer(
        from: Int,
        to: Int,
        count: Int,
        label: String,
        state: GameState,
        language: CatalogLanguage
    ) -> String {
        guard state.piles.indices.contains(from), state.piles.indices.contains(to) else { return label }
        let moving = state.piles[from].suffix(count)
        guard moving.count == count, let card = moving.first else { return label }
        let destination = state.piles[to]
        if count == 1 {
            if label.hasPrefix("Play "), let top = destination.top {
                return StringCatalog.format("hint.playOnto", language, card.named(language), top.named(language))
            }
            if destination.kind == .foundation || destination.top == nil {
                return StringCatalog.format(
                    "hint.moveTo",
                    language,
                    card.named(language),
                    PileTitle.localized(destination.label, language: language)
                )
            }
            if let top = destination.top {
                return StringCatalog.format("hint.moveOnto", language, card.named(language), top.named(language))
            }
        }
        // Name the first card of the moved group, so in games such as Yukon the player knows
        // where inside the column the group starts.
        if let top = destination.top {
            return StringCatalog.format("hint.moveCountOnto", language, card.named(language), count, top.named(language))
        }
        return StringCatalog.format(
            "hint.moveCountTo",
            language,
            card.named(language),
            count,
            PileTitle.localized(destination.label, language: language)
        )
    }

    private static func top(_ pile: Int, _ state: GameState) -> Card? {
        guard state.piles.indices.contains(pile) else { return nil }
        return state.piles[pile].top
    }

    private static func stockKey(_ label: String) -> String {
        switch label {
        case "Turn the waste": "hint.turnWaste"
        case "Deal a card": "hint.dealCard"
        case "Deal a row": "hint.dealRow"
        default: "hint.dealStock"
        }
    }
}
