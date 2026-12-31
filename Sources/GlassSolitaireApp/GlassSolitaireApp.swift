import AppIntents
import AppKit
import SwiftUI
import GlassSolitaireEngine

@main
struct GlassSolitaireMainApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        GameWindows.disallowTabbing()
    }

    var body: some Scene {
        WindowGroup(id: GameWindows.sceneID) {
            ContentView(model: AppRuntime.model)
        }
        .defaultSize(width: 1200, height: 800)
        .commands { GameCommands(model: AppRuntime.model) }

        Window(HelpContent.text("help.window", AppRuntime.model.catalogLanguage), id: HelpWindow.sceneID) {
            HelpView(model: AppRuntime.model)
        }
        .defaultSize(width: 1000, height: 700)
        .windowResizability(.contentMinSize)
        .commandsRemoved()

        Settings {
            SettingsWindowView(model: AppRuntime.model)
        }
    }
}

/// Closing the game window leaves the app running. A Dock click, or Show Game, brings that same deal back.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        if WhatsNewRelease.isRunningTests {
            NSApp.setActivationPolicy(.accessory)
        }
        GameWindows.disallowTabbing()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        GameWindows.disallowTabbing()
        GameWindows.installKeyMonitor()
        if let menu = NSApp.mainMenu {
            GameWindows.removeTabCommands(from: menu)
        }
        DiagnosticsService.shared.startMonitoring()
        #if GLASS_SOLITAIRE_TIP_JAR
        TipJarStore.shared.startTransactionListener()
        #endif
        Task { @MainActor in
            await AppRuntime.model.updateChecker?.checkAutomatically()
        }
        IntentDependencies.register(AppRuntime.model)
        let language = AppRuntime.model.catalogLanguage
        Task { await SolitaireSpotlightIndexer.indexAllGames(language: language) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        GameWindowPolicy.quitsWhenLastWindowCloses
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if GameWindowPolicy.action(for: .dock, gameWindowVisible: flag) == .reopen {
            GameWindows.reopen()
            return false
        }
        return true
    }

    @objc func showHelp(_ sender: Any?) {
        HelpWindow.open()
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppRuntime.model.stopSolvableSearchForQuit()
        AppRuntime.model.persist()
    }
}

@MainActor
enum AppRuntime {
    static let model = AppModel()
}

struct ContentView: View {
    @Bindable var model: AppModel

