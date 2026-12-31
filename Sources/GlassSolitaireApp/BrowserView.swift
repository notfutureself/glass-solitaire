import SwiftUI
import GlassSolitaireEngine

/// The two sidebar pages. Launch stays on the game list. A new game or deal opens the current one.
/// Settings live in the macOS Settings window (⌘,).
enum SidebarPage: Hashable {
    case games
    case current
    /// No longer a sidebar page: settings moved to the Settings window. Kept so older review
    /// captures still compile; choosing it shows the current game.
    case settings
}

struct GameBrowser: View {
    @Bindable var model: AppModel
    @FocusState private var searchFocused: Bool
    @FocusState private var dealFocused: Bool

    var body: some View {
        // The header sits above the page in a stack, not over it as a safe-area inset, so a
        // scrolled list can never pass behind the header text, including in the floating sidebar.
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Picker(model.text("sidebar.games"), selection: $model.sidebarPage) {
                    Text(model.text("sidebar.games")).tag(SidebarPage.games)
                    Text(model.text("sidebar.current")).tag(SidebarPage.current)
                }
                .pickerStyle(.segmented)
                .controlSize(.regular)
                .labelsHidden()
                .padding(.horizontal, 10)
                // Clear the traffic lights, which sit over the sidebar now that the toolbar is gone.
                // Finder on macOS 26/27 starts its first sidebar row ("Recentes") 52 pt below the
                // window top, 18 pt under the traffic lights; match that breathing distance.
                .padding(.top, 52)
                .padding(.bottom, 8)
                .background(FrameMarker(name: "sidebar.tabs"))
            }
            Group {
                switch model.sidebarPage {
                case .games:
                    GamesPage(model: model, searchFocused: $searchFocused)
                case .current, .settings:
                    CurrentGamePage(model: model, dealFocused: $dealFocused)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .onChange(of: model.searchFocusID) { _, _ in
            Task { @MainActor in searchFocused = true }
        }
        .onChange(of: model.dealFocusID) { _, _ in
            Task { @MainActor in dealFocused = true }
        }
    }
}

/// A zero-cost view the tests use to read a control's frame. It fills its parent.
struct FrameMarker: NSViewRepresentable {
    var name: String

    func makeNSView(context: Context) -> NSView {
        let view = FrameMarkerView(frame: .zero)
        view.identifier = NSUserInterfaceItemIdentifier(name)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        view.identifier = NSUserInterfaceItemIdentifier(name)
    }
}

/// Sits behind a control so tests can read its frame. It does not take the click.
private final class FrameMarkerView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct GamesPage: View {
    @Bindable var model: AppModel
    var searchFocused: FocusState<Bool>.Binding

    var body: some View {
        // The list stays in place when the query matches nothing, so the field above can still be cleared.
        // Surprise Me, the favorites filter and the search field sit above the list, not over it.
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                SidebarCommands(model: model)
                TextField(model.text("browser.search"), text: $model.searchText)
                    .textFieldStyle(.roundedBorder)
                    .focused(searchFocused)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                    .background(FrameMarker(name: "sidebar.search"))
            }
        ScrollView {
            if model.visibleGames.isEmpty {
                ContentUnavailableView(
                    model.favoritesOnly ? model.text("browser.noFavorites") : model.text("browser.noMatches"),
                    systemImage: model.favoritesOnly ? "star" : "magnifyingglass",
                    description: Text(model.favoritesOnly ? model.text("browser.noFavoritesDetail") : model.text("browser.noMatchesDetail"))
                )
                .frame(maxWidth: .infinity, minHeight: 180)
                .padding(.horizontal, 10)
            } else {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(model.visibleCategories, id: \.self) { category in
                        Text(model.categoryTitle(category))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.top, 10)
                            .padding(.bottom, 4)
                        ForEach(model.games(in: category)) { meta in
                            GameRow(model: model, meta: meta)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(meta.id == model.game.metadata.id ? Color.accentColor.opacity(0.22) : Color.clear)
                                )
                                .padding(.horizontal, 6)
                        }
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .clipped()
        }
    }
}

