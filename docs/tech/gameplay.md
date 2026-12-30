# Gameplay and app model

Source: `Sources/GlassSolitaireApp/AppModel.swift`, with extensions in `SolverModel.swift`, `SolvableDealModel.swift`, `SolverDealTransfer.swift`, `MoveHistoryView.swift`, `DiagnosticsExport.swift`, and `TableAccessibility.swift`.

`AppModel` is the main-actor observable model of the running app. `AppRuntime.model` (`GlassSolitaireApp.swift`) is the single instance shared by the game window, Settings, Help, and App Intents. It owns the current `PlayableGame`, the `PlayerProfile`, the asset library, selection and drag state, motion state, and the presentation flags for sheets and popovers.

The rules themselves are in [game-catalog.md](game-catalog.md). Saving is in [persistence.md](persistence.md).

## Deals

| Request | Entry point | Behavior |
| --- | --- | --- |
| New Deal (`⌘N`) | `requestNewDeal()` | Asks first when `shouldConfirmDealReplacement` is true (moves played and not won), then `newDeal()` deals the next number. At the top of the range the same number is dealt again. |
| New Deal Immediately (`⌃⌘N`) | `newDeal()` | Skips the confirmation. |
| Restart Deal (`⌘R`) | `requestRestartDeal()` | Same confirmation, then `restartDeal()` deals the same number again. |
| Deal number field, Previous / Next (`⌥⌘[`, `⌥⌘]`) | `commitDealField()`, `stepDeal(by:)` | Asks first when `shouldConfirmDealReplacement` is true (`dealNumber(number)`), then loads a typed number between `minimumDealNumber` and `maximumDealNumber`. Invalid text restores the current number, and Cancel puts the current number back in the field. |
| Surprise Me (`⇧⌘N`) | `requestSurpriseMe()` | Same confirmation, then `surpriseMe()` opens another catalog game. |
| New Solvable Deal (`⌥⌘N`) | `requestNewSolvableDeal()` | Same confirmation. See [engine-and-solvers.md](engine-and-solvers.md). |
| Won card's New Deal | `newDealFromWinCard()` | Starts the next deal without prompting. |

The confirmation alert lives in `ContentView` (`GlassSolitaireApp.swift`). `pendingDealConfirmation` records which action waits, and `confirmPendingDealAction()` or `cancelPendingDealAction()` finishes it. Each `PendingDealConfirmation` case has its own message: `deal.confirm.newDeal.message` (the only one that mentions `⌃⌘N`, because only New Deal Immediately skips the confirmation), `deal.confirm.restartDeal.message`, `deal.confirm.newSolvableDeal.message`, `deal.confirm.randomGame.message`, `deal.confirm.dealNumber.message`, and `deal.confirm.returnToPrevious.message`.

Switching games: `selectGame(_:)` parks the current deal with `parkCurrentDeal()` and opens the chosen game at its remembered deal number. If the chosen game is the parked one, it returns to that parked deal instead. `returnToPreviousGame()` (`⌘[`), and selecting the parked game in the list, restores the parked deal with its cards, undo stack, and time; when the current deal is in progress, both ask first (`returnToPrevious`), because going back ends the current deal. Switching to any other game does not ask, because it parks the current deal. A ruleset change swaps `game` inside a transaction with animations disabled, because the old slot views would otherwise index the new, shorter pile array.

`beginFreshDeal()` resets the per-deal state (timer, selection, hints, motion, recorded sounds), increments `dealSerial`, saves, plays the deal sound sized to `estimatedDealAnimationDuration()`, and shows the Current Game sidebar page.

`closeDeal()` records the result when a deal is left: a win through `recordWinIfNeeded()`, otherwise an abandon through `abandonIfNeeded()`. `SessionBookkeeping.recordIfNeeded` counts a deal once, and a deal with no moves that was not won is not counted as played.

## Pointer input

`TablePointerRouter` and `TableCanvasAnchor` (`TablePointer.swift`) deliver presses in canvas coordinates, because a SwiftUI gesture inside the scrolled column is shifted by the sidebar width.