    var body: some View {
        GameSplitView(model: model)
            .frame(minWidth: 960, minHeight: 640)
            .background { GameWindowBridge() }
            .overlay(alignment: .top) {
                UpdateNoticeBanner(model: model)
                    .animation(.snappy, value: model.updateChecker?.notice)
            }
            .onAppear { SidebarSearchFocus.install() }
            .sheet(isPresented: $model.showStats) {
                StatsSheet(model: model)
            }
            .sheet(isPresented: $model.showWhatsNew, onDismiss: { WhatsNewRelease.markSeen() }) {
                WhatsNewSheet(model: model)
            }
            .onAppear {
                if WhatsNewRelease.shouldShowAutomatically() {
                    model.showWhatsNew = true
                }
            }
            .sheet(isPresented: $model.showAbout) {
                AboutSheet(model: model)
            }
            .sheet(isPresented: $model.showSolvableSearch) {
                SolvableSearchSheet(model: model)
            }
            .sheet(isPresented: Binding(
                get: { model.updateCheckResult != nil },
                set: { if !$0 { model.updateCheckResult = nil } }
            )) {
                if let outcome = model.updateCheckResult {
                    UpdateCheckResultSheet(model: model, outcome: outcome)
                }
            }
            .sheet(isPresented: $model.confirmSolverCancel) {
                CenteredAlertView(
                    title: model.text("solver.interrupt.title"),
                    message: model.text("solver.interrupt.message"),
                    buttons: [
                        CenteredAlertButton(title: model.text("solver.interrupt.confirm"), kind: .default),
                        CenteredAlertButton(title: model.text("solver.interrupt.cancel"), kind: .cancel),
                    ]
                ) { choice in
                    model.interruptChoice = choice == 0 ? .proceed : .cancel
                    model.confirmSolverCancel = false
                }
                .interactiveDismissDisabled()
            }
            .onChange(of: model.confirmSolverCancel) { _, shown in
                // The button sets the choice in the same turn. Resolve on the next
                // turn so a dismiss notification cannot clear the choice first.
                guard !shown else { return }
                Task { @MainActor in
                    model.solverDialogDismissed()
                }
            }
            .sheet(isPresented: Binding(
                get: { model.solverPathLostAlert != nil },
                set: { if !$0 { model.dismissSolverPathLostAlert() } }
            )) {
                if let alert = model.solverPathLostAlert {
                    let isUnwinnable = alert.verdict == .unwinnable
                    let title = model.text(
                        isUnwinnable ? "solver.pathLost.unwinnable.title" : "solver.pathLost.undetermined.title"
                    )
                    let message = model.text(
                        isUnwinnable ? "solver.pathLost.unwinnable.message" : "solver.pathLost.undetermined.message"
                    )
                    let buttons: [CenteredAlertButton] = alert.rewindUndoDepth != nil
                        ? [
                            CenteredAlertButton(title: model.text("solver.pathLost.rewind"), kind: .default),
                            CenteredAlertButton(title: model.text("solver.pathLost.keepPlaying"), kind: .cancel),
                        ]
                        : [
                            CenteredAlertButton(title: model.text("solver.pathLost.ok"), kind: .default),
                        ]
                    CenteredAlertView(
                        title: title,
                        message: message,
                        buttons: buttons
                    ) { choice in
                        if alert.rewindUndoDepth != nil && choice == 0 {
                            model.rewindToLastPredictableMove()
                        } else {
                            model.dismissSolverPathLostAlert()
                        }
                    }
                    .interactiveDismissDisabled()
                }
            }
            .sheet(isPresented: $model.confirmDealAction) {
                CenteredAlertView(
                    title: model.dealConfirmationTitle,
                    message: model.dealConfirmationMessage,
                    buttons: [
                        CenteredAlertButton(title: model.dealConfirmationConfirmLabel, kind: .default),
                        CenteredAlertButton(title: model.text("deal.confirm.cancel"), kind: .cancel),
                    ]
                ) { choice in
                    if choice == 0 {
                        model.confirmPendingDealAction()
                    } else {
                        model.cancelPendingDealAction()
                    }
                }
                .interactiveDismissDisabled()
            }
    }
}

/// The window keeps the traffic lights and no toolbar. The game name stays the window title
/// for the Window menu and Mission Control, and is hidden visually.
struct GameSplitView: View {
    @Bindable var model: AppModel
    /// Same ideal width NavigationSplitView used for the sidebar column.
    static let sidebarWidth: CGFloat = 292