/// Surprise Me stays the blue action. Favorites is a filter, not a second action:
/// one capsule, both choices visible, the active side marked.
private struct SidebarCommands: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 8) {
            Button {
                model.requestSurpriseMe()
            } label: {
                Label(model.text("toolbar.surprise"), systemImage: "dice")
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .sidebarButtonChrome(prominent: true)
            .background(FrameMarker(name: "sidebar.surprise"))
            .disabled(model.isReplaying)
            .help(model.text("toolbar.surpriseHelp"))

            SidebarGroupBreak()

            Picker(model.text("browser.favorites"), selection: $model.favoritesOnly) {
                Text(model.text("browser.allGames")).tag(false)
                Text(model.text("browser.favorites")).tag(true)
            }
            .pickerStyle(.segmented)
            .controlSize(.regular)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("sidebar.favorites.filter")
            .background(FrameMarker(name: "sidebar.favorites"))
            .help(model.text("browser.favorites"))
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

/// A line between neighboring groups. Options in the same group stay together.
private struct SidebarGroupBreak: View {
    var body: some View {
        Divider()
            .padding(.vertical, 2)
    }
}

/// A small heading over a group of sidebar controls.
private struct SidebarGroupHeading: View {
    var title: String

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color(nsColor: .labelColor))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .padding(.bottom, 2)
    }
}

/// Sidebar buttons at the regular control size, so the text outside the buttons stays readable.
/// Clickable sidebar commands use the native blue Liquid Glass prominent style, so an enabled
/// button does not look disabled next to the blue sidebar tabs. A disabled command still dims.
extension View {
    @ViewBuilder
    func sidebarButtonChrome(prominent: Bool) -> some View {
        if prominent {
            self
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.regular)
                .frame(maxWidth: .infinity)
        } else {
            self
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.regular)
                .frame(maxWidth: .infinity)
        }
    }
}

/// The blue action button. Same capsule and height family as the bordered choosers.
private struct SidebarActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? Color.white : Color(nsColor: .disabledControlTextColor))
            .frame(maxWidth: .infinity, minHeight: 20)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background {
                Capsule(style: .continuous)
                    .fill(isEnabled ? Color.accentColor : Color(nsColor: .quaternarySystemFill))
            }
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}

private struct CurrentGamePage: View {
    @Bindable var model: AppModel
    var dealFocused: FocusState<Bool>.Binding

    var body: some View {
        // The Actions / Solver switch sits above the page, not over it.
        VStack(spacing: 0) {
            Picker(model.text("solver.actions"), selection: $model.currentSection) {
                Text(model.text("solver.actions")).tag(CurrentSection.actions)
                Text(model.text("solver.section")).tag(CurrentSection.solver)
            }
            .pickerStyle(.segmented)
            .controlSize(.regular)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("sidebar.current.sections")
            .background(FrameMarker(name: "sidebar.current.sections"))
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, 6)
            Group {
                switch model.currentSection {
                case .actions:
                    actionList
                case .solver:
                    SolverPane(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
    }

    private var actionList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                SidebarGroupHeading(title: model.text("sidebar.dealGroup"))
                TextCommand(title: model.text("toolbar.newDeal"), prominent: true, marker: "sidebar.newDeal") {
                    model.requestNewDeal()
                }
                if model.solvableDealsAvailable {
                    TextCommand(title: model.text("solvable.newDeal"), marker: "sidebar.solvableDeal") {
                        model.requestNewSolvableDeal()
                    }
                }
                TextCommand(title: model.text("toolbar.restartDeal"), marker: "sidebar.restart") {
                    model.requestRestartDeal()
                }
                HStack(spacing: 6) {
                    Text(model.text("toolbar.deal"))
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .lineLimit(1)
                        .layoutPriority(1)
                    TextField(model.text("toolbar.deal"), text: $model.dealField)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 64)
                        .focused(dealFocused)
                        .onSubmit { model.commitDealField() }
                    DealStepButton(
                        title: "◀",
                        help: model.text("deal.previous"),
                        enabled: model.canStepToPreviousDeal,
                        marker: "sidebar.dealPrevious"
                    ) {
                        model.stepDeal(by: -1)
                    }
                    DealStepButton(
                        title: "▶",
                        help: model.text("deal.next"),
                        enabled: model.canStepToNextDeal,
                        marker: "sidebar.dealNext"
                    ) {
                        model.stepDeal(by: 1)
                    }
                }
                .background(FrameMarker(name: "sidebar.deal"))
                TextCommand(
                    title: model.backHelp(),
                    enabled: model.canReturnToPreviousGame,
                    marker: "sidebar.back"
                ) {
                    model.returnToPreviousGame()
                }
                SidebarGroupBreak()
                SidebarGroupHeading(title: model.text("sidebar.playGroup"))
                TextCommand(title: model.text("toolbar.undo"), enabled: model.canUndo, marker: "sidebar.undo") {
                    model.undo()
                }
                TextCommand(title: model.text("toolbar.redo"), enabled: model.canRedo, marker: "sidebar.redo") {
                    model.redo()
                }
                TextCommand(
                    title: model.text("toolbar.hint"),
                    enabled: !model.isReplaying && !model.game.state.won,
                    marker: "sidebar.hint"
                ) {
                    model.showHint()
                }
                TextCommand(
                    title: model.text("toolbar.autoComplete"),
                    enabled: !model.isReplaying && !model.game.state.won,
                    marker: "sidebar.autoComplete"
                ) {
                    model.autoComplete()
                }
                TextCommand(
                    title: model.text("menu.dealFromStock"),
                    enabled: model.canDealStock,
                    marker: "sidebar.dealStock"
                ) {
                    model.dealStock()
                }
                SidebarGroupBreak()
                SidebarGroupHeading(title: model.text("sidebar.infoGroup"))
                TextCommand(title: model.text("history.button"), marker: "sidebar.moveHistory") {
                    model.showMoveHistory = true
                }
                .help(model.text("history.buttonHelp"))
                .popover(isPresented: $model.showMoveHistory, arrowEdge: .trailing) {
                    MoveHistoryPopover(model: model)
                }
                TextCommand(title: model.text("toolbar.rules"), marker: "sidebar.rules") {
                    model.presentRules()
                }
                TextCommand(title: model.text("toolbar.statistics"), marker: "sidebar.statistics") {
                    model.showStats = true
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, 12)
        }
    }
}

