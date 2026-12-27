# App Intents, Shortcuts, and Spotlight

Sources: `Sources/GlassSolitaireApp/Intents/`, `Sources/GlassSolitaireEngine/Rules/VoiceMoveResolver.swift`, `Sources/GlassSolitaireEngine/Games/SolitaireGameLookup.swift`.

## Intents

| Intent | Title | What it does |
| --- | --- | --- |
| `OpenGameIntent` (`OpenIntent`) | Open Game | Opens a catalog game chosen as a `SolitaireGameEntity`. Spotlight runs it when a game result is picked. |
| `ContinueGameIntent` | Continue Game | Brings the current deal forward without changing it. |
| `NewDealIntent` | New Deal | Starts a new deal, asking for confirmation when a deal is in progress. |
| `PlayMoveByVoiceIntent` | Play a Move | Plays a move described in English or pt-BR, such as "seven of hearts onto eight of spades". |
| `DrawFromStockIntent` | Deal from Stock | Draws from the stock, or turns the waste when the stock is empty. |
| `UndoMoveIntent` | Undo Move | Undoes the last move. |
| `RedoMoveIntent` | Redo Move | Redoes the last undone move. |
| `ShowHintIntent` | Show Hint | Shows a hint for the current position. |

All intents run in the foreground (`IntentModes.foreground(.immediate)`). Each one brings the game window forward through `IntentGameAccess.showGameWindow()`, which calls `GameWindows.reopen()`.

`IntentDependencies.register(_:)` hands the app model to `AppDependencyManager` at launch through `AppModelBox`. `IntentDependencies.currentModel` falls back to `AppRuntime.model` when an intent runs before registration. `IntentGameAccess.model(_:)` does the same for a dependency value.

Moves from intents go through `AppModel.accessibilityApply(_:)`, the same legality path as clicks and VoiceOver.

## Voice moves

`VoiceMoveResolver.resolve(_:in:)` (`Rules/VoiceMoveResolver.swift`) parses a described move into a `VoiceMoveResolution`:

- `move(Move)`: one legal move, played right away.
- `ambiguous([Move])`: up to six choices, offered with `requestChoice`.
- `showHint`: the phrase asked for a hint.
- `noLegalMove`, `faceDown`, `won`, `notUnderstood`: answered with a localized dialog.

`VoiceCardDescriptor` matches rank, suit, and color ("red seven"). `VoicePileDescriptor` matches named piles such as "column 3", "coluna 3", or "free cell 2". Replies use `MovePhrases` in the interface language.

## Game entity and queries

`SolitaireGameEntity` is an `AppEntity` and `IndexedEntity`. Its id is the catalog id. `displayRepresentation` shows the name in the interface language, with the other language as subtitle when it differs.

`SolitaireGameQuery` is an `EntityStringQuery`, `EnumerableEntityQuery`, and `IndexedEntityQuery`. Name matching goes through `SolitaireGameLookup.rankedIDs(matching:language:)`, which uses the same search as the sidebar, including aliases in both languages.

## Spotlight

`SolitaireSpotlightIndexer.indexAllGames(language:)` donates every catalog game to `CSSearchableIndex` at launch (`applicationDidFinishLaunching`) and again when the interface language changes (`AppModel.setLanguage(_:)`). The attribute set uses the title in the interface language and every English and pt-BR name, alias, and category as keywords and alternate names. Indexing is best effort: a failure leaves `indexedCount` at 0 and the game keeps working.

## App Shortcuts

`GlassSolitaireShortcuts` (`GlassSolitaireShortcuts.swift`) publishes shortcuts for Play Game, Continue Game, New Deal, Play a Move, Deal from Stock, Hint, Undo, and Redo. Every phrase includes the app name, and there are fewer than the limit of 10. Phrases are localized in `AppShortcuts.xcstrings`; titles and dialogs in `Localizable.xcstrings`.

The build extracts App Intents metadata when the framework is linked.

## Tests

`Tests/GlassSolitaireAppTests/AppIntentsStage3Tests.swift`, `Tests/GlassSolitaireEngineTests/AppIntentsLookupAndVoiceTests.swift`.