    var body: some View {
        // A plain row instead of NavigationSplitView: the split view kept installing its own
        // toolbar (and, in fullscreen, its title-bar strip with a sidebar toggle) into a window
        // that has no toolbar. The sidebar is driven only by model.columnVisibility, which the
        // bottom-left pill and View > Show/Hide Sidebar both change.
        let shown = !model.sidebarIsHidden
        HStack(spacing: 0) {
            GameBrowser(model: model)
                .frame(width: Self.sidebarWidth)
                .frame(maxHeight: .infinity)
                .background { SidebarBackdrop() }
                .overlay(alignment: .trailing) {
                    Rectangle()
                        .fill(Color.primary.opacity(0.12))
                        .frame(width: 1)
                        .allowsHitTesting(false)
                }
                .frame(width: shown ? Self.sidebarWidth : 0, alignment: .leading)
                .clipped()
                .allowsHitTesting(shown)
                .accessibilityHidden(!shown)
            TableScreen(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(TableMotion.reflow, value: shown)
        .ignoresSafeArea()
        .navigationTitle(model.gameTitle(model.game.metadata))
    }
}

/// Native sidebar material behind the game browser, the same vibrancy NavigationSplitView used.
private struct SidebarBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

@MainActor
struct GameCommands: Commands {
    var model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(model.text("about.menu")) { model.showAbout = true }
        }
        CommandGroup(after: .appInfo) {
            // Direct-download builds only. Mac App Store builds update through the App Store.
            if model.updateChecksSupported {
                Button(model.text("update.menu")) { model.checkForUpdatesFromMenu() }
                    .disabled(model.updateChecker?.isChecking ?? false)
            }
        }
        CommandGroup(replacing: .newItem) {
            Button(model.text("toolbar.newDeal")) { GameWindowActions.newDealOrShow(model: model) }
                .modifier(MenuKey(action: .newDeal))
                .disabled(model.isReplaying)
            Button(model.text("menu.newDealImmediate")) { GameWindowActions.newDealImmediateOrShow(model: model) }
                .modifier(MenuKey(action: .newDealImmediate))
                .disabled(model.isReplaying)
            if model.solvableDealsAvailable {
                Button(model.text("solvable.newDeal")) { model.requestNewSolvableDeal() }
                    .modifier(MenuKey(action: .newSolvableDeal))
                    .disabled(model.isReplaying)
            }
            Button(model.text("toolbar.restartDeal")) { model.requestRestartDeal() }
                .modifier(MenuKey(action: .restartDeal))
                .disabled(model.isReplaying)
            Button(model.text("deal.previous")) { model.stepDeal(by: -1) }
                .modifier(MenuKey(action: .previousDeal))
                .disabled(!model.canStepToPreviousDeal)
            Button(model.text("deal.next")) { model.stepDeal(by: 1) }
                .modifier(MenuKey(action: .nextDeal))
                .disabled(!model.canStepToNextDeal)
            Divider()
            Button(model.text("toolbar.surprise")) { model.requestSurpriseMe() }
                .modifier(MenuKey(action: .surprise))
                .disabled(model.isReplaying)
            Divider()
            Button(model.backHelp()) { model.returnToPreviousGame() }
                .modifier(MenuKey(action: .back))
                .disabled(!model.canReturnToPreviousGame)
        }
        CommandGroup(replacing: .undoRedo) {
            Button(model.text("toolbar.undo")) { model.undo() }
                .modifier(MenuKey(action: .undo))
                .disabled(!model.canUndo)
            Button(model.text("toolbar.redo")) { model.redo() }
                .modifier(MenuKey(action: .redo))
                .disabled(!model.canRedo)
        }
        CommandGroup(after: .textEditing) {
            Button(model.text("menu.find")) { model.focusGameSearch() }
                .modifier(MenuKey(action: .find))
        }
        CommandGroup(replacing: .sidebar) {
            Button(model.sidebarToggleTitle()) { model.toggleSidebar() }
                .modifier(MenuKey(action: .toggleSidebar))
            Divider()
            Button(model.text("sidebar.games")) { model.showSidebarPage(.games) }
                .modifier(MenuKey(action: .gamesPage))
            Button(model.text("sidebar.current")) { model.showSidebarPage(.current) }
                .modifier(MenuKey(action: .currentPage))
            Divider()
            Toggle(
                model.text("menu.fpsHUD"),
                isOn: Binding(
                    get: { model.profile.showFPSHUD },
                    set: { on in MainActor.assumeIsolated { model.setFPSHUD(on) } }
                )
            )
            .modifier(MenuKey(action: .toggleFPSHUD))
        }
        CommandMenu(model.text("menu.game")) {
            Button(model.text("toolbar.hint")) { model.showHint() }
                .modifier(MenuKey(action: .hint))
                .disabled(model.isReplaying || model.game.state.won)
            Button(model.text("toolbar.autoComplete")) { model.autoComplete() }
                .modifier(MenuKey(action: .autoComplete))
                .disabled(model.isReplaying || model.game.state.won)
            Button(model.text("menu.dealFromStock")) { model.dealStock() }
                .modifier(MenuKey(action: .dealStock))
                .disabled(!model.canDealStock)
            Divider()
            Button(model.text("menu.dealNumber")) { model.focusDealNumber() }
                .modifier(MenuKey(action: .dealNumber))
                .disabled(model.isReplaying)
            Divider()
            Menu(model.text("solver.section")) {
                Button(model.text("solver.check")) { model.startManualSolver() }
                    .modifier(MenuKey(action: .checkDeal))
                    .disabled(model.isReplaying || model.solverRunning)
                Button(model.text("menu.stopSolver")) { model.stopSolver() }
                    .modifier(MenuKey(action: .stopSolver))
                    .disabled(!model.solverRunning)
                Button(model.text("solver.mine")) { model.startMiningSolver() }
                    .disabled(!model.solverMiningOffered)
                    .help(model.text("solver.mineHelp"))
                Divider()
                Toggle(
                    model.text("solver.asHint"),
                    isOn: Binding(
                        get: { model.solverAsHint },
                        set: { value in
                            MainActor.assumeIsolated {
                                model.setSolverAsHint(value)
                            }
                        }
                    )
                )
                .disabled(!model.solverAsHintAvailable)
                Toggle(
                    model.text("solver.automaticMenu"),
                    isOn: Binding(
                        get: { model.automaticSolverSwitchOn },
                        set: { value in
                            MainActor.assumeIsolated {
                                model.setAutomaticSolver(value)
                            }
                        }
                    )
                )
                .disabled(!model.automaticSolverAvailable)
                if SolvableDealGames.includes(model.game.metadata.id) {
                    Divider()
                    Button(model.text("solvable.find")) { model.presentSolvableSearch() }
                }
            }
            Divider()
            Button(model.text("toolbar.rules")) { model.presentRules() }
                .modifier(MenuKey(action: .rules))
            Button(model.text("toolbar.statistics")) { model.showStats = true }
                .modifier(MenuKey(action: .statistics))
            Divider()
            Toggle(
                model.text("browser.favorites"),
                isOn: Binding(
                    get: { model.favoritesOnly },
                    set: { value in
                        MainActor.assumeIsolated {
                            model.favoritesOnly = value
                        }
                    }
                )
            )
            .modifier(MenuKey(action: .favorites))
            Button(model.profile.isFavorite(model.game.metadata.id) ? model.text("menu.removeFavorite") : model.text("menu.addFavorite")) {
                model.toggleFavorite(model.game.metadata.id)
            }
            .modifier(MenuKey(action: .toggleFavorite))
            Menu(model.text("sidebar.games")) {
                ForEach(GameMenuSections.all) { section in
                    Menu(model.categoryTitle(section.category)) {
                        ForEach(section.games) { meta in
                            Button(model.gameTitle(meta)) { model.selectGame(meta.id) }
                                .disabled(model.isReplaying)
                        }
                    }
                }
            }
            Divider()
            CardsetPicker(model: model)
            TableMenuPicker(model: model)
            CardSpacingPicker(model: model)
            TallColumnBehaviorPicker(model: model)
            FriscoMenuOptions(model: model)
            Divider()
            SoundPicker(model: model)
            SoundSetPicker(model: model)
            Divider()
            HintModePicker(model: model)
            DoubleClickAssistPicker(model: model)
            AutomaticAutoCompletePicker(model: model)
        }
        CommandGroup(after: .windowArrangement) {
            Button(model.text("menu.showGame")) { GameWindows.reopen() }
                .modifier(MenuKey(action: .showGame))
        }
        CommandGroup(replacing: .help) {
            HelpMenuButton(model: model)
            Divider()
            Button(model.text("whatsNew.menu")) { model.showWhatsNew = true }
            Divider()
            Button(model.text("diagnostics.exportMenu")) { model.exportDiagnostics() }
        }
    }
}

