# Test schedule

This page says when to run each suite or file. Commands and headless rules stay in [testing.md](testing.md). The full pre-release suite still runs every test after visual approval.

Three buckets:

| Bucket | When to run |
| --- | --- |
| Daily-fast | Every change, after a Release build. Logic, rules, persistence, localization, and short checks. No window capture. |
| Visual validation | After a UI, layout, motion, or rendering change, and again with the human Release check. Hosted windows, Metal offscreen pixels, and frame probes. |
| Full pre-release | After visual approval, before the four audits. Slow solvers, the 220-game visual and bounds audits, live capture, and the versioned audit suites. |

A suite in Daily-fast or Visual validation also runs in the full pre-release suite. Screen-capture tests need a live window server. If capture cannot run, skip those tests and record that; do not loop them.

Free `@Test` functions have no suite name. Filter them as `GlassSolitaireAppTests/<functionName>()`, including the parentheses. Files that use free functions are listed by file name. `AppKitTurnstile.swift` and `LegacyWindowCapture.swift` are helpers, not suites.

## Daily-fast

Engine files: `AppIntentsLookupAndVoiceTests`, `AssetLibraryTests`, `CalculationFamilyTests`, `CanfieldAndPairingTests`, `CatalogRegressionTests`, `CathedraleDeckTests`, `ClosingFamilyTests`, `CoreTests`, `FortyThievesFamilyTests`, `FreeCellFamilyTests`, `GameSearchEngineTests`, `GameSearchIndexTests`, `GameplayEdgeCaseRegressionTests`, `KlondikeFamilyTests`, `LayoutIntegrityTests`, `LegacyMigrationRegressionTests`, `LocalSyncGroundworkTests`, `LocalizationTests`, `MontanaFamilyTests`, `MultilingualGameSearchTests`, `OpenTableauFamilyTests`, `PersistenceTests`, `PickupTests`, `PortugueseGameNameReviewTests`, `SolvableDealTests`, `SpecialtyGameTests`, `SpiderFamilyTests`, `TableauGameTests`, `TerraceFamilyTests`, `TextualConsistencyStage3Tests`, `V112Audit1SQLiteTests`, `V112ReviewFixTests`, `V112Stage3UpdateCheckTests`, `V211CathedraleBackLuminanceTests`, `YukonFamilyTests`.

App logic: `AppIntentsStage3Tests`, `BrandAndLocalizationRegressionTests`, `CC0SoundEngineTests` (clip choice, pack defaults, reversed undo), `CenteredAlertTests`, `DealConfirmationTests`, `DiagnosticsTests`, `FPSHUDTests`, `HelpWindowTests`, `HintCycleAndSpacingTests` (`BundledSoundTests`, `HintCycleTests`, `CardSpacingTests`), `LocalDataStage2AppTests`, `MenuCommandTests`, `MoveHistoryExportTests`, `OpeningDealSoundAndReserveTests`, `P2PolishTests`, `Phase11Tests`, `PlayAssistAndUniverseTests`, `SidebarSearchOrderTests`, `SidebarSnapshotTests`, `SolvableDealAppTests`, `SolverInterruptTests`, `TableScaleTests`, `TallColumnBehaviorSettingsTests` in `FlyingCardCompressionZOrderTests.swift`, `TextualConsistencyStage3AppTests`, `TipJarTests`, `V112Audit2UIMenuBarTests`, `V112Audit3TextualTests`, `V112ReviewFixAppTests`, `V112Stage3UpdateAppTests`, `V211SavesAndWonDealsTests`, `V213Audit3TextualTests`, `WhatsNewTests`.

`Batch3NativeAuditTests.swift` is Daily-fast except `voiceOverSelectThenDropMovesTheCard()`, `voiceOverDropOnEmptyColumnAndBlockedDropAnnounces()`, and `voiceOverDefaultActionAutoMovesAndStockDeals()`, which apply moves on an `AppModel`. Those three stay with Visual validation only if a motion change needs them; otherwise they run in the full suite.

## Visual validation