- `pointerDown(at:clickCount:)` records the hit from `TableGeometry.hit`. A second click calls `doubleClick(_:)`.
- `pointerDragged(to:)` starts a drag after 6 pt of movement when `canDrag(_:)` is true, which asks `game.canPickUp(pile:at:)`.
- `pointerUp(at:)` ends a drag with `endDrag(at:area:)`, or passes a tap to `receiveTap(_:)`.
- Stock and talon deals run on the first click (`dealsImmediately(_:)`). Other taps wait for the system double-click interval (`scheduleClick(_:)`), so a second tap can auto-move.
- `handleClick(_:)` deals from the stock, drops the current selection when the clicked pile accepts it, plays a single-card removal on click, otherwise selects or deselects, and clears the selection on empty space.
- `doubleClick(_:)` plays `accessibilityPreferredDoubleClick(_:)` when it is legal, governed by `profile.doubleClickAssist` (`DoubleClickAssistMode`, Settings > Play and Game menu): `anyValidMove` (default — foundation move for a top card, removal, waste move, Accordion join, or the only legal move), `foundationsOnly` (only moves targeting a foundation pile), or `off` (double-click does not move cards). A card the rules will not let the player lift never plays on a double click.
- `endDrag(at:area:)` looks for a legal drop under the release point with a small slop. `commitDrag(_:visuals:)` keeps the release position for one frame and eases the cards into the slot. Otherwise `returnHome(ids:selection:)` sends them back.

Every committed move goes through `accessibilityApply(_:)`, which probes the move on a copy, plays it with `game.apply(_:)`, and starts the matching animation. VoiceOver, App Intents, and auto-complete use the same path, so legality is decided in one place.

## Undo, redo, hints, auto-complete

- `undo()` (`⌘Z`) and `redo()` (`⇧⌘Z`) restore checkpoints and animate the cards that changed with `playOverlapFlightReturningLayout`. A rapid burst (under 0.16 s between presses) is detected so repeated presses stay smooth. Undo and redo play sounds; see [audio.md](audio.md).
- `showHint()` (`H`) cycles through the distinct ranked hints, one per press, and shows `hintCycleIndicator` ("1/3") when there is more than one. With no hint it suggests dealing from the stock when that is possible. When Solver as Hint is on, it follows the stored solver route instead (`solverHintMove()`).
- `autoComplete()` (`⇧⌘A`) computes the safe finishing moves on a copy, undoes them there, then replays them one by one every `TableMotion.replayStep` (0.38 s) while `isReplaying` is true. With nothing to finish it shows a status message.
- When `profile.automaticAutoComplete` is enabled (default off, Settings > Play and Game menu), `recordApplied(_:flightDuration:placedByDrag:)` schedules `startAutomaticAutoCompleteIfReady()` after a player's forward move settles, advancing any safe foundation moves automatically. `undo()` and `redo()` set `suppressAutomaticAutoComplete = true` and cancel pending auto-complete so an undone card is never immediately sent back to a foundation; the next player forward move clears the suppression.
- `dealStock()` (Space) plays the stock deal move.

Status messages (`showStatus(_:)`) stay for `standardStatusLifetime` (6 s).

## Motion

`TableMotion` holds the durations: flight 0.52 s, flip 0.24 s, settle 0.36 s, fade 0.50 s, reflow 0.60 s, replay step 0.38 s.

