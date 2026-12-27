# Game catalog and rules

Sources: `Sources/GlassSolitaireEngine/Games/`, `Sources/GlassSolitaireEngine/Rules/SolitaireGame.swift`, `Sources/GlassSolitaireEngine/Core/`.

The solver side of the engine (winnability search, solver strategy, solvable deals) is in [engine-and-solvers.md](engine-and-solvers.md).

## Catalog

`GameCatalog.allMetadata` is `TableauVariant.allCases` mapped to metadata, followed by `GameCatalog.specialtyMetadata`.

| Group | Count | Where the games are defined |
| --- | --- | --- |
| Tableau variants (`TableauVariant`) | 173 | `Games/TableauRules.swift` (`TableauSpec`), played by `TableauGame` in `Games/TableauGame.swift` |
| Specialty games | 47 | `GameCatalog.specialtyMetadata`, one entry per game or variant |
| Total | 220 | `CatalogRegressionTests` checks the count and that every id is unique |

Each entry is a `GameMetadata` (`Core/GameMetadata.swift`): stable `id` (also the save key), English `name`, English `category`, `difficulty` (`easy`, `medium`, `hard`, `veryHard`), English `rulesSummary`, and `decks`. Portuguese names, rules, and categories live in `Localization/GameTranslations.swift`; see [localization.md](localization.md).

`GameCatalog.make(id:dealNumber:)` returns a `PlayableGame` for one numbered deal, or `nil` for an unknown id. `PlayableGame` wraps whichever concrete ruleset is in play and forwards `SolitaireGame` to it, so the interface stores one type. `GameCatalog.surpriseID(excluding:using:)` picks a different game for Surprise Me.

### Categories

Categories are the English strings stored in `GameMetadata.category`, in catalog order:

| Category | Games |
| --- | --- |
| Klondike type | 17 |
| FreeCell type | 8 |
| Spider type | 15 |
| Yukon type | 31 |
| Baker's Dozen type | 12 |
| Fan type | 8 |
| Beleaguered Castle type | 5 |
| Raglan type | 5 |
| Forty Thieves type | 60 |
| Canfield type | 11 |
| Gypsy type | 1 |
| Pairing type | 9 |
| Golf type | 8 |
| Aces Up type | 1 |
| Accordion type | 4 |
| Calculation type | 3 |
| Numerica type | 3 |
| Montana type | 5 |
| Terrace type | 4 |
| Clock type | 3 |
| Sultan type | 2 |
| Osmosis type | 4 |
| Carpet type | 1 |

The first eleven categories are tableau variants. The sidebar and the Game > Games menu group games by category in this order (`GameMenuSections` in `Sources/GlassSolitaireApp/MenuCommands.swift`).

## Rule families

| File | Games |
| --- | --- |
| `Games/TableauRules.swift`, `Games/TableauGame.swift` | Klondike, FreeCell, Spider, Yukon, Baker's Dozen, Forty Thieves, Canfield, and relatives that share a stock, waste, foundations, and columns. `TableauDealing` lays out the opening deal. |
| `Games/YukonFamily.swift` | Yukon, Russian Solitaire, and relatives: a face-up card brings every card above it. |
| `Games/FortyThievesFamily.swift` | Forty Thieves, Napoleon relatives, Diplomat, Sanibel, Big Forty. |
| `Games/OpenTableauFamily.swift` | Fan, Beleaguered Castle, Baker's Dozen relatives, Flower Garden, Raglan. |
| `Games/CanfieldFamily.swift` | Canfield relatives with its reserve, base card, and waste. |
| `Games/StockCycling.swift` | Shared stock and waste turning for games that draw onto a waste pile. |
| `Games/PyramidGame.swift` | Pyramid and Relaxed Pyramid. |
| `Games/PairingFamily.swift` | Giza, Apophis, Elevens, Tens, Fourteen, Monte Carlo, Royal Marriage. |
| `Games/GolfGame.swift`, `Games/TriPeaksGame.swift` | Golf and its relatives; TriPeaks and TriPeaks Open. Black Hole and All in a Row are defined in `Games/PairingFamily.swift` but listed under Golf type. |
| `Games/AcesUpGame.swift`, `Games/AccordionGame.swift` | Aces Up; Accordion and its styles. |
| `Games/CalculationFamily.swift` | Calculation, Hopscotch, Imaginary Thirteen, Numerica, Lady Betty, Numerica Two (`HoldingPileGame`). |
| `Games/MontanaFamily.swift` | Montana, Spaces, Station, Blue Moon, Red Moon. |
| `Games/TerraceFamily.swift` | Terrace, Queen of Italy, General's Patience, Big Terrace. |
| `Games/ClosingFamilies.swift` | Grandfather's Clock, Clock Patience, Sultan, Osmosis, Carpet. |