/// The check, the answer, and the automatic switch. The sidebar is narrow, so this stays short.
private struct SolverPane: View {
    @Bindable var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SidebarGroupHeading(title: model.text("solver.thisDeal"))
                    .background(FrameMarker(name: "sidebar.solver.thisDeal"))
                Text(model.text("solver.warning"))
                    .font(.callout)
                    .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                    .fixedSize(horizontal: false, vertical: true)
                Text(model.text("solver.caveat"))
                    .font(.caption)
                    .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.text("solver.strategy"))
                        .font(.callout)
                        .foregroundStyle(Color(nsColor: .labelColor))
                    Picker(model.text("solver.strategy"), selection: Binding(
                        get: { model.solverStrategy },
                        set: { value in MainActor.assumeIsolated { model.setSolverStrategy(value) } }
                    )) {
                        Text(model.text("solver.strategy.automatic")).tag(SolverStrategy.automatic)
                        Text(model.text("solver.strategy.exact")).tag(SolverStrategy.exact)
                        Text(model.text("solver.strategy.heuristic")).tag(SolverStrategy.heuristic)
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .accessibilityIdentifier("sidebar.solver.strategy")
                    Text(model.text(model.solverStrategyNoteKey()))
                        .font(.caption)
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("sidebar.solver.strategyNote")
                }
                .background(FrameMarker(name: "sidebar.solver.strategy"))
                if model.solverRunning {
                    Text(model.solverProgressText())
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .fixedSize(horizontal: false, vertical: true)
                        .background(FrameMarker(name: "sidebar.solver.status"))
                    TextCommand(title: model.text("solver.cancel"), marker: "sidebar.solver.cancel") {
                        model.stopSolver()
                    }
                } else {
                    TextCommand(
                        title: model.text("solver.check"),
                        enabled: !model.isReplaying,
                        marker: "sidebar.solver.check"
                    ) {
                        model.startManualSolver()
                    }
                }
                if let started = model.solvableStartedText() {
                    Text(started)
                        .font(.callout)
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .fixedSize(horizontal: false, vertical: true)
                        .background(FrameMarker(name: "sidebar.solver.startedSolvable"))
                        .accessibilityIdentifier("sidebar.solver.startedSolvable")
                }
                if let verdict = model.solverVerdictText() {
                    Text(verdict)
                        .font(.headline)
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .fixedSize(horizontal: false, vertical: true)
                        .background(FrameMarker(name: "sidebar.solver.result"))
                        .accessibilityIdentifier("sidebar.solver.result")
                }
                if model.solverMiningOffered {
                    Text(model.text("solver.mineNote"))
                        .font(.caption)
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                        .fixedSize(horizontal: false, vertical: true)
                        .background(FrameMarker(name: "sidebar.solver.mineNote"))
                    TextCommand(title: model.text("solver.mine"), marker: "sidebar.solver.mine") {
                        model.startMiningSolver()
                    }
                    .help(model.text("solver.mineHelp"))
                }
                if model.solverAsHintAvailable {
                    SettingsSwitchRow(
                        title: model.text("solver.asHint"),
                        help: model.text("solver.asHintHelp"),
                        isOn: model.solverAsHint,
                        marker: "sidebar.solver.asHint"
                    ) { model.setSolverAsHint($0) }
                }
                SettingsSwitchRow(
                    title: model.text("solver.automatic"),
                    help: model.automaticSolverAvailable
                        ? model.text("solver.automaticHelp")
                        : model.text("solver.unavailable"),
                    isOn: model.automaticSolverSwitchOn,
                    enabled: model.automaticSolverAvailable,
                    marker: "sidebar.solver.automatic"
                ) { model.setAutomaticSolver($0) }
                if !model.automaticSolverAvailable {
                    Text(model.text("solver.unavailable"))
                        .font(.caption)
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                        .fixedSize(horizontal: false, vertical: true)
                        .background(FrameMarker(name: "sidebar.solver.unavailable"))
                }
                if SolvableDealGames.includes(model.game.metadata.id) {
                    SidebarGroupBreak()
                        .background(FrameMarker(name: "sidebar.solver.separator"))
                    solvableSearchControls
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The miner lives in its own sheet. The pane keeps one button and a short status line.
    private var solvableSearchControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextCommand(title: model.text("solvable.find"), marker: "sidebar.solvable.search") {
                model.showSolvableSearch = true
            }
            HStack(alignment: .center, spacing: 6) {
                SolvableSearchIndicator(model: model)
                Text(solvableInlineStatus)
                    .font(.callout)
                    .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .background(FrameMarker(name: "sidebar.solvable.status"))
        }
    }

    private var solvableInlineStatus: String {
        if let status = model.solvableSearchStatusText() {
            return status
        }
        return StringCatalog.format("solvable.count", model.catalogLanguage, model.mergedSolvableDeals.count)
    }
}


