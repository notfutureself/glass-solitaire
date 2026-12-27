# AGENTS.md

Guidance for coding agents and contributors working on Glass Solitaire, a native macOS solitaire app written in Swift 6 with SwiftUI, AppKit, and Metal.

## Start here

- Read [docs/tech/_index.md](docs/tech/_index.md) before editing. It is the PageIndex map of the technical documentation, one page per subsystem.
- Before every commit, review the documentation pages the change touches and update them in the same commit when a path, symbol, or behavior changed.
- Product copy and screenshots stay in [README.md](README.md) and `docs/screenshots/`. Credits are in [CREDITS.md](CREDITS.md).

| Path | Contents |
| --- | --- |
| `Sources/GlassSolitaireApp/` | App UI, window chrome, Metal renderer, settings, help, audio, intents. |
| `Sources/GlassSolitaireEngine/` | Rules, 220-game catalog, solvers, persistence, localization. |
| `Sources/SolvableDealTool/` | Command-line generator of solvable-deal lists. |
| `Tests/` | `GlassSolitaireAppTests` (app-hosted) and `GlassSolitaireEngineTests`. |
| `Resources/` | Icon, decks, sounds, solvable deals, entitlements, localizations. |
| `scripts/` | Build, DMG, artwork, and documentation scripts (Shell and Swift only). |
| `docs/tech/` | PageIndex technical documentation and agent guides. |

## Build and test

Build the Release app (ad hoc signed unless signing environment variables are set):

```bash
./scripts/build-app.sh
```

Run the full test suite:

```bash
xcodebuild -project GlassSolitaire.xcodeproj -scheme GlassSolitaire test
```

Run the engine tests alone:

```bash
swift test
```

Run one suite:

```bash
xcodebuild -project GlassSolitaire.xcodeproj -scheme GlassSolitaire -only-testing:GlassSolitaireAppTests/<Suite> test
```

Check the documentation:

```bash
swift scripts/validate-docs.swift
swift scripts/validate-docs.swift --search <keyword>
```

Tests are headless or offscreen: the test host uses the accessory activation policy, window tests usually keep their windows transparent, and rendering tests draw offscreen. Keep new tests that way, so a test run does not open windows or steal focus. Open the app on screen only when a check needs the real screen, such as real full-screen behavior or a focused screenshot. See [docs/tech/testing.md](docs/tech/testing.md).

## Recommended workflow: human check first

The full headless regression suite (636 tests at v1.1.2) takes a long time, and visual or rendering bugs often do not show up in it. The sweet spot for iterative work is:

1. Make the change and build a Release build (`./scripts/build-app.sh`).
2. Hand that Release build to a human for visual and UX validation. People catch visual, layout, and rendering problems quickly.
3. Fix what the human finds, and repeat steps 1 and 2 until the build is visually approved.
4. After visual approval, run the full headless regression suite.
5. Run the four pre-release audits, one after another, each starting when the previous one finishes.
6. Only then sign and notarize the release.

Do not spend a full suite run on every small iteration.

## Pre-release audits

After development finishes, and before signing the release that goes out, run four focused audits in this order:

1. [Regression Test Coverage & Staleness Audit](docs/tech/agents/audit-1-regression-coverage.md)
2. [UI / HIG & Full macOS Universal Menu Bar Audit](docs/tech/agents/audit-2-ui-hig-menu-bar.md)
3. [Textual & Terminology Consistency Audit (EN + pt-BR)](docs/tech/agents/audit-3-textual-terminology.md)
4. [Licensing, Credits, Privacy & Security Audit](docs/tech/agents/audit-4-licensing-privacy-security.md)

The implementation guide is [docs/tech/agents/development.md](docs/tech/agents/development.md).

## Engineering conventions

- **Native Apple APIs.** Use the native approach recommended by Apple: SwiftUI, AppKit, Metal, Liquid Glass, and the Human Interface Guidelines. Research Apple's documentation before building UI. Appending `.md` to a `developer.apple.com/documentation/...` URL returns a Markdown version. Avoid custom hacks when a public API exists.
- **Shortcut symbols.** Write keyboard shortcuts with Apple symbols (`⌘`, `⇧`, `⌥`, `⌃`, `␣`), never spelled-out modifier names, in the app, Help, and documentation.
- **English and pt-BR parity.** Every user-facing string, game name, and rules text exists in English and Brazilian Portuguese. Keep terminology consistent across the app, Help, menus, and App Intents. See [docs/tech/localization.md](docs/tech/localization.md).
- **Menu bar.** Check the whole macOS menu bar for every UI change: every menu, submenu, item, shortcut, disabled state, and label. See [docs/tech/interface.md](docs/tech/interface.md).
- **Screenshots.** Capture windows focused and active, so traffic lights and titles are not dimmed and live indicators show active readings.
- **Zero personal data.** Public commits, files, exports, and screenshots must not contain personal names, local home paths, personal email addresses, signing identities, team identifiers, certificate hashes, API key identifiers, or keychain profile names. Signing and notarization are configured only through environment variables.
- **Credits.** Credit every third-party source, asset, and library, even when its license does not require credit. See `CREDITS.md`, `Resources/CREDITS.txt`, and About > Credits.
- **Scripts.** Scripts are written only in Swift (`.swift`) or Shell (`.sh`). Do not add Python, Node, Ruby, or other scripting languages.
- **Distribution.** Direct-download releases are a `.dmg` with the app beside an Applications shortcut. See [docs/tech/release-pipeline.md](docs/tech/release-pipeline.md).
- **Git.** Work on a local branch. Do not push, tag, publish, or delete branches without the maintainer's approval. Do not move existing tags. Commit as the repository's GitHub noreply identity, with the co-author trailer `Co-authored-by: Gael (Grok Bot) <noreply@x.ai>`.
- **Cleanup.** Do not delete files or folders without approval. Propose moving leftover build or audit folders to the Trash instead.
