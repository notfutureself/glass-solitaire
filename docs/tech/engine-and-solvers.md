# Engine and solvers

The catalog, rule families, and the `SolitaireGame` protocol are described in [game-catalog.md](game-catalog.md).

## Catalog

`GameCatalog.allMetadata` is the union of `TableauVariant.allCases` and `GameCatalog.specialtyMetadata`.

The catalog has 220 games: 173 tableau variants and 47 specialty games. `CatalogRegressionTests` checks that count and that every id is unique.

`GameCatalog.make(id:dealNumber:)` builds a `PlayableGame` for one numbered deal.

## Moves

`MoveAction` covers transfers, stock deal or recycle, pair removal, single-card removal, and Accordion moves. A committed `Move` stores checkpoints before and after, so undo restores the position instead of replaying the action.

Hints come from `HintEngine`. Autocomplete is on the game protocol and `PlayableGame`.

## Numbered deals

`SeededRNG` is xorshift64*. The deal number is the seed, so deal N is the same sequence on every machine and launch. This numbering is Glass Solitaire's own.

`DealNumberLimits` accepts deal numbers from 0 through 999,999,999.

## Winnability solver

`WinnabilitySolver.solve(game:budget:control:progress:)` searches for a winning route.

- It is a depth-first search with an explicit stack.
- `SolverPosition.key(of:)` identifies a position. Move count, score, deal number, and undo history are left out.
- Visited positions are not searched again.
- `SolverVerdict`: `winnable`, `unwinnable`, `undetermined`.
- `SolverStop`: `solved`, `exhausted`, `nodeBudget`, `timeBudget`, `memoryBudget`, `cancelled`.
- `SolverControl.cancel()` stops a running search.

A search that hits a budget returns `undetermined` rather than a guess.

`AutomaticSolverPolicy` sets the budgets:

| Use | Nodes | Seconds | Table entries |
| --- | --- | --- | --- |
| Automatic, between moves | 40,000 | 0.35 | 40,000 |
| Manual sidebar check | 2,000,000 | 40 | 500,000 |
| Keep Mining | 10,000,000 | 600 | 1,000,000 |

Automatic mode is available for every catalog game (`AutomaticSolverPolicy.availableGameIDs`, built from `GameCatalog.allMetadata`), and stays off until the player turns it on. `AutomaticSolverPolicy.measuredGameIDs` is the first set timed on the automatic budget.

When a search returns `undetermined` because it hit `nodeBudget`, `timeBudget`, or `memoryBudget`, the Solver sidebar and Game > Solver offer **Keep Mining** / **Deixar minerando** (`solver.mine`). That search uses `AutomaticSolverPolicy.miningBudget`. It starts only when the player asks, Stop Solver (`⌘.`) or Cancel ends it, and a later budget stop is still `undetermined`. `AutomaticSolverPolicy.offersMining(verdict:stop:)` is false after `solved`, `exhausted`, or `cancelled`.

### Overnight benchmark for the remaining games

`AutomaticSolverPolicy.remainingBenchmarkGameIDs` is the catalog minus `measuredGameIDs` (210 games). Do not write logs inside the repository.

```bash
swift scripts/solver-overnight-benchmark.swift --list
GLASS_SOLITAIRE_BENCHMARK_DIR=<folder-outside-the-repo> \
  swift scripts/solver-overnight-benchmark.swift
GLASS_SOLITAIRE_BENCHMARK_DIR=<folder-outside-the-repo> \
  swift scripts/solver-overnight-benchmark.swift --include-manual
```

`--list` prints the 210 remaining game ids and does not solve deals. The default run uses the automatic budget on deals 1 and 2. `--include-manual` also runs the 40-second manual budget and can take several hours. If `GLASS_SOLITAIRE_BENCHMARK_DIR` is unset, the script writes under the process temporary directory. The folder must be outside the repository.

The run writes `remaining-catalog.csv` and `remaining-catalog.log`. Each CSV row records `game,deal,budget,verdict,stop,nodes,seconds`. A budget stop stays `undetermined`.

## Solvable deals

`SolvableDealSearch` walks numbered deals and keeps only those `WinnabilitySolver` proves winnable, with `generationBudget` of 400,000 nodes, 2.5 seconds, and 250,000 table entries. A deal the solver cannot prove is skipped.

`SolvableDealGames.ids` lists the favorites that offer known-solvable deals: klondike, freecell, spider-1, spider-2, spider-4, yukon, russian-solitaire, tripeaks, pyramid, golf.

`SolvableDealStore` reads bundled lists under `Resources/SolvableDeals` and lists grown on this Mac. `SolvableDealTool` is the command-line generator.