/// Compact indicator beside the solvable-deal status line.
/// Searching shuffles three small glass blocks. A newly found deal gives a short sparkle.
/// A finished search shows a seal when it found deals, or a quiet cloud when it found none.
private struct SolvableSearchIndicator: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    @State private var sparkle = false

    var body: some View {
        let state = model.solvableSearchIndicatorState
        Group {
            switch state {
            case .idle, .cancelled:
                EmptyView()
            case .searching:
                HStack(alignment: .center, spacing: 2) {
                    ForEach(0..<3, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(Color.accentColor.opacity(0.85))
                            .frame(width: 4, height: 11)
                            // Scale from the center so every pulse stays symmetric on the caption line.
                            .scaleEffect(x: 1, y: pulse && !reduceMotion ? (index == 1 ? 1.28 : 0.72) : 1, anchor: .center)
                            .opacity(pulse || reduceMotion ? 1 : 0.55)
                    }
                }
                .frame(width: 16, height: 16, alignment: .center)
                .overlay {
                    if sparkle {
                        Image(systemName: "sparkle")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color(red: 0.95, green: 0.78, blue: 0.28))
                            .offset(x: 10, y: -6)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: pulse)
                .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.45), value: sparkle)
            case .finishedFound:
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.green)
                    .symbolEffect(.bounce, value: reduceMotion ? 0 : 1)
            case .finishedEmpty:
                Image(systemName: "cloud.drizzle")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(Color(nsColor: .secondaryLabelColor))
            }
        }
        .frame(width: state == .idle || state == .cancelled ? 0 : 16, height: 16, alignment: .center)
        .accessibilityHidden(true)
        .onAppear { pulse = state == .searching }
        .onChange(of: state) { _, newState in
            pulse = newState == .searching
        }
        .onChange(of: model.solvableSearchFound) { old, new in
            guard model.solvableSearchRunning, new > old else { return }
            sparkle = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                sparkle = false
            }
        }
    }
}

