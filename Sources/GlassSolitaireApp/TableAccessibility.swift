import Accessibility
import Foundation
import SwiftUI
import GlassSolitaireEngine

/// What a VoiceOver action on the table did. Tests read it; the table uses it to decide announcements.
enum TableAccessibilityOutcome: Equatable {
    /// Drew from the stock (or turned the waste back).
    case dealtStock
    /// Moved the selected cards onto this pile.
    case dropped
    /// Moved the card on its own, the same way a double click does.
    case autoMoved
    case selected
    case deselected
    /// Nothing changed. The reason is announced.
    case blocked
}

/// Pure rules for the table's accessibility copy: labels with pile context, and whether the
/// victory suit rain may animate. Kept free of views so tests can check them directly.
enum TableAccessibilityCopy {
    /// The suit rain loops at 120 Hz, so Reduce Motion replaces it with a still ring of suits.
    static func animatesVictoryRain(reduceMotion: Bool) -> Bool {
        !reduceMotion
    }

    static func pileTitle(_ pile: Pile, language: CatalogLanguage) -> String {
        PileTitle.localized(pile.label, language: language)
    }

    /// "Seven of Hearts, Column 3, card 2 of 5" (plus "Selected" while it is the selection).
    static func cardLabel(
        card: Card,
        pile: Pile,
        index: Int,
        selected: Bool,
        language: CatalogLanguage
    ) -> String {
        var parts: [String] = []
        parts.append(card.faceUp ? card.named(language) : StringCatalog.text("card.faceDown", language))
        parts.append(pileTitle(pile, language: language))
        if pile.cards.count > 1, pile.cards.indices.contains(index) {
            parts.append(StringCatalog.format("a11y.pilePosition", language, index + 1, pile.cards.count))
        }
        if selected {
            parts.append(StringCatalog.text("a11y.selected", language))
        }
        return parts.joined(separator: ", ")
    }

    /// "Foundation 2, empty" or "Stock, 24 cards".
    static func slotLabel(pile: Pile, language: CatalogLanguage) -> String {
        var parts = [pileTitle(pile, language: language)]
        if pile.cards.isEmpty {
            parts.append(StringCatalog.text("a11y.empty", language))
        } else {
            parts.append(StringCatalog.format("a11y.cardCount", language, pile.cards.count))
        }
        return parts.joined(separator: ", ")
    }

    static func actionName(_ key: String, language: CatalogLanguage) -> String {
        StringCatalog.text(key, language)
    }
}

extension AppModel {
    /// Speaks a table message that did not move the VoiceOver focus.
    func announceForAccessibility(_ message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lastAccessibilityAnnouncement = trimmed
        AccessibilityNotification.Announcement(trimmed).post()
    }

    func announceVictoryForAccessibility() {
        announceForAccessibility("\(text("win.title")). \(winDetail())")
    }

    private func accessibilityPile(_ hit: TableHit) -> Pile? {
        let piles = game.state.piles
        guard piles.indices.contains(hit.pile) else { return nil }
        return piles[hit.pile]
    }

    private func accessibilityIsStock(_ hit: TableHit) -> Bool {
        accessibilityPile(hit)?.kind == .talon
    }

    /// True when the current selection can legally land on this pile.
    func accessibilityCanDrop(on hit: TableHit) -> Bool {
        guard let selection else { return false }
        return accessibilityMove(from: selection, to: hit) != nil
    }

    /// True when this card (or run) can be picked up, the same test a click uses.
    func accessibilityCanSelect(_ frame: CardFrame) -> Bool {
        guard !isReplaying, !game.state.won else { return false }
        return accessibilitySelection(for: .card(frame)) != nil
    }

    /// True when the card is part of the current selection.
    func accessibilityIsSelected(_ frame: CardFrame) -> Bool {
        isSelected(pile: frame.pile, index: frame.index)
    }

    /// True when a double click on this card would move it.
    func accessibilityCanAutoMove(_ frame: CardFrame) -> Bool {
        guard !isReplaying, !game.state.won else { return false }
        guard let move = accessibilityPreferredDoubleClick(.card(frame)) else { return false }
        if case .stockDeal = move.action { return false }
        return game.isLegal(move)
    }

    private func blockedOutcome(_ key: String = "a11y.blocked") -> TableAccessibilityOutcome {
        announceForAccessibility(text(key))
        return .blocked
    }

    /// Default VoiceOver action (VO-Space) on a card.
    /// Stock: deal. A selection that fits here: drop. Otherwise auto-move, else select.
    @discardableResult
    func accessibilityActivate(card frame: CardFrame) -> TableAccessibilityOutcome {
        guard !isReplaying, !game.state.won else { return .blocked }
        let hit = TableHit.card(frame)
        if accessibilityIsStock(hit), game.metadata.id != "pyramid" {
            return accessibilityDealStock()
        }
        if let selection {
            if accessibilityIsSelected(frame), selection.pile == frame.pile, selection.index == frame.index {
                self.selection = nil
                return .deselected
            }
            if let move = accessibilityMove(from: selection, to: hit) {
                return accessibilityApply(move) ? .dropped : blockedOutcome()
            }
        }
        if accessibilityCanAutoMove(frame) {
            return accessibilityAutoMove(card: frame)
        }
        if accessibilityCanSelect(frame) {
            return accessibilitySelect(card: frame)
        }
        if accessibilityIsStock(hit) {
            return accessibilityDealStock()
        }
        return blockedOutcome()
    }

