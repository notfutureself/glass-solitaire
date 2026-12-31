# Glass Solitaire technical documentation

PageIndex map of the technical notes. Each page describes the code as it is on this branch. Product copy and screenshots stay in the README and in `docs/screenshots/`. The entry point for coding agents is [AGENTS.md](../../AGENTS.md).

## Overview

| Page | Summary |
| --- | --- |
| [architecture.md](architecture.md) | Xcode app target, `GlassSolitaireEngine` package, `SolvableDealTool`, and App Intents. |
| [documentation.md](documentation.md) | PageIndex rules, agent guides, and the documentation validator and search script. |

## Engine

| Page | Summary |
| --- | --- |
| [game-catalog.md](game-catalog.md) | The 220-game catalog, categories, rule families, `SolitaireGame` protocol, position model, and game search. |
| [engine-and-solvers.md](engine-and-solvers.md) | The 220-game catalog, move engine, winnability solver, Keep Mining, the overnight benchmark for the remaining games, solver strategy choice, and numbered deals. |
| [localization.md](localization.md) | English and pt-BR languages, string catalog, game translations, move phrases, and terminology rules. |

## App

| Page | Summary |
| --- | --- |
| [gameplay.md](gameplay.md) | `AppModel`: deals and confirmations, pointer input, move legality, undo and redo, hints, auto-complete, motion, clock, statistics, and move history. |
| [interface.md](interface.md) | Scenes, sidebar, table, Settings, Help, About, What's New, and the full macOS menu bar. |
| [appearance.md](appearance.md) | Decks, Frisco Internal Light and Ray Tracing options, tables, custom backgrounds, and card spacing. |
| [metal-rendering.md](metal-rendering.md) | Metal table, `CardTableShaders.metal`, Frisco Liquid Glass ink edges, RT 30 fps / Classic 60 fps, and the FPS HUD. |
| [window-chrome.md](window-chrome.md) | Frameless window chrome, Finder-inset traffic lights, focus and full-screen lifecycle. |
| [audio.md](audio.md) | Sound packs, events, per-event settings, deal sound timing, reversed undo, and zero-volume playback in the test host. |
| [accessibility.md](accessibility.md) | VoiceOver labels and actions on the table, announcements, keyboard access, and Reduce Motion. |
| [app-intents.md](app-intents.md) | App Intents, voice moves, the game entity, Spotlight indexing, and App Shortcuts. |
| [persistence.md](persistence.md) | `profile.json`, `schemaVersion`, favorite tombstones, Erase Local Data, the SQLite solver-deal database, Settings > Data, and the update preferences. |
| [diagnostics.md](diagnostics.md) | Local diagnostics logging, the redacted export report, and the FPS HUD telemetry. |

## Development and release

| Page | Summary |
| --- | --- |
| [testing.md](testing.md) | Test targets, commands, headless behavior, workflow, and the coverage map. |
| [test-schedule.md](test-schedule.md) | Daily-fast, visual validation, and full pre-release buckets for every suite. |
| [release-pipeline.md](release-pipeline.md) | Developer ID signing, Hardened Runtime, notarization, the DMG script and its `.dmg` volume icon, the DMG-only update check, and the pre-release audits. |

## Agent guides

| Guide | Role |
| --- | --- |
| [agents/development.md](agents/development.md) | Implementation and feature development. |
| [agents/audit-1-regression-coverage.md](agents/audit-1-regression-coverage.md) | Audit 1/4: Regression Test Coverage & Staleness Audit. |
| [agents/audit-2-ui-hig-menu-bar.md](agents/audit-2-ui-hig-menu-bar.md) | Audit 2/4: UI / HIG & Full macOS Universal Menu Bar Audit. |
| [agents/audit-3-textual-terminology.md](agents/audit-3-textual-terminology.md) | Audit 3/4: Textual & Terminology Consistency Audit (EN + pt-BR). |
| [agents/audit-4-licensing-privacy-security.md](agents/audit-4-licensing-privacy-security.md) | Audit 4/4: Licensing, Credits, Privacy & Security Audit. |

## Before each commit

Review the pages that the change touches, and update them in the same commit when a path, symbol, or behavior changed. Then run `swift scripts/validate-docs.swift` and confirm 0 errors.