/// Find solvable deals, in its own sheet instead of inline in the narrow sidebar.
struct SolvableSearchSheet: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.text("solvable.search"))
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color(nsColor: .labelColor))
            Text(StringCatalog.format("solvable.count", model.catalogLanguage, model.mergedSolvableDeals.count))
                .font(.body)
                .foregroundStyle(Color(nsColor: .labelColor))
                .background(FrameMarker(name: "sheet.solvable.count"))
            HStack(spacing: 6) {
                Text(model.text("solvable.minutes"))
                    .foregroundStyle(Color(nsColor: .labelColor))
                Stepper(value: $model.solvableSearchMinutes, in: 1...30) {
                    Text("\(model.solvableSearchMinutes)")
                        .monospacedDigit()
                        .frame(minWidth: 20, alignment: .trailing)
                }
                .disabled(model.solvableSearchRunning)
                .background(FrameMarker(name: "sheet.solvable.minutes"))
            }
            if model.solvableSearchRunning {
                Button(model.text("solvable.stop")) { model.stopSolvableSearch() }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .background(FrameMarker(name: "sheet.solvable.stop"))
            } else {
                Button(model.text("solvable.start")) { model.startSolvableSearch() }
                    .buttonStyle(.glassProminent)
                    .controlSize(.regular)
                    .disabled(!SolvableDealGames.includes(model.game.metadata.id))
                    .background(FrameMarker(name: "sheet.solvable.start"))
            }
            if let status = model.solvableSearchStatusText() {
                Text(status)
                    .font(.callout)
                    .foregroundStyle(Color(nsColor: .labelColor))
                    .fixedSize(horizontal: false, vertical: true)
                    .background(FrameMarker(name: "sheet.solvable.status"))
            }
            Text(model.text("solvable.local"))
                .font(.callout)
                .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer(minLength: 0)
                Button(model.text("stats.done")) { model.showSolvableSearch = false }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

/// Previous and next deal. The chevron is the control's own title, black when it can be used and gray when it cannot.
private struct DealStepButton: View {
    var title: String
    var help: String
    var enabled: Bool
    var marker: String
    var action: @MainActor () -> Void

    var body: some View {
        DealStepControl(title: title, help: help, enabled: enabled, marker: marker, action: action)
            .frame(width: 28, height: 24)
            .disabled(!enabled)
            .help(help)
    }
}

private struct DealStepControl: NSViewRepresentable {
    var title: String
    var help: String
    var enabled: Bool
    var marker: String
    var action: @MainActor () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(action: action)
    }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton()
        button.target = context.coordinator
        button.action = #selector(Coordinator.press(_:))
        button.bezelStyle = .rounded
        button.setButtonType(.momentaryPushIn)
        button.controlSize = .small
        button.alignment = .center
        button.font = .systemFont(ofSize: 13, weight: .semibold)
        context.coordinator.apply(title: title, help: help, enabled: enabled, marker: marker, to: button)
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.action = action
        context.coordinator.apply(title: title, help: help, enabled: enabled, marker: marker, to: button)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSButton, context: Context) -> CGSize? {
        CGSize(width: 28, height: 24)
    }

    @MainActor
    final class Coordinator: NSObject {
        var action: @MainActor () -> Void

        init(action: @escaping @MainActor () -> Void) {
            self.action = action
        }

        @objc func press(_ sender: NSButton) {
            MainActor.assumeIsolated {
                action()
            }
        }

        func apply(title: String, help: String, enabled: Bool, marker: String, to button: NSButton) {
            button.identifier = NSUserInterfaceItemIdentifier(marker)
            button.isEnabled = enabled
            button.toolTip = help
            button.setAccessibilityLabel(help)
            let color: NSColor = enabled ? .labelColor : .disabledControlTextColor
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            button.attributedTitle = NSAttributedString(
                string: title,
                attributes: [
                    .foregroundColor: color,
                    .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                    .paragraphStyle: style
                ]
            )
            button.contentTintColor = color
        }
    }
}

/// A current-game command. Enabled commands use the blue prominent glass style.
/// A command that cannot be used stays on screen and draws disabled.
private struct TextCommand: View {
    var title: String
    var enabled: Bool = true
    var prominent: Bool = false
    var marker: String?
    var action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .sidebarButtonChrome(prominent: true)
        .disabled(!enabled)
        .help(title)
        .accessibilityLabel(title)
        .background {
            if let marker {
                FrameMarker(name: marker)
            }
        }
    }
}

private struct GameRow: View {
    var model: AppModel
    var meta: GameMetadata

    private var isCurrent: Bool { meta.id == model.game.metadata.id }