- Overlap flight: moved cards fly above the resting cards and cover them. `CardStacking` sets the z order for flying and held cards.
- Stock draw: `wasteDraw(before:after:layoutBefore:)` detects cards leaving the stock, and `startStockDeal(_:)` flies them to the waste, flipping face-up cards in mid-air.
- Spider suit removal: `SuitGatherPlan` (`SuitGather.swift`) finds the thirteen cards that left a column, and `startSuitGather(_:visuals:)` shows them gathering before they fly to the foundation.
- Lingering and landing: `CardMotionBoard`, `absorbOverlap`, and the sweep functions keep cards drawn while they settle, then raise landed cards.
- Opening deal: `DealAnimationTiming` (`Metal/CardMotionEngine.swift`) schedules three stages: face-down cards, face-up cards, then waste cards. `estimatedDealAnimationDuration()` uses the same schedule so the deal sound matches the animation. With Reduce Motion the cards appear in place.
- Waste count during the opening deal (v2.0): Draw 3 games (Klondike Draw 3, Canfield) place three cards on the waste last. The model already holds those cards when the deal starts, so `wasteDealBadges(adjusting:scene:)` subtracts the stage-2 cards that have not landed (`dealLaunchOrder >= 0`, or no visual yet) from the waste badge. The badge stays hidden until two waste cards have landed, then shows the landed count, and ends at 3. Draw 1 Klondike deals no waste cards, so it shows no waste badge during the opening deal. A saved Draw 3 game opened without the deal animation shows 3 at once. Later stock draws already leave drawn cards out of the badge until they land, through the landing marks, so `startStockDeal` was not changed. `scene.wastePileIndex` (`TableView`) names the waste pile, or -1.
- Victory: `finishIfWon()` records the win and `scheduleVictoryCelebrationIfNeeded(flightDuration:)` waits for flights, stock draws, and suit gathers to land before `presentVictoryCelebration()`. With Reduce Motion the celebration appears right away, and the suit rain becomes a still ring (`TableAccessibilityCopy.animatesVictoryRain(reduceMotion:)`).

The renderer that draws these frames is in [metal-rendering.md](metal-rendering.md).

## Clock and statistics

`PlayClock.advances(won:replaying:appActive:gameWindowIsKey:)` lets the timer advance only while the deal is unfinished, not replaying, and the app and game window are active. `advanceClock` adds one second per tick.

`GameStats` (`Persistence/GameStats.swift`) keeps played, won, best time, fewest moves, and streaks per game. A special win, which plays the special win sound, is the first win of a game or a win that beats the previous win of that game in moves or time (`VictorySounds.isSpecialWin`).

## Move history

`MoveHistory` (`Rules/MoveHistory.swift`) builds a `MoveHistoryReport` of the current deal: the game, the deal number, whether it is on a known-solvable list, the status, and each move with localized pile names. `MoveHistoryPopover` (`MoveHistoryView.swift`) shows it from Move History on the Current Game page and exports JSON or CSV (`MoveHistoryExportFormat`).

## Tests

`Tests/GlassSolitaireAppTests/`: `DragAndReturnTests`, `KlondikeMotionTests`, `MotionProbeTests`, `WindowAndMotionTests`, `WasteFanTests`, `WasteDealTableauLiftTests`, `StockDealCountdownTests`, `Draw3WasteCounterTests`, `SpiderGatherTests`, `HintCycleAndSpacingTests`, `DealConfirmationTests`, `PlayAssistAndUniverseTests`, `MoveHistoryExportTests`, `OpeningDealSoundAndReserveTests`, `MultiCardZOrderTests`, `CascadeZOrderRegressionTests`, `FlyingCardCompressionZOrderTests`, `TallColumnBehaviorSettingsTests`, `V213Audit1CoverageTests`.

### Tall-column auto-fit, drag autoscroll, and clock reliability
- `TableGeometry.compressingOverflowingColumns(maxHeight:game:)` automatically compresses vertical fanning on any tableau or reserve column that would exceed the viewport height, keeping cards full size without requiring scroll. This is the default **Tall Columns** preference (`TallColumnBehavior.shrinkToFit`, profile key `tallColumnBehavior`). **Fixed Spacing, Scroll Table** (`fixedSpacingScroll`) skips compression, so the board keeps the chosen card spacing, grows past the viewport, and the table `ScrollView` scrolls with the trackpad or scroll wheel; drag autoscroll is unchanged. The choice is in Settings › Appearance and the Game menu, and older profiles decode as shrink to fit.
- When a table still scrolls, `TablePointerRouter` autoscrolls smoothly when dragging within 44 pt of any clip-view edge.
- `TablePointerRouter` activates the app and makes the game window key on `.leftMouseDown`, and `AppModel.tickClock()` uses monotonic `CACurrentMediaTime()` deltas with non-self-cancelling periodic persistence.
