# Interface, windows, and menu bar

The interface is SwiftUI with AppKit where SwiftUI does not reach (window chrome, pointer routing, panels). Window chrome itself is in [window-chrome.md](window-chrome.md).

## Scenes

`GlassSolitaireMainApp` (`Sources/GlassSolitaireApp/GlassSolitaireApp.swift`) declares three scenes:

| Scene | Content | Notes |
| --- | --- | --- |
| `WindowGroup(id: GameWindows.sceneID)` | `ContentView` | Default size 1200 × 800, minimum 960 × 640. Hosts the menu bar through `GameCommands`. |
| `Window(…, id: HelpWindow.sceneID)` | `HelpView` | Default size 1000 × 700, with `.commandsRemoved()`. |
| `Settings` | `SettingsWindowView` | The macOS Settings window (`⌘,`). |

`AppDelegate` keeps the app running after the game window closes. A Dock click, `⌘N`, or Window > Show Game (`⇧⌘0`) reopens the same deal (`GameWindows.reopen()`). Window tabbing is off. While tests run, the app uses the accessory activation policy. `GameWindowBridge` registers the SwiftUI openers for the game window, Help, and Settings (`SettingsWindowOpener`).

`ContentView` presents the sheets: Statistics (`StatsSheet`), What's New (`WhatsNewSheet`), About (`AboutSheet`), Find Solvable Deals (`SolvableSearchSheet`), the update check result (`UpdateCheckResultSheet`), the solver interrupt confirmation, and the deal replacement confirmation. The update notice banner sits at the top.

Other messages use `CenteredAlert` (`Sources/GlassSolitaireApp/CenteredAlert.swift`) instead of the system `NSAlert`, which has been left-aligned since macOS 26. It is an `NSPanel` hosting `CenteredAlertView`, laid out like `UpdateCheckResultSheet`: app icon, title, message, and buttons, all centered. It is shown as a native sheet with `beginSheet` on the window the action came from (the key window, its parent if that is a sheet, the main window, or another visible titled window), so it slides in and out like the About and update result sheets. The button calls `endSheet`, and the nested modal session ends only in `beginSheet`'s completion handler, after the exit animation; the sheet path never calls `orderOut`. Only when no visible window exists does it fall back to a standalone panel with `animationBehavior = .alertPanel`. A second request while an alert is showing returns the cancel index. Return activates the default button and Esc the cancel button. Call sites: the diagnostics logging-off prompt and a failed diagnostics export (`DiagnosticsExport.swift`), a failed move history export (`MoveHistoryView.swift`), and an invalid custom table image (`AppModel.presentCustomTableBackgroundError()`). The single-button label is `alert.ok`. While tests run, `CenteredAlert.run` opens no window and returns the cancel index. Headless coverage is in `Tests/GlassSolitaireAppTests/CenteredAlertTests.swift`. The former SwiftUI system dialogs are centered sheets with the same `CenteredAlertView`: the solver interrupt confirmation (`confirmSolverCancel`) and the deal replacement confirmation (`confirmDealAction`) in `GlassSolitaireApp.swift`, and Erase Local Data in `SoundSettingsView.swift`. Erase Local Data keeps its red destructive cue (`kind: .destructive`) and is not activated by Return. These sheets set `interactiveDismissDisabled()`, so only their buttons close them; the solver sheet still resolves through `solverDialogDismissed()` when it closes.

`GameSplitView` is a plain `HStack`, not `NavigationSplitView`, because the split view kept installing a toolbar. The sidebar is 292 pt wide (`GameSplitView.sidebarWidth`) over a native `.sidebar` visual effect, and slides with `TableMotion.reflow`. `model.columnVisibility` drives it from the bottom-left button and from View > Show/Hide Sidebar.

## Sidebar

`GameBrowser` (`BrowserView.swift`) has two pages (`SidebarPage`): Games and Current Game. The segmented control starts 52 pt below the window top, to clear the traffic lights the way Finder does.

### Games page

