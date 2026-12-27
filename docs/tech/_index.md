# Glass Solitaire technical documentation

PageIndex map of the technical notes. Each page describes the code as it is on this branch. Product copy and screenshots stay in the README and in `docs/screenshots/`.

| Page | Summary |
| --- | --- |
| [architecture.md](architecture.md) | Xcode app target, `GlassSolitaireEngine` package, `SolvableDealTool`, and App Intents. |
| [engine-and-solvers.md](engine-and-solvers.md) | The 220-game catalog, move engine, winnability solver, solver strategy choice, and numbered deals. |
| [metal-rendering.md](metal-rendering.md) | Metal table, `CardTableShaders.metal`, Frisco Liquid Glass ink edges, RT 30 fps / Classic 60 fps, and the FPS HUD. |
| [window-chrome.md](window-chrome.md) | Frameless window chrome, Finder-inset traffic lights, focus and full-screen lifecycle. |
| [persistence.md](persistence.md) | `profile.json`, `schemaVersion`, favorite tombstones, Erase Local Data, the SQLite solver-deal database, Settings > Data, and the update preferences. |
| [release-pipeline.md](release-pipeline.md) | Developer ID signing, Hardened Runtime, notarization, the DMG script and its `.dmg` volume icon, the DMG-only update check, and the pre-release audits. |

## Before each commit

Review the pages that the change touches, and update them in the same commit when a path, symbol, or behavior changed.
