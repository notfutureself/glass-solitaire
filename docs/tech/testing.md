# Testing

Tests use Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`). There are two test targets:

| Target | Folder | Host |
| --- | --- | --- |
| `GlassSolitaireEngineTests` | `Tests/GlassSolitaireEngineTests/` | Swift package test target (`Package.swift`), also in the Xcode scheme. |
| `GlassSolitaireAppTests` | `Tests/GlassSolitaireAppTests/` | Hosted by `Glass Solitaire.app` (`TEST_HOST`), so it can use AppKit, SwiftUI, and Metal. |

The shared scheme `GlassSolitaire` runs both targets, not in parallel. At v1.1.2 the full suite ran 636 tests: 216 engine and 420 app.

## Running tests

```bash
xcodebuild -project GlassSolitaire.xcodeproj -scheme GlassSolitaire test
```

Engine tests alone:

```bash
swift test
```

A single suite or test:

```bash
xcodebuild -project GlassSolitaire.xcodeproj -scheme GlassSolitaire -only-testing:GlassSolitaireAppTests/<Suite> test
```

A free `@Test` function has no suite name. Pass the function name and parentheses, for example `-only-testing:GlassSolitaireAppTests/hintMessageIsMilkyLargeAndCentered()`. Which suites belong in a daily run, a visual check, or the full pre-release suite is in [test-schedule.md](test-schedule.md).

Use a separate `-derivedDataPath` outside the repository when a build should not touch other builds.

## Headless behavior

- While tests run, `WhatsNewRelease.isRunningTests` is true (XCTest environment variables or the `XCTestCase` class). `AppDelegate` then sets the accessory activation policy, so the test host does not appear in the Dock or take over the menu bar, and What's New never opens automatically.
- The update check is skipped inside the test host unless a test injects a fetcher.
- Sounds never play audibly inside the test host: every `SoundBoard` start forces volume 0, with no opt-in. Audio tests keep the same clip and counter checks. See [audio.md](audio.md).
- Window tests create their own `NSWindow` and often set `alphaValue = 0` before ordering it, so layout runs without a visible window. Some older tests still order a window front.
- Rendering tests draw offscreen (`MetalTableRenderer.renderOffscreen`) and compare pixels.
- `AppKitTurnstile` (`Tests/GlassSolitaireAppTests/AppKitTurnstile.swift`) serializes tests that touch windows or the renderer, because an `await` on the main actor lets the next test in.
- `FrameMarker` (`BrowserView.swift`) tags controls with identifiers so tests can read their frames.
- `AppModel` takes `storeDirectory`, so tests write to a temporary folder instead of the real Application Support folder.
- Capture files are written only when an environment variable asks for them, such as `GLASS_SOLITAIRE_CAPTURE_DIR`, so normal runs leave no files in the project folder.

Keep new tests headless or offscreen. Open the app on screen only for a check that needs the real screen, such as real full-screen behavior.

Wait for the state the assertion needs. `hintMessageIsMilkyLargeAndCentered()` waits until the `table.status` marker frame is stable, and `renderedPlate` waits until the window capture has plate pixels and two readings agree. `overlapAutoCompleteLeavesTheFoundationQueenVisibleUntilTheKingLands()` samples the lingering queen while the king is still in flight. The contrast, placement, and paper-color checks stay the same.

## Workflow

The full suite is slow. For iterative work, build a Release build for a human visual check first, then run the full suite and the audits. Daily-fast, visual, and pre-release buckets are in [test-schedule.md](test-schedule.md). See [../../AGENTS.md](../../AGENTS.md) and [release-pipeline.md](release-pipeline.md).

## Coverage map

| Area | Tests |
| --- | --- |
| Catalog, rules, families | `CatalogRegressionTests`, `TableauGameTests`, family test files, `LayoutIntegrityTests`, `PickupTests`, `GameplayEdgeCaseRegressionTests` |
| Core | `CoreTests` |
| Search | `GameSearchEngineTests`, `GameSearchIndexTests`, `MultilingualGameSearchTests` |
| Solvers and solvable deals | `SolverTests` (including Keep Mining offers and the remaining-catalog list; `--list` on `scripts/solver-overnight-benchmark.swift` prints those ids), `SolvableDealTests`, `SolvableDealAppTests`, `SolverHintTests`, `SolverInterruptTests`, `V112Stage2SolverAndSQLiteTests`, `V112Stage2SolverAppTests`. The overnight benchmark is `scripts/solver-overnight-benchmark.swift` and stays off unless that script is run. |
| Persistence, SQLite, local data | `PersistenceTests`, `LegacyMigrationRegressionTests`, `LocalSyncGroundworkTests`, `LocalDataStage2AppTests`, `V112Audit1SQLiteTests` |
| Update check | `V112Stage3UpdateCheckTests`, `V112Stage3UpdateAppTests` |
| Localization and text | `LocalizationTests`, `PortugueseGameNameReviewTests`, `TextualConsistencyStage3Tests`, `BrandAndLocalizationRegressionTests`, `TextualConsistencyStage3AppTests`, `V112Audit3TextualTests`, `V213Audit3TextualTests` |
| App Intents and voice | `AppIntentsStage3Tests`, `AppIntentsLookupAndVoiceTests` |
| Menus, Help, What's New, sidebar | `MenuCommandTests`, `V112Audit2UIMenuBarTests`, `V20Audit2UIMenuBarTests` (About tab accessibility order, scroll position, tab labels, Privacy text, What's New 2.0.0 rows, update item in the live menu bar), `V213Audit2UIMenuBarTests` (Tall Columns in Settings and the Game menu, live menu bar in English and Brazilian Portuguese), `HelpWindowTests`, `WhatsNewTests`, `SearchFocusTests`, `SidebarSearchOrderTests`, `SidebarSnapshotTests`, `InterfaceRoundTests` |
| Accessibility | `Audit1AccessibilityMenuTests`, `SidebarGameRowAccessibilityTests` |
| Pointer, motion, dealing | `DragAndReturnTests`, `DragHaloPreviewTests`, `KlondikeMotionTests`, `MotionProbeTests`, `WindowAndMotionTests`, `WasteFanTests`, `WasteDealTableauLiftTests`, `StockDealCountdownTests`, `Draw3WasteCounterTests`, `SpiderGatherTests`, `DealConfirmationTests`, `PlayAssistAndUniverseTests`, `MoveHistoryExportTests` |
| Tall Columns and flying-card layers | `FlyingCardCompressionZOrderTests`, `TallColumnBehaviorSettingsTests`, `V213Audit1CoverageTests` (deterministic pre-flight holds, every card spacing, persistence in both directions, hosted table scrolling, Spider gather start), `FeedbackBatchDec29Tests`, `CascadeZOrderRegressionTests`, `MultiCardZOrderTests` |
| Window chrome | `V112FocusChromeTests`, `WindowAndMotionTests` |
| Metal, decks, tables | `MetalFoundationTests`, `MetalPhase2Tests`, `MetalPhase3Tests`, `MetalPhase4Tests`, `MetalDecoratorLayeringTests`, `MetalFreezeThawTests`, `MetallicBackgroundTests`, `MetallicCardReflectionTests`, `RayTracingLandingLightingTests`, `RenderingSafetyRegressionTests`, `FriscoDeckTests`, `FriscoMarginTests`, `FriscoRayTracingSettingsTests`, `AllVariantsVisualRegressionTests`, `AllVariantsBoundsAuditTests` |
| Sound | `CC0SoundEngineTests`, `OpeningDealSoundAndReserveTests`, `TestHostSoundMuteTests` |
| Diagnostics and FPS HUD | `DiagnosticsTests`, `FPSHUDTests` |
| Mac App Store, privacy link, Tip Jar | `TipJarTests`, `V20Audit1CoverageTests` (About tabs hosted headless, StoreKit linkage), `V20Audit1TipJarStoreTests` (StoreKit Testing, compiled only with `GLASS_SOLITAIRE_TIP_JAR`, so it is not part of the default suites). `TipJarTests` checks that the Tip Jar sources are gated on `GLASS_SOLITAIRE_TIP_JAR` and that no build configuration defines it; `V20Audit1CoverageTests` checks that neither default build links StoreKit |
| Release regression suites | `V111RegressionTests`, `V111CoverageAuditTests`, `V111Stage1ReleaseCoverageTests`, `V112Audit1CoverageTests`, `V112ReviewFixTests`, `V112ReviewFixAppTests` |

When a feature changes, update or add tests in the matching area, and check for stale tests that still expect the old behavior. See [agents/audit-1-regression-coverage.md](agents/audit-1-regression-coverage.md).

## Documentation checks

```bash
swift scripts/validate-docs.swift
swift scripts/validate-docs.swift --search <keyword>
```

The validator checks links and repository paths in `AGENTS.md` and `docs/`, and that every Markdown file under `docs/tech/` is listed in `docs/tech/_index.md`. See [documentation.md](documentation.md).