- `SidebarCommands`: Surprise Me (blue prominent Liquid Glass button, `sidebarButtonChrome(prominent:)`), then the All Games / Favorites filter.
- Search field bound to `model.searchText`. `⌘F` focuses it (`focusGameSearch()`).
- Games grouped by category. `AppModel.sidebarSnapshot()` computes the visible games once per change of search text, favorites filter, favorites, or language, and caches the result.
- `GameRow` highlights the open game. When nothing matches, the list is replaced by `ContentUnavailableView`, and the search field stays so the query can be cleared.
- `SidebarSearchFocus` (`GlassSolitaireApp.swift`) ends text editing when a click lands outside the field, so `H` and Space reach the table again.

### Current Game page

A segmented control switches between Actions and Solver (`CurrentSection`, `SolverModel.swift`).

- Actions: Deal group (New Deal, New Solvable Deal when offered, Restart Deal, deal number field with previous and next buttons, Back), Play group (Undo, Redo, Hint, Auto-complete, Deal from Stock), Info group (Move History, Rules, Statistics).
- Solver (`SolverPane`): warning and caveat, the solver strategy menu with its note, Check Deal or progress with Cancel, the verdict, Solver as Hint, Automatic Solver, and, for games in `SolvableDealGames`, Find Solvable Deals with the status line and `SolvableSearchIndicator`.

Solver behavior is in [engine-and-solvers.md](engine-and-solvers.md).

## Table

`TableScreen` and `TableCanvas` (`TableView.swift`) host the Metal table. `TableGeometry` (`TableGeometry.swift`) computes card, slot, and column frames from the `LayoutMap`, card spacing, and the visible area, and answers hit tests (`TableHit`). `WasteFan` lays out the Draw 3 waste fan. `TableBottomLeadingControls` (`FPSHUDOverlay.swift`) holds the round sidebar button and the status pill. The win card (`WinOverlay`) offers New Deal.

Pickers shared by Settings and the Game menu live in `TableView.swift`: `CardsetPicker`, `TablePicker`, `SoundPicker`, `CardSpacingPicker`, `SoundSetPicker`, `HintModePicker`, and `SettingsSwitchRow`.

## Settings

`SettingsWindowView` (`SoundSettingsView.swift`) has four tabs:

| Tab | Content |
| --- | --- |
| Appearance (`GeneralSettingsTab`) | Deck, table, card spacing, Frisco Internal Light and Ray Tracing (`FriscoDeckOptions`); Performance: FPS HUD; Play: automatic hints; Updates: Check for updates automatically (direct-download builds only). |
| Sound (`SoundSettingsTab`) | Sound on/off, sound pack, reversed undo, per-event rows. See [audio.md](audio.md). |
| Data (`DataSettingsTab`) | Solver deals count, Export Solver Deals…, Import & Reconcile Solver Deals…, Erase Local Data…. See [persistence.md](persistence.md). |
| Diagnostics (`DiagnosticsSettingsTab`) | Diagnostics logging switch, export, reveal, and clear. See [diagnostics.md](diagnostics.md). |

## Help, About, What's New