Beside the solvable-deal status line in the Solver sidebar, `SolvableSearchIndicator` (`BrowserView.swift`) follows `SolvableSearchIndicatorState`: three small blocks pulse while a search runs, a gold sparkle flashes when the found count rises, a green `checkmark.seal.fill` marks a finished search that found deals, and a muted `cloud.drizzle` marks a finished search that found none. Idle and cancelled searches show nothing. The pulse stops when the search ends, and Reduce Motion keeps the icons still. The indicator sits in a fixed box centered on the status line (`HStack` alignment `.center`), and the three blocks scale vertically from their own center, so the pulse stays centered on the caption at every phase.

## Solver strategy

`SolverStrategy` in `Rules/SolverStrategy.swift` has three cases, stored in `profile.json` as `solverStrategy`:

| Choice | Search that runs |
| --- | --- |
| `automatic` (default, and the value for a profile without the key or with an unknown value) | `heuristic` for `spider-4` (`SolverStrategy.wideGameIDs`), `exact` for every other game. |
| `exact` | The depth-first `WinnabilitySolver` above. |
| `heuristic` | `HeuristicSolver`, for any game. |

`SolverStrategy.resolved(for:)` turns a choice into `exact` or `heuristic`. `WinnabilitySolver.solve(game:strategy:budget:control:progress:)` dispatches on it. `SolverCoordinator.start` and `SolvableDealSearch.prover(strategy:)` take the strategy, and the app passes `profile.solverStrategy` from `SolverModel.swift` and `SolvableDealModel.swift`. The existing `solve(game:budget:...)` stays the exact search.

`HeuristicSolver` is a best-first search. Each open position gets a score: cards on foundations, cards still to clear (tableau, special piles, reserves, free cells), face-down cards, face-up cards in tableau, face-up cards buried above a face-down card, same-suit descending runs, breaks between face-up neighbors, empty columns, and stock size. The best score leaves first, and equal scores prefer the shallower position. At most 4,000 open positions are kept (`beamWidth`); the worst are dropped. Only open positions keep a game copy; parent links rebuild the route. Every win is replayed from the start with `apply` before it is reported.

The heuristic search never returns `unwinnable`. When it finds no win, the verdict is `undetermined`, with the stop reason (`exhausted` when the open list runs dry).

The sidebar Solver tab shows a menu `Picker` for the choice on every game, with a note under it for the selected choice (`solver.strategy.note.*`). Changing the choice while a search runs stops that search and starts it again with the new choice. About > Algorithms describes both searches and keeps the credit to the oXyFlow.Solitaire Spider solver.

### Solver-as-Hint synchronization and path-lost rewind
- Enabling **Use Solver as Hint** (`setSolverAsHint(true)`) also enables **Automatic** (`automaticSolverSwitchOn`); disabling **Automatic** disables **Use Solver as Hint**.
- Deals opened from the solvable pool (`performNewSolvableDeal`) start with **Use Solver as Hint** and **Automatic** enabled from move 0.
- When the player leaves the solution path and `finishSolver` returns `.undetermined` or `.unwinnable`, both toggles turn off and a centered SwiftUI sheet (`solverPathLostAlert`) offers `rewindToLastPredictableMove()`.
- A new deal keeps the player's **Use Solver as Hint** choice and starts tracking the new deal. Changing the deal silently cancels the automatic background search used for solver hints; a manual solver run still asks for confirmation.
- If the solver returns `.undetermined` before the first move of a deal, solver hints remain enabled and no alert appears; the player has not left the solution path.
- The path-lost alert needs a move off the path. Turning on **Use Solver as Hint** or **Automatic** is not a move: while the stored hint route still describes the current position, an `.undetermined` result keeps the route and the hints on and shows no alert. A diverging move, undo, or redo clears the stored route (`noteHintRoute`), so a later `.undetermined` or `.unwinnable` result still shows the alert.
- A move that follows the stored hint route keeps the rest of that route and the Winnable verdict, and the background solver does not search the new position again. A fresh route for that position is also a win, but it can begin by moving the same cards back, which made the hint loop between two identical cards (Double Russian Solitaire). A later winnable result does not replace a stored route the player is still following.
- While **Use Solver as Hint** is on, H never falls back to the generic hint. If no stored route describes the position, H says the solver is still looking, or that it has no next move yet and is checking again, and starts the background search. The generic hint skips a move that would move the same cards straight back to where the last move took them from.
- A decisive verdict (`.winnable` or `.unwinnable`) proven for the current position is kept in `provenSolverResult` until the position changes (`noteSolverPositionChanged`). Turning on **Automatic** or **Use Solver as Hint** does not search that position again in the background (`currentPositionAlreadySolved`), and a later search of the same position that stops at a limit keeps showing the proven verdict instead of "Could not determine".