## Rules protocol

Every ruleset conforms to `SolitaireGame` (`Rules/SolitaireGame.swift`). Implementations are value types, so a move can be simulated on a copy.

- `proposedMoves()` lists every legal player action. `legalMoves()` returns them ranked by `HintEngine`, and `hints()` keeps the ones worth showing.
- `isLegal(_:)` checks a move against `proposedMoves()` (or `canDealStock()` for a stock deal) and is false once the deal is won.
- `canPickUp(pile:at:)` says whether the player may lift the cards starting at an index, even when no pile can take them.
- `apply(_:)` commits one legal move as one undo step: it stores the checkpoint before, calls `performProposed`, increments `moveCount`, sets `won` from `isWonState()`, stores the checkpoint after, and pushes the move onto `history`.
- `undo()` and `redo()` restore the stored checkpoints instead of replaying the action.
- `newDeal(number:)` deals a fresh shuffle and clears history. `restartDeal()` deals the same seed and number again.
- `autoComplete()` (`Rules/AutoComplete.swift`) plays safe moves, those with a hint score of `HintEngine.safeFoundationScore` (1000) or more.
- `quickFoundationMove(from:)` is the single-card foundation move a double click prefers.
- Solver hooks: `normalizeAfterMove()`, `solverSymmetryGroups()`, `solverCommittedMoves()`, `solverSearchMoves()`.

Adding a game means conforming to `SolitaireGame`, registering its metadata in `GameCatalog`, describing a `LayoutMap`, adding Portuguese text in `GameTranslations`, and checking that `WinnabilitySolver` can play it. Shared rule predicates live in `Rules/RulePrimitives.swift`.

## Position model

| Type | File | Role |
| --- | --- | --- |
| `Card`, `Suit`, `Rank`, `Deck` | `Core/Card.swift` | Cards. Each card has a stable id used by animations. |
| `Pile`, `PileKind` | `Core/Pile.swift` | Ordered pile. Index 0 is the bottom. Kinds: `talon`, `waste`, `foundation`, `tableau`, `reserve`, `freeCell`. |
| `LayoutMap` | `Core/Pile.swift` | Pile index groups (`talon`, `waste`, `foundations`, `tableau`, `freeCells`, `reserves`, `special`) so the table can lay out any game. |
| `GameState`, `StateCheckpoint` | `Core/GameState.swift` | Piles, move count, score, seed, deal number, round, won flag. History lives beside the state. |
| `Move`, `MoveAction` | `Core/Move.swift` | `transfer`, `stockDeal`, `pairRemove`, `singleRemove`, `accordion`, with checkpoints before and after. |
| `UndoRedoStack` | `Core/UndoRedoStack.swift` | Unlimited undo and redo. Pushing a new move drops the redo branch. |
| `SeededRNG`, `DealNumberLimits` | `Core/SeededRNG.swift`, `Core/DealNumberLimits.swift` | Deterministic shuffle; deal numbers 0 through 999,999,999. |

`presentsStock`, `presentsWaste`, and `wasteDrawCount` tell the table whether to draw the stock and waste and how many cards one stock click turns.

## Search and name lookup

- `Games/GameSearchEngine.swift`: `GameSearchEntry` holds the displayed name plus alternate names and categories in every supported language. `GameSearchTier` ranks matches: exact name, name prefix, word prefix, substring, alternate name, category, then typo.
- `Games/GameSearchIndex.swift`: `GameSearchIndex` pre-normalizes the catalog once per language and caches it.
- `Games/GameSearchAliases.swift`: popular aliases in English and pt-BR, indexed as alternate names.
- `Games/SolitaireGameLookup.swift`: `SolitaireGameLookup` resolves a spoken or typed name for App Intents and Spotlight. It drops a leading verb such as "play" or "jogar" and a trailing "in Glass Solitaire".

The sidebar search is described in [interface.md](interface.md).

## Tests

`Tests/GlassSolitaireEngineTests/`: `CatalogRegressionTests`, `TableauGameTests`, one file per family (`KlondikeFamilyTests`, `SpiderFamilyTests`, `FreeCellFamilyTests`, `YukonFamilyTests`, `FortyThievesFamilyTests`, `OpenTableauFamilyTests`, `CanfieldAndPairingTests`, `CalculationFamilyTests`, `MontanaFamilyTests`, `TerraceFamilyTests`, `ClosingFamilyTests`, `SpecialtyGameTests`), `LayoutIntegrityTests`, `PickupTests`, `CoreTests`, and the search tests (`GameSearchEngineTests`, `GameSearchIndexTests`, `MultilingualGameSearchTests`).
