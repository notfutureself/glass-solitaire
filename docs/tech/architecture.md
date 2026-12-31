# Architecture

Glass Solitaire is a native macOS app: Swift 6, SwiftUI, AppKit, and Metal. Minimum system version is macOS 27.0. The shipping binary is arm64.

## Layout

| Path | Role |
| --- | --- |
| `GlassSolitaire.xcodeproj` | App project. Schemes `GlassSolitaire` and `GlassSolitaire-MAS`. Configurations Debug, Release (direct download), and Release-MAS. Product `Glass Solitaire.app`, bundle id `io.glasssolitaire.mac`. |
| `Sources/GlassSolitaireApp/` | App UI, window chrome, Metal renderer, settings, help, and intents. |
| `Sources/GlassSolitaireEngine/` | Swift package library `GlassSolitaireEngine`: rules, catalog, persistence, localization. |
| `Sources/SolvableDealTool/` | Package executable that searches numbered deals and writes solvable-deal lists. |
| `Package.swift` | Package `GlassSolitaireEngine`, with products `GlassSolitaireEngine` and `SolvableDealTool`. |
| `Tests/GlassSolitaireAppTests/` | App tests, including offscreen Metal renders and headless window checks. |
| `Tests/GlassSolitaireEngineTests/` | Engine tests. |
| `Resources/` | Icon, decks, sounds, bundled solvable deals, entitlements (direct-download and Mac App Store), privacy manifest, StoreKit configuration, localizations. |
| `scripts/` | `build-app.sh`, `build-dmg.sh`, `build-mas.sh`, `make-dmg-volume-icon.swift`, DMG artwork helpers, `validate-docs.swift`, and `solver-overnight-benchmark.swift`. |
| `docs/tech/` | PageIndex technical documentation. See [_index.md](_index.md). |
| `AGENTS.md` | Entry point for coding agents, at the repository root. |

The Xcode project uses file-system synchronized groups, so new files under the source and test folders are picked up without editing the project file.

## App target

- `GlassSolitaireApp.swift` starts the SwiftUI app and registers the game window.
- `AppModel.swift` owns the current game, preferences, and window attachment. It calls `GameWindowChrome.attach(to:)`.
- `TableView.swift` hosts the table and syncs chrome through `GameWindowChrome.sync(window:)`.
- `MenuCommands.swift` builds the menu bar.
- Settings live in `SoundSettingsView.swift`: Appearance (including the Updates toggle on direct-download builds), Sound, Data (`DataSettingsTab`), and Diagnostics.
- `ReleaseUpdateChecker.swift` checks GitHub Releases for direct-download builds and shows the non-modal update notice. The rules are in `GlassSolitaireEngine` `Persistence/ReleaseUpdate.swift`.
- `Metal/` contains `MetalTableView.swift` (`MetalTableNSView`), `MetalTableRenderer.swift`, `CardTextureAtlas.swift`, `CardMotionEngine.swift`, and `RayTracingScene.swift`.
- `Shaders/CardTableShaders.metal` is compiled into the app's `default.metallib`.

## Engine package

- `Core/`: `Card`, `Pile`, `Move`, `GameState`, `SeededRNG`, `DealNumberLimits`, undo.
- `Games/`: `GameCatalog` and the rule families.
- `Rules/`: `SolitaireGame`, hints, autocomplete, `WinnabilitySolver`, `SolverStrategy` and `HeuristicSolver`, solvable-deal search and store.
- `Persistence/`: `GameStore`, `PlayerProfile`, saved sessions, statistics, sound settings, `SolverDealDatabase` (SQLite).
- `Assets/`: deck loading for the Classic and Frisco decks.
- `Localization/`: English and Brazilian Portuguese catalogs.

## App Intents

`Sources/GlassSolitaireApp/Intents/`:

- `OpenGameIntent`
- `ContinueGameIntent`
- `NewDealIntent`
- `PlayMoveByVoiceIntent`
- `DrawFromStockIntent`
- `UndoMoveIntent`
- `RedoMoveIntent`
- `ShowHintIntent`

`GlassSolitaireShortcuts.swift` publishes the App Shortcuts. The build extracts App Intents metadata when the framework is linked. Details are in [app-intents.md](app-intents.md).

## Where to read next

- Rules, catalog, and search: [game-catalog.md](game-catalog.md).
- Game flow, input, and motion: [gameplay.md](gameplay.md).
- Windows, sidebar, Settings, Help, and menus: [interface.md](interface.md).
- Tests: [testing.md](testing.md).
