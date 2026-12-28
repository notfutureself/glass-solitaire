# Persistence

Source: `Sources/GlassSolitaireEngine/Persistence/`.

## Files

`GameStore` reads and writes JSON in Application Support / Glass Solitaire. The directory is injected, so tests do not write to the real folder.

| File | Role |
| --- | --- |
| `profile.json` | Player profile: statistics, favorites, preferences (including `solverStrategy`, `automaticUpdateChecksEnabled`, and `skippedUpdateVersion`), schema version. |
| `profile.invalid.json` | An unreadable profile, moved aside so the next save cannot overwrite it. |
| `current-game.json` | The deal in progress. |
| `current-game.invalid.json` | An unreadable current deal. |
| `previous-game.json` | The deal left behind, so the player can return to it. |
| `game-sessions.json` | In-progress deals kept per game id (`GameSessionsArchive`, version 1), so returning to a game resumes it even after other games were opened. Won boards are never stored. |
| `solver-deals.sqlite` | Deals a solver proved winnable. SQLite may add `-wal` and `-shm` beside it. |

## Per-game saved deals and won deals

- `game-sessions.json` holds one `SavedSession` per game id. Every autosave writes the deal on the table under its game id, or removes that game when its deal is won. Switching to another game saves the current deal and restores the target game's saved deal when one exists; otherwise it deals a fresh deal.
- Restored saved games appear already laid out (v2.1.1): restore increments dealSerial so the Metal motion engine resets, but sets dealAnimationEnabled to false, which TableCanvas copies to scene.dealAnimationEnabled. CardMotionEngine.step then treats the serial change like the first scene and snaps every card to its place, and no deal sound plays. beginFreshDeal(), installGame(_:), and erasing local data set dealAnimationEnabled back to true, so New Deal, New Solvable Deal, Restart Deal, a typed deal number, and opening a game with no saved deal still play the opening deal animation. A saved game shown at launch is the first scene, so it was already drawn in place.
- Migration: when `game-sessions.json` does not exist yet, the archive is seeded from `current-game.json` and `previous-game.json` (won boards left out). `current-game.json` stays the deal shown at launch, so a won board still reopens on relaunch until the player leaves it.
- A won deal parked for **Back** is not resumed: returning to it starts a fresh deal of that game.
- `profile.json` gains `wonDealsByGameID`, a map from game id to the deal numbers already won in that game (missing in older profiles, decoded as empty). Wins, including auto-complete, record the deal number.
- **New Deal** moves to the next deal number and skips numbers already won in that game (bounded scan of 512 candidates, then keeps the plain next number). **New Solvable Deal** walks the known solvable deals forward, wrapping once, and skips won ones; when every known solvable deal was won it falls back to the plain next solvable deal. Typing a deal number, the previous/next deal buttons, and **Restart Deal** still allow replaying a won deal.

## schemaVersion

`PlayerProfile.currentSchemaVersion` is 2. `legacySchemaVersion` is 1, used when a profile saved before `schemaVersion` existed is decoded. Loading raises the stored version to the current one when needed.

## Tombstones

`favoriteTombstones` maps a removed favorite id to the date it was removed. A favorite that is present is not also tombstoned. The records exist so a later merge can tell a removal from a favorite that was never set.

## Erase Local Data

`GameStore.eraseAllLocalData()` removes the profile, quarantined copies, current and previous deals, the per-game saved deals, the custom table background, locally found solvable deals, and `solver-deals.sqlite` with its `-wal`, `-shm`, and `-journal` files. The app closes the SQLite connection first. Bundled resources are not touched.

The command is **Erase Local Data…** on the **Data** tab of Settings (`DataSettingsTab` in `SoundSettingsView.swift`). Settings tabs are Appearance, Sound, Data, and Diagnostics.

## Solver-deal database

`SolverDealDatabase` in `Persistence/SolverDealDatabase.swift` uses the system `libsqlite3` (`import SQLite3`). No third-party package.

Schema, format `glass-solitaire-solver-deals`, `schema_version` `1`:

- `meta(key TEXT PRIMARY KEY, value TEXT)`: `format`, `schema_version`, and `last_import` (the latest reconciliation counts).
- `solvable_deals(game_id TEXT NOT NULL, deal_number INTEGER NOT NULL, solver_mode TEXT NOT NULL, move_count INTEGER, verified INTEGER NOT NULL DEFAULT 1, discovered_at TEXT NOT NULL, app_version TEXT NOT NULL, PRIMARY KEY (game_id, deal_number))`.

The file holds no personal or device data. `solver_mode` is the search that proved the deal, `exact` or `heuristic`.

Recording: when a sidebar or automatic solver check ends `winnable`, and when the solvable-deal search proves a deal, `SolverDealTransfer.swift` records it. On load, deals already in the local `solvable-deals` lists are copied in without replacing existing records.

Merge rule for one `(game_id, deal_number)`: a verified record beats an unverified one. With the same verification, a known shorter `move_count` wins, and a known count beats a missing one. Otherwise the stored record stays.

- Export writes a standalone copy with `VACUUM INTO` into the app temporary directory, removes `last_import` from the copy, and sets its journal mode to `DELETE`, so no WAL file is needed. The finished bytes are then written into the file chosen in the save panel. Under the App Sandbox, SQLite cannot create journal siblings beside a file in Downloads, and writing there directly left a 0-byte export.
- Import copies the chosen file into the app temporary directory and reads that copy, so SQLite never opens siblings beside the player's file. Before reading, it refuses a file that is not a regular file or is larger than `SolverDealDatabase.maxImportBytes` (64 MB), so an oversized file is never loaded into memory.
- Import opens the chosen file read-only. It rejects a file that is not SQLite or fails `PRAGMA quick_check` (`notADatabase`), a SQLite file without the two tables or the format marker (`notSolverDeals`), and another `schema_version` (`unsupportedSchema`). Valid rows merge in one transaction and the result is a `ReconciliationSummary(added, updated, unchanged, total)`.
- Imported verified deals for games in `SolvableDealGames` are also added to the local solvable-deal lists, so New Solvable Deal can use them.

Settings > Data (`DataSettingsTab`) shows the saved count, **Export Solver Deals…** and **Import & Reconcile Solver Deals…** (`NSSavePanel` and `NSOpenPanel`), the last import summary, and an error line for a rejected file.


## Update preferences

`automaticUpdateChecksEnabled` (Bool, default `true`) and `skippedUpdateVersion` (String, default `nil`) live in `profile.json`. Profiles saved before v1.1.2 have neither key and read the defaults. A skipped value that is not a release version reads as `nil`, and a leading `v` is dropped when it is saved. Both count as preferences in `preferencesDiffer(from:)`, as does `solverStrategy`. Erase Local Data removes them with the profile. See [release-pipeline.md](release-pipeline.md) for the update check.