Window, motion, and layout: `Audit1AccessibilityMenuTests`, `Batch1AuditFixesTests`, `CarpetLayoutScaleTests`, `CascadeZOrderRegressionTests`, `Draw3WasteCounterTests`, `DragAndReturnTests`, `DragHaloPreviewTests`, `FeedbackBatchDec29Tests`, `FlyingCardCompressionZOrderTests`, `HintCycleAndSpacingTests` (`CardSpacingCapture`), `HitOffsetProbe.swift`, `InterfaceRoundTests.swift`, `KlondikeMotionTests.swift`, `MegaV6Tests`, `MotionProbeTests.swift`, `MultiCardZOrderTests`, `Phase10Tests.swift`, `Phase12Tests.swift`, `Phase13Tests.swift`, `SearchFocusTests`, `SidebarGameRowAccessibilityTests`, `SpiderGatherTests.swift`, `StockDealCountdownTests`, `V112FocusChromeTests`, `V20Audit1CoverageTests`, `V20Audit2UIMenuBarTests`, `V20TableMotionAndLayoutRegressionTests`, `V213Audit1CoverageTests`, `V213Audit2UIMenuBarTests`, `WasteDealTableauLiftTests`, `WasteFanTests`, `WindowAndMotionTests.swift`.

Metal and decks: `Batch2AuditFixesTests.swift` (`metalRendererReusesCardInstanceBuffersAcrossFrames()`, `cardAtlasUpdatesOnlyBackSliceWhenOnlyFeltThemeChanges()`, `shaderOpaqueInteriorEarlyOutPreservesCardAndSoftShadow()`), `FriscoDeckTests`, `FriscoMarginTests`, `FriscoRayTracingSettingsTests`, `MetalDecoratorLayeringTests`, `MetalFoundationTests`, `MetalFreezeThawTests`, `MetalPhase2Tests`, `MetalPhase3Tests`, `MetalPhase4Tests`, `MetallicBackgroundTests`, `MetallicCardReflectionTests`, `RayTracingLandingLightingTests`, `RenderingSafetyRegressionTests`, `Round2PreviewTests`.

`hintMessageIsMilkyLargeAndCentered()` and `overlapAutoCompleteLeavesTheFoundationQueenVisibleUntilTheKingLands()` are Visual validation. They wait for the status marker, the linger marker, and a stable plate capture. They keep the same contrast, placement, and paper-color checks.

## Full pre-release

Run the shared `GlassSolitaire` scheme, which includes Daily-fast and Visual validation, plus:

| Suite or file | Why it waits |
| --- | --- |
| `SolverTests` | Multi-second searches, including a 30 s coordinator budget. |
| `SolverHintTests.swift` | Each case solves a planted deal before checking the hint route. |
| `V112Stage2SolverAndSQLiteTests`, `V112Stage2SolverAppTests` | Heuristic solves of known deals and the solver-deal database. |
| `Batch2AuditFixesTests.swift` (`knownSolvableDealsCachesMergedResultsAndInvalidatesOnUpdate()`, `winnabilitySolverThrottlesProgressAndKeysAreDeterministic()`) | Solver cache and progress checks. |
| `AllVariantsVisualRegressionTests` | Opening layout and motion across the catalog. |
| `AllVariantsBoundsAuditTests` | Every variant, several window sizes and spacings. |
| `FriscoLiveCaptureTests` | Writes captures only when `GLASS_SOLITAIRE_CAPTURE_DIR` is set; otherwise it returns at once. |
| `V111CoverageAuditTests`, `V111RegressionTests`, `V111Stage1ReleaseCoverageTests` | Versioned release coverage. |
| `V112Audit1CoverageTests` | Headless audit coverage, including the DMG volume-icon generator. |
| `CC0SoundEngineTests` (`DynamicDealAudioTests`, `SingleVoiceSoundTests`, `WinningMoveSoundTests`) | Audio playback paths; keep volume 0 under the test host. |

`V20Audit1TipJarStoreTests` compiles only with `GLASS_SOLITAIRE_TIP_JAR`, so it is outside the default scheme.

## Swift Testing notes

- Prefer `@Suite` (and `@Suite(.serialized)` for AppKit) over free `@Test` functions. Several older files still use free functions.
- Keep the scheme non-parallel. Window and renderer tests also take `AppKitTurnstile`.
- Wait for the state the assertion needs: a marker, a settled frame, a captured plate, a landed card. A fixed `Task.sleep` is only a poll interval, with a deadline.
- Keep the existing `#expect` thresholds when a test misses because of timing.
- Isolate `AppModel` with `storeDirectory`. Keep windows transparent unless the check needs the screen.
- Tests stay silent. Audio checks keep clip and counter assertions at volume 0.
