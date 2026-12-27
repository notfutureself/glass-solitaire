# Accessibility

Source: `Sources/GlassSolitaireApp/TableAccessibility.swift`, plus accessibility labels across the SwiftUI views.

## VoiceOver on the table

The Metal table exposes its cards and empty slots as accessibility elements with labels and actions.

### Labels

`TableAccessibilityCopy` builds labels in the interface language:

- Card: name (or "Face-down card"), pile title, position in the pile when the pile has more than one card, and "Selected" while selected. Example: "Seven of Hearts, Column 3, card 2 of 5".
- Slot: pile title plus "empty" or the card count. Example: "Foundation 2, empty".
- Pile titles come from `PileTitle.localized(_:language:)`.

### Actions

`TableCardAccessibilityActions` adds the button trait and actions to a resting card:

- Default action (VO-Space), `accessibilityActivate(card:)`: deals from the stock when the card is on the stock (except Pyramid), drops the current selection when it fits, deselects the selected card, auto-moves the card when a double click would move it, otherwise selects it. When nothing applies it announces the blocked reason.
- Named actions, listed only when they apply: Auto-move, Select / Deselect, Drop here.

`TableSlotAccessibilityActions` does the same for an empty slot. The default action deals from an empty stock or drops the selection. In Pyramid, a selected pyramid card can pair with the stock's top card. The named action is Deal from Stock on the stock, otherwise Drop here, and a drop target gets an accessibility hint.

`accessibilityNamedAction(_:enabled:perform:)` adds a named action only when it is enabled.

Outcomes are `TableAccessibilityOutcome`: `dealtStock`, `dropped`, `autoMoved`, `selected`, `deselected`, `blocked`.

All moves go through `AppModel.accessibilityApply(_:)`, so VoiceOver follows the same rules and animations as the pointer.

## Announcements

`announceForAccessibility(_:)` posts `AccessibilityNotification.Announcement` and stores `lastAccessibilityAnnouncement` for tests. `announceVictoryForAccessibility()` announces the win title and detail when the celebration appears. Blocked actions announce why nothing changed.

## Keyboard

Every game command is reachable from the menu bar with a shortcut; see [interface.md](interface.md). `H` shows a hint and Space deals from the stock. `⌘F` focuses the sidebar search, and the deal number field can be focused from Game > Deal Number. `SidebarSearchFocus` returns keyboard focus from the search field to the table when a click lands outside it. `GameWindows.installKeyMonitor()` handles `⌘?` for Help across keyboard layouts.

## Reduce Motion

Reduce Motion is read from `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` or the SwiftUI `accessibilityReduceMotion` environment:

- `CardMotionEngine` snaps cards to their places instead of flying them, skips flight arcs, and turns flips instantly.
- The opening deal does not fly (`dealAnimationArmed` is false), and `estimatedDealAnimationDuration()` returns 0.55 s.
- The victory celebration appears without waiting for flights, and the suit rain becomes a still ring (`TableAccessibilityCopy.animatesVictoryRain(reduceMotion:)`).
- The solvable-deal search indicator keeps its icons still.

Tests can pin Reduce Motion with `reduceMotionOverride` on `AppModel` and `setReduceMotionForTesting(_:)` on `CardMotionEngine`.

## Tests

`Tests/GlassSolitaireAppTests/Audit1AccessibilityMenuTests.swift`, `SidebarGameRowAccessibilityTests.swift`, and accessibility checks inside `InterfaceRoundTests.swift` and the v1.1.x regression suites.