/// Holds the SwiftUI opener so a closed window can be created again. The model is the app singleton,
/// so the new window shows the deal that was already in progress.
private struct GameWindowBridge: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onAppear {
                GameWindows.register {
                    openWindow(id: GameWindows.sceneID)
                }
                HelpWindow.register {
                    openWindow(id: HelpWindow.sceneID)
                }
                SettingsWindowOpener.register {
                    openSettings()
                }
            }
    }
}

/// Clicks on the table do not take keyboard focus away from the sidebar search field.
/// H and Space are then inserted into the search. A query that matches nothing used to
/// remove the list that hosts the field, so the sidebar could not be cleared.
@MainActor
enum SidebarSearchFocus {
    private static var monitor: Any?

    static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            MainActor.assumeIsolated {
                resignIfClickLeavesText(event)
            }
            return event
        }
    }

    static func resignIfClickLeavesText(_ event: NSEvent) {
        guard let window = event.window else { return }
        guard window.firstResponder is NSTextView else { return }
        guard clickIsInsideTextInput(hitView(for: event), window: window) == false else { return }
        window.makeFirstResponder(nil)
    }

    static func hitView(for event: NSEvent) -> NSView? {
        guard let window = event.window, let content = window.contentView else { return nil }
        let inContent = content.convert(event.locationInWindow, from: nil)
        let inSuperview = content.superview?.convert(inContent, from: content) ?? event.locationInWindow
        return content.hitTest(inSuperview)
    }

    static func clickIsInsideTextInput(_ hit: NSView?, window: NSWindow) -> Bool {
        guard let hit else { return false }
        if let editor = window.firstResponder as? NSTextView {
            if hit === editor || hit.isDescendant(of: editor) { return true }
            if let field = editor.delegate as? NSTextField, hit === field || hit.isDescendant(of: field) {
                return true
            }
        }
        var current: NSView? = hit
        while let view = current {
            if view is NSTextField || view is NSTextView { return true }
            current = view.superview
        }
        return false
    }
}