    var body: some View {
        HStack(spacing: 8) {
            // A plain button, not a tap gesture: VoiceOver reads the row as a button and can
            // press it, and keyboard focus can reach it. The look stays the plain two-line row.
            Button {
                model.selectGame(meta.id)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.gameTitle(meta))
                        .foregroundStyle(.primary)
                    Text(model.difficultyTitle(meta.difficulty))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
            // SwiftUI does not expose the selected trait on a plain button, so the open game
            // also says "Current Game" as its value.
            .accessibilityValue(isCurrent ? model.text("sidebar.current") : "")
            Button {
                model.toggleFavorite(meta.id)
            } label: {
                Image(systemName: model.profile.isFavorite(meta.id) ? "star.fill" : "star")
                    .foregroundStyle(model.profile.isFavorite(meta.id) ? Color.yellow : Color.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(model.profile.isFavorite(meta.id) ? model.text("favorite.remove") : model.text("favorite.add"))
            .help(model.profile.isFavorite(meta.id) ? model.text("favorite.remove") : model.text("favorite.add"))
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
        .onTapGesture { model.selectGame(meta.id) }
        .contextMenu {
            Button(model.text("menu.play")) { model.selectGame(meta.id) }
            Button(model.text("menu.rules")) { model.presentRules(for: meta.id) }
            Button(model.profile.isFavorite(meta.id) ? model.text("menu.removeFavorite") : model.text("menu.addFavorite")) {
                model.toggleFavorite(meta.id)
            }
        }
    }
}

struct RulesPopover: View {
    var model: AppModel
    var meta: GameMetadata

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.gameTitle(meta))
                .font(.title3.weight(.semibold))
            Text("\(model.categoryTitle(meta.category)) · \(model.difficultyTitle(meta.difficulty))")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(model.rulesText(meta))
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            Text(model.text("rules.sameDeal"))
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer(minLength: 0)
                Button(model.text("stats.done")) { model.showRules = false }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .accessibilityIdentifier("rules.done.button")
                    .accessibilityLabel(model.text("stats.done"))
                    .background(FrameMarker(name: "rules.done"))
            }
        }
        .padding(16)
        .frame(width: 340)
    }
}

struct StatsSheet: View {
    @Bindable var model: AppModel

    private var rows: [StatRow] {
        GameCatalog.allMetadata.map { meta in
            let stats = model.profile.stats(for: meta.id)
            return StatRow(
                id: meta.id,
                name: model.gameTitle(meta),
                played: stats.played,
                won: stats.won,
                rate: stats.played == 0 ? "—" : String(format: "%.0f%%", stats.winRate * 100),
                bestTime: stats.bestTimeSeconds.map(ClockFormat.string(seconds:)) ?? "—",
                fewest: stats.fewestMoves.map(String.init) ?? "—",
                streak: "\(stats.currentStreak)",
                bestStreak: "\(stats.bestStreak)"
            )
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Table(rows) {
                    TableColumn(model.text("stats.game"), value: \.name)
                    TableColumn(model.text("stats.played")) { row in Text("\(row.played)") }
                    TableColumn(model.text("stats.won")) { row in Text("\(row.won)") }
                    TableColumn(model.text("stats.winRate"), value: \.rate)
                    TableColumn(model.text("stats.bestTime"), value: \.bestTime)
                    TableColumn(model.text("stats.fewestMoves"), value: \.fewest)
                    TableColumn(model.text("stats.streak"), value: \.streak)
                    TableColumn(model.text("stats.bestStreak"), value: \.bestStreak)
                }
                HStack {
                    Spacer(minLength: 0)
                    Button(model.text("stats.done")) { model.showStats = false }
                        .buttonStyle(.glassProminent)
                        .buttonBorderShape(.capsule)
                    .controlSize(.large)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("stats.done.button")
                        .accessibilityLabel(model.text("stats.done"))
                        .background(FrameMarker(name: "stats.done"))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(nsColor: .windowBackgroundColor))
            }
            .navigationTitle(model.text("stats.title"))
        }
        .frame(minWidth: 760, minHeight: 420)
    }
}

/// Accent fill and white title, the same blue as the rules Done button, kept on the trailing side of the sheet.
struct ProminentDoneButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body)
            .foregroundStyle(Color.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.accentColor)
            }
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}

private struct StatRow: Identifiable {
    var id: String
    var name: String
    var played: Int
    var won: Int
    var rate: String
    var bestTime: String
    var fewest: String
    var streak: String
    var bestStreak: String
}