    /// Default VoiceOver action on an empty slot: deal from an empty stock, otherwise drop the selection.
    @discardableResult
    func accessibilityActivate(slot: SlotFrame) -> TableAccessibilityOutcome {
        guard !isReplaying, !game.state.won else { return .blocked }
        let hit = TableHit.slot(slot)
        if accessibilityIsStock(hit) {
            // Pyramid: a selected pyramid card can pair with the stock's top card; otherwise deal.
            if game.metadata.id == "pyramid", selection != nil, accessibilityCanDrop(on: hit) {
                return accessibilityDrop(on: hit)
            }
            return accessibilityDealStock()
        }
        guard selection != nil else { return blockedOutcome("a11y.noSelection") }
        return accessibilityDrop(on: hit)
    }

    @discardableResult
    func accessibilityDealStock() -> TableAccessibilityOutcome {
        guard canDealStock else { return blockedOutcome() }
        dealStock()
        return .dealtStock
    }

    @discardableResult
    func accessibilitySelect(card frame: CardFrame) -> TableAccessibilityOutcome {
        guard accessibilityCanSelect(frame), let next = accessibilitySelection(for: .card(frame)) else {
            return blockedOutcome()
        }
        if selection == next {
            selection = nil
            return .deselected
        }
        selection = next
        return .selected
    }

    @discardableResult
    func accessibilityAutoMove(card frame: CardFrame) -> TableAccessibilityOutcome {
        guard accessibilityCanAutoMove(frame), let move = accessibilityPreferredDoubleClick(.card(frame)) else {
            return blockedOutcome()
        }
        return accessibilityApply(move) ? .autoMoved : blockedOutcome()
    }

    @discardableResult
    func accessibilityDrop(on hit: TableHit) -> TableAccessibilityOutcome {
        guard !isReplaying, !game.state.won else { return .blocked }
        guard let selection else { return blockedOutcome("a11y.noSelection") }
        guard let move = accessibilityMove(from: selection, to: hit) else { return blockedOutcome() }
        return accessibilityApply(move) ? .dropped : blockedOutcome()
    }
}

/// VoiceOver actions for one resting card. The default action (VO-Space) plays; the rotor lists
/// Auto-move, Select / Deselect and Drop here when they apply.
struct TableCardAccessibilityActions: ViewModifier {
    var model: AppModel
    var frame: CardFrame
    var enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            let language = model.catalogLanguage
            let hit = TableHit.card(frame)
            let isStock = model.game.state.piles.indices.contains(frame.pile)
                && model.game.state.piles[frame.pile].kind == .talon
            content
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    model.accessibilityActivate(card: frame)
                }
                .accessibilityNamedAction(
                    TableAccessibilityCopy.actionName("a11y.action.autoMove", language: language),
                    enabled: !isStock && model.accessibilityCanAutoMove(frame)
                ) {
                    model.accessibilityAutoMove(card: frame)
                }
                .accessibilityNamedAction(
                    TableAccessibilityCopy.actionName(
                        model.accessibilityIsSelected(frame) ? "a11y.action.deselect" : "a11y.action.select",
                        language: language
                    ),
                    enabled: model.accessibilityCanSelect(frame)
                ) {
                    model.accessibilitySelect(card: frame)
                }
                .accessibilityNamedAction(
                    TableAccessibilityCopy.actionName("a11y.action.dropHere", language: language),
                    enabled: model.selection != nil && !model.accessibilityIsSelected(frame) && model.accessibilityCanDrop(on: hit)
                ) {
                    model.accessibilityDrop(on: hit)
                }
        } else {
            content
                .accessibilityLabel(Text(""))
                .accessibilityHidden(true)
        }
    }
}

/// VoiceOver actions for an empty pile slot.
struct TableSlotAccessibilityActions: ViewModifier {
    var model: AppModel
    var slot: SlotFrame

    func body(content: Content) -> some View {
        let language = model.catalogLanguage
        let hit = TableHit.slot(slot)
        let isStock = model.game.state.piles.indices.contains(slot.pile)
            && model.game.state.piles[slot.pile].kind == .talon
        content
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                model.accessibilityActivate(slot: slot)
            }
            .accessibilityNamedAction(
                TableAccessibilityCopy.actionName(isStock ? "menu.dealFromStock" : "a11y.action.dropHere", language: language),
                enabled: isStock ? model.canDealStock : (model.selection != nil && model.accessibilityCanDrop(on: hit))
            ) {
                if isStock {
                    model.accessibilityDealStock()
                } else {
                    model.accessibilityDrop(on: hit)
                }
            }
            .accessibilityHint(
                !isStock && model.accessibilityCanDrop(on: hit)
                    ? TableAccessibilityCopy.actionName("a11y.dropTarget", language: language)
                    : ""
            )
    }
}

extension View {
    @ViewBuilder
    func accessibilityNamedAction(_ name: String, enabled: Bool, perform: @escaping () -> Void) -> some View {
        if enabled {
            accessibilityAction(named: Text(name), perform)
        } else {
            self
        }
    }
}