- Help (`HelpView.swift`, `HelpContent.swift`, `HelpStrings.swift`): a sidebar of topics (`HelpTopic`): Getting Started, Keyboard Shortcuts, Hints & Solver, Math of Deals & the Solver, Appearance, Spacing & Sounds, Diagnostics & Privacy, and Current Game Rules (`CurrentGameRulesCard`). Shortcuts are drawn as key caps (`KeyCap`) with Apple symbols. `HelpWindow.open()` opens or brings it forward. `⌘?` is caught by `GameWindows.installKeyMonitor()` across keyboard layouts.
- About (`AboutView.swift`): `AboutSheet` tabs (`AboutTab`), in order. Direct-download builds: **Credits | Privacy | Algorithms** / **Créditos | Privacidade | Algoritmos**. Mac App Store builds show the same three tabs. The fourth tab, **Support** / **Apoiar**, appears only when the Tip Jar is compiled in (`#if GLASS_SOLITAIRE_TIP_JAR`), which no release configuration does. The segmented control is 460 pt wide inside the 520 pt sheet, so the four Portuguese labels fit without truncation. Algorithms describes the exact and heuristic searches and keeps the solver credits. Each tab has its own scroll view and keeps its scroll position. Only the visible tab is in the VoiceOver order: SwiftUI `accessibilityHidden` on a `ScrollView` does not reach the AppKit scroll view, so `ScrollAccessibilityVisibility` marks the enclosing `NSScrollView` of each inactive tab as accessibility hidden.
- Credits keeps the original project, card, graphics, sound, SQLite, and AI notes, plus the solver credits. It does not include the privacy link or the Tip Jar.
- Privacy summarizes that the app stays on this Mac, with no analytics, telemetry, accounts, or tracking, and that diagnostic logging is off by default and stays local unless a report is exported. Builds with the Tip Jar compiled in (`#if GLASS_SOLITAIRE_TIP_JAR`) add one sentence that optional tips in Support are processed by Apple through StoreKit. **Read full Privacy Policy** / **Ler Política de Privacidade completa** is an accent-colored link to `PRIVACY.md` on GitHub.
- Support, the Tip Jar, exists only in builds compiled with `GLASS_SOLITAIRE_TIP_JAR` (off by default; see [release-pipeline.md](release-pipeline.md#tip-jar-gated-and-off-by-default)) and hosts **Support Development** / **Apoiar o desenvolvimento** (`TipJarSection`). The copy says tips are optional and unlock nothing. Three consumable tips are compact `ProductView` rows, in the order `io.glasssolitaire.mac.tip.small`, `.medium`, `.large` (`TipJarStore`). While products load, a small progress view is shown. If they cannot load, the section says so and offers **Try Again** / **Tentar de novo**. A finished tip shows a thank-you, a pending purchase says it is waiting, and a failure says the tip did not go through. Cancel leaves no message. `TipJarStore.shared.startTransactionListener()` starts at launch and finishes verified `Transaction.updates`. Builds without `GLASS_SOLITAIRE_TIP_JAR`, including `Release` and `Release-MAS`, contain none of this UI and do not link StoreKit.
- What's New (`WhatsNewView.swift`): `WhatsNewRelease.currentID` is `2.1.2`, matching `MARKETING_VERSION` 2.1.2 (build 11). The sheet shows once per release unless tests are running. A native segmented control splits the sheet into two tabs: Features / Novidades (`whatsNew.tab.features`) and Fixes / Correções (`whatsNew.tab.fixes`). Only the selected tab's rows are in the view tree, so VoiceOver never reaches the other tab. The Features tab lists end-user highlights only. Since 2.1.2 both editions lead with the Sky background (`sky`, `cloud.sun`), solver hints that stay in sync with the solution path (`solverhint`, `lightbulb`), and clearer red and black suits on the Cathédrale deck (`cathedraleinks`, `suit.diamond`); the Fixes tab leads with tall columns that fit the window (`tallcolumns`, `arrow.up.and.down`), the play clock that keeps counting after returning from another app (`playclock`, `clock`), and the smoother Spider victory cascade with Ray Tracing (`cascade`, `wand.and.stars`). In Mac App Store builds, where 2.0.0 is the first store release, it showcases Frisco Liquid Glass and Metal Ray Tracing (`glass`, `sparkles`), the 220 games and built-in solver (`games`, `suit.spade`), metallic tables such as Itanhaém and custom photos (`tables`, `photo.on.rectangle`), private offline play (`private`, `hand.raised`, with no mention of tips while the Tip Jar is off), and the native Mac experience (`native`, `macwindow`). In direct-download builds it lists the Privacy tab in About (`privacytab`, `hand.raised`), the sidebar and board moving together (`sidebar`, `sidebar.leading`), and smoother card motion (`motion`, `wand.and.stars`). The Fixes tab lists the Draw 3 / Canfield waste counter (`draw3`, `square.stack`), aligned foundations and no scrollbar flash on sidebar toggle (`reflow`, `rectangle.split.2x1`), reliable dragging in Russian Solitaire (`drag`, `hand.draw`), card order on pile landings (`layering`, `square.3.layers.3d`), and VoiceOver in About (`voiceover`, `accessibility`). The 1.1.2 strings stay in the catalog but are no longer shown. `WhatsNewSheet` keeps a 560 pt width and sizes its height naturally to the rows of the selected tab. In `TableScreen`, the board `ScrollView` enables horizontal scrolling and indicators only when the fitted board width exceeds the available width, preventing a horizontal scrollbar flash when closing the sidebar.

## Universal menu bar

`GameCommands` (`GlassSolitaireApp.swift`) builds the menu bar. Shortcuts come from `MenuCatalog.shortcut(for:)` (`MenuCommands.swift`) through the `MenuKey` modifier, so menus and tests share one table. Help lists the same shortcuts with Apple symbols.

| Menu | Items |
| --- | --- |
| Glass Solitaire | About Glass Solitaire (replaces the app info item); Check for Updates… (direct-download builds only, disabled while checking); Settings… (`⌘,`). |
| File (replaces New) | New Deal (`⌘N`), New Deal Immediately (`⌃⌘N`), New Solvable Deal (`⌥⌘N`, only when offered), Restart Deal (`⌘R`), Previous Deal (`⌥⌘[`), Next Deal (`⌥⌘]`), Surprise Me (`⇧⌘N`), Back (`⌘[`). |
| Edit | Undo (`⌘Z`), Redo (`⇧⌘Z`); Find Game (`⌘F`) after the text editing group. |
| View (replaces Sidebar) | Show/Hide Sidebar (`⌃⌘S`), Games (`⌘1`), Current Game (`⌘2`), FPS HUD (`⌥⌘F`). |
| Game (`CommandMenu`) | Hint (`H`), Auto-complete, Deal from Stock (Space); Deal Number; Solver submenu: Check Deal (`⌥⌘C`), Stop Solver (`⌘.`), Solver as Hint, Automatic Solver, Find Solvable Deals; Rules (`⌥⌘R`), Statistics; Favorites filter, Add/Remove Favorite; Games submenu by category; deck, table (`TableMenuPicker`), card spacing, Frisco options (`FriscoMenuOptions`); sound and sound pack; automatic hints. |
| Window | Show Game (`⇧⌘0`), after the window arrangement group. |
| Help | Glass Solitaire Help (`⌘?`), What's New in Glass Solitaire, Export Diagnostics…. |

Disabled states follow the model: deal commands are disabled while `isReplaying`; Undo and Redo follow `canUndo` and `canRedo`; Previous and Next Deal follow `canStepToPreviousDeal` and `canStepToNextDeal`; Back follows `canReturnToPreviousGame`; Deal from Stock follows `canDealStock`; Hint and Auto-complete are disabled while replaying or after a win; Stop Solver is disabled unless `solverRunning`; Solver as Hint and Automatic Solver follow their availability.

Rules uses `⌥⌘R` because `⌘?` is the standard Help shortcut. `⌥⌘F` is free because `⌘F` is Find Game and `⌃⌘F` is full screen.

When no game window is visible, `GameWindows.installKeyMonitor()` makes `⌘N` and `⇧⌘0` reopen the window instead of beeping.

Any UI or menu change should be checked against this table, the Help shortcut list, and the menu tests. See [agents/audit-2-ui-hig-menu-bar.md](agents/audit-2-ui-hig-menu-bar.md).

## Tests

`Tests/GlassSolitaireAppTests/`: `MenuCommandTests`, `V112Audit2UIMenuBarTests`, `V20Audit2UIMenuBarTests`, `Audit1AccessibilityMenuTests`, `HelpWindowTests`, `WhatsNewTests`, `SearchFocusTests`, `SidebarSearchOrderTests`, `SidebarSnapshotTests`, `SidebarGameRowAccessibilityTests`, `InterfaceRoundTests`, `TableScaleTests`, `CarpetLayoutScaleTests`.
