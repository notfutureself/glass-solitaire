import SwiftUI
import GlassSolitaireEngine

/// Native Settings window (Glass Solitaire > Settings, or the app menu's Settings item).
struct SettingsWindowView: View {
    @Bindable var model: AppModel

    var body: some View {
        TabView {
            Tab(model.text("settings.appearance"), systemImage: "paintpalette") {
                GeneralSettingsTab(model: model)
            }
            Tab(model.text("toolbar.sound"), systemImage: "speaker.wave.2") {
                SoundSettingsTab(model: model)
            }
            Tab(model.text("settings.data.section"), systemImage: "externaldrive") {
                DataSettingsTab(model: model)
            }
            Tab(model.text("settings.diagnostics"), systemImage: "stethoscope") {
                DiagnosticsSettingsTab(model: model)
            }
        }
        .frame(width: 560, height: 520)
        .scenePadding()
    }
}

/// Opt-in, local-only diagnostics & privacy controls.
struct DiagnosticsSettingsTab: View {
    @Bindable var model: AppModel
    @State private var loggingEnabled: Bool = DiagnosticsService.shared.isEnabled
    @State private var hasLogFiles: Bool = DiagnosticsService.shared.hasLogFiles

    var body: some View {
        Form {
            Section(model.text("settings.diagnostics")) {
                Toggle(model.text("diagnostics.toggle.title"), isOn: Binding(
                    get: { loggingEnabled },
                    set: { value in
                        DiagnosticsService.shared.setEnabled(value)
                        loggingEnabled = value
                        hasLogFiles = DiagnosticsService.shared.hasLogFiles
                    }
                ))
                .toggleStyle(.switch)

                Text(model.text("diagnostics.toggle.caption"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section(model.text("diagnostics.storage.section")) {
                LabeledContent(model.text("diagnostics.storage.folder")) {
                    Text(DiagnosticsService.shared.displayLogsDirectoryPath)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                Text(model.text("diagnostics.storage.retention"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button(model.text("diagnostics.actions.export")) {
                        model.exportDiagnostics()
                        hasLogFiles = DiagnosticsService.shared.hasLogFiles
                    }
                    Button(model.text("diagnostics.actions.reveal")) {
                        DiagnosticsService.revealLogsFolder()
                    }
                    Spacer()
                    Button(model.text("diagnostics.actions.clear"), role: .destructive) {
                        DiagnosticsService.shared.clearLogs()
                        hasLogFiles = DiagnosticsService.shared.hasLogFiles
                    }
                    .disabled(!hasLogFiles)
                }
                .padding(.top, 2)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            loggingEnabled = DiagnosticsService.shared.isEnabled
            hasLogFiles = DiagnosticsService.shared.hasLogFiles
        }
    }
}

/// The appearance and play settings, the same ones the sidebar's Settings page shows.
struct GeneralSettingsTab: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section(model.text("settings.appearance")) {
                CardsetPicker(model: model)
                TablePicker(model: model)
                CardSpacingPicker(model: model)
                TallColumnBehaviorPicker(model: model)
                FriscoDeckOptions(model: model)
            }
            Section(model.text("settings.performance")) {
                Toggle(model.text("settings.fpsHUD"), isOn: Binding(
                    get: { model.profile.showFPSHUD },
                    set: { on in MainActor.assumeIsolated { model.setFPSHUD(on) } }
                ))
                .toggleStyle(.switch)
                Text(model.text("settings.fpsHUDHelp"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section(model.text("settings.play")) {
                HintModePicker(model: model)
                DoubleClickAssistPicker(model: model)
                Text(model.text("settings.doubleClickHelp"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                AutomaticAutoCompletePicker(model: model)
                Text(model.text("settings.automaticAutoCompleteHelp"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.updateChecksSupported {
                Section(model.text("update.settings.section")) {
                    Toggle(model.text("update.settings.automatic"), isOn: Binding(
                        get: { model.profile.automaticUpdateChecksEnabled },
                        set: { on in MainActor.assumeIsolated { model.setAutomaticUpdateChecks(on) } }
                    ))
                    .toggleStyle(.switch)
                    .accessibilityIdentifier("settings.automaticUpdateChecks")
                    Text(model.text("update.settings.help"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// Local data controls. Kept apart from Appearance; ready for the v1.1.2 import and export.
struct DataSettingsTab: View {
    @Bindable var model: AppModel
    @State private var confirmsEraseLocalData = false

    var body: some View {
        Form {
            Section(model.text("settings.data.solverDeals.section")) {
                Text(model.text("settings.data.solverDeals.caption"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                LabeledContent(model.text("settings.data.solverDeals.saved")) {
                    Text(model.solverDealCountText())
                        .monospacedDigit()
                        .accessibilityIdentifier("settings.data.solverDeals.count")
                }
                HStack {
                    Button(model.text("settings.data.solverDeals.export")) {
                        model.presentSolverDealExportPanel()
                    }
                    .accessibilityIdentifier("settings.data.solverDeals.export")
                    Button(model.text("settings.data.solverDeals.import")) {
                        model.presentSolverDealImportPanel()
                    }
                    .accessibilityIdentifier("settings.data.solverDeals.import")
                }
                if let summary = model.solverDealImportSummaryText() {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("settings.data.solverDeals.lastImport")
                }
                if let message = model.solverDealMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("settings.data.solverDeals.message")
                }
            }
            Section(model.text("settings.data.section")) {
                HStack(alignment: .firstTextBaseline) {
                    Text(model.text("settings.eraseLocalData.caption"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    Button(model.text("settings.eraseLocalData"), role: .destructive) {
                        confirmsEraseLocalData = true
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { model.refreshSolverDealSummary() }
        .sheet(isPresented: $confirmsEraseLocalData) {
            CenteredAlertView(
                title: model.text("settings.eraseLocalData.title"),
                message: model.text("settings.eraseLocalData.message"),
                buttons: [
                    CenteredAlertButton(title: model.text("settings.eraseLocalData.confirm"), kind: .destructive),
                    CenteredAlertButton(title: model.text("settings.eraseLocalData.cancel"), kind: .cancel),
                ]
            ) { choice in
                confirmsEraseLocalData = false
                if choice == 0 {
                    model.eraseLocalData()
                }
            }
            .interactiveDismissDisabled()
        }
    }
}

struct SoundSettingsTab: View {
    @Bindable var model: AppModel
    @State private var showsPerEvent = false

    private var soundOn: Bool { model.profile.soundEnabled }

    var body: some View {
        Form {
            Section {
                Toggle(model.text("sound.enabled"), isOn: Binding(
                    get: { model.profile.soundEnabled },
                    set: { value in MainActor.assumeIsolated { model.setSoundEnabled(value) } }
                ))
                .toggleStyle(.switch)

                LabeledContent(model.text("sound.masterVolume")) {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.fill").foregroundStyle(.secondary).accessibilityHidden(true)
                        Slider(value: Binding(
                            get: { model.profile.soundSettings.masterVolume },
                            set: { value in MainActor.assumeIsolated { model.setMasterVolume(value) } }
                        ), in: 0...1)
                        .accessibilityLabel(model.text("sound.masterVolume"))
                        Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    .frame(minWidth: 220)
                }
                .disabled(!soundOn)

                Picker(model.text("sound.pack"), selection: Binding(
                    get: { model.profile.soundSet },
                    set: { value in MainActor.assumeIsolated { model.setSoundSet(value) } }
                )) {
                    ForEach(CardSoundSet.allCases, id: \.self) { set in
                        Text(model.soundSetTitle(set)).tag(set)
                    }
                }
                .pickerStyle(.menu)
                .disabled(!soundOn)

                Toggle(model.text("sound.reversedUndo"), isOn: Binding(
                    get: { model.profile.soundSettings.reversedUndoEnabled },
                    set: { value in MainActor.assumeIsolated { model.setReversedUndoEnabled(value) } }
                ))
                .toggleStyle(.switch)
                .disabled(!soundOn)
                Text(model.text("sound.reversedUndoHelp"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                // A plain full-width button instead of DisclosureGroup: on macOS a DisclosureGroup
                // inside a grouped Form does not respond to clicks (only its triangle shows).
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { showsPerEvent.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(showsPerEvent ? 90 : 0))
                            .frame(width: 12)
                            .accessibilityHidden(true)
                        Text(model.text("sound.perEvent"))
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.text("sound.perEvent"))
                .accessibilityValue(model.text(showsPerEvent ? "sound.expanded" : "sound.collapsed"))
                .accessibilityAddTraits(.isButton)

                if showsPerEvent {
                    ForEach(SoundEvent.allCases, id: \.self) { event in
                        SoundEventRow(model: model, event: event)
                    }
                    HStack {
                        Spacer()
                        Button(model.text("sound.resetDefaults")) {
                            model.resetSoundEvents()
                        }
                        .controlSize(.small)
                    }
                    .padding(.top, 4)
                }
            }
            .disabled(!soundOn)
        }
        .formStyle(.grouped)
    }
}

/// One event: on/off, clip choice, preview, and its own volume.
private struct SoundEventRow: View {
    @Bindable var model: AppModel
    let event: SoundEvent

    private var title: String { model.text("sound.event." + event.rawValue) }

    private func popupIDs(_ choices: [String]) -> [String] {
        (choices.count > 1 ? [SoundEventSettings.randomSelection] : []) + choices
    }

    private func popupTitles(_ choices: [String]) -> [String] {
        (choices.count > 1 ? [model.text("sound.random")] : []) + choices.map { model.soundClipTitle($0, event: event) }
    }
    /// Width reserved for the bordered preview button, shared by the volume row.
    static let trailingColumnWidth: CGFloat = 40
    /// Column A: the clip picker and the volume slider share this width and right edge.
    static let controlColumnWidth: CGFloat = 190
    static let columnSpacing: CGFloat = 10

    var body: some View {
        let settings = model.soundEventSettings(event)
        let choices = model.soundClipChoices(for: event)
        // Shared columns on both lines: the event name, then Column A (picker / slider, same
        // width, same right edge), then Column B (preview button / percentage, same right edge).
        Grid(alignment: .leading, horizontalSpacing: SoundEventRow.columnSpacing, verticalSpacing: 6) {
            GridRow {
                Toggle(title, isOn: Binding(
                    get: { model.soundEventSettings(event).enabled },
                    set: { value in MainActor.assumeIsolated { model.setSoundEventEnabled(event, value) } }
                ))
                .toggleStyle(.checkbox)
                .frame(maxWidth: .infinity, alignment: .leading)

                SoundClipPopUp(
                    titles: popupTitles(choices),
                    ids: popupIDs(choices),
                    selection: Binding(
                        get: { model.soundEventSelectionForDisplay(event) },
                        set: { value in MainActor.assumeIsolated { model.setSoundEventSelection(event, value) } }
                    ),
                    accessibilityLabel: model.text("sound.clip") + ", " + title
                )
                // The pop-up spans the whole column, its text starts at the left edge and the
                // chevrons sit at the right edge, so it lines up with the slider underneath.
                .frame(width: SoundEventRow.controlColumnWidth, height: 24, alignment: .trailing)
                .accessibilityLabel(model.text("sound.clip") + ", " + title)

                Button {
                    model.previewSound(event)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 28, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .frame(width: SoundEventRow.trailingColumnWidth, alignment: .trailing)
                .help(model.text("sound.preview"))
                .accessibilityLabel(model.text("sound.preview") + ", " + title)
                .disabled(!model.profile.soundEnabled)
            }
            GridRow {
                Text(model.text("sound.volume"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SoundVolumeSlider(
                    value: Binding(
                        get: { model.soundEventSettings(event).volume },
                        set: { value in MainActor.assumeIsolated { model.setSoundEventVolume(event, value) } }
                    ),
                    accessibilityLabel: model.text("sound.volume") + ", " + title
                )
                .frame(width: SoundEventRow.controlColumnWidth, height: 16)
                .accessibilityLabel(model.text("sound.volume") + ", " + title)
                Text(settings.volume, format: .percent.precision(.fractionLength(0)))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    // Centered in the same column as the preview button, so 100% sits right under ▶.
                    .frame(width: SoundEventRow.trailingColumnWidth, alignment: .center)
            }
            .disabled(!settings.enabled)
        }
        .padding(.vertical, 4)
    }
}

/// AppKit pop-up button for the clip choice. A SwiftUI menu Picker on macOS keeps its own
/// width and ignores a wider frame, which left every label starting at a different x.
/// NSPopUpButton takes the full column width, draws its title on the left and the chevrons
/// at the right edge, and stays borderless like the SwiftUI menu picker in a form row.
private struct SoundClipPopUp: NSViewRepresentable {
    var titles: [String]
    var ids: [String]
    @Binding var selection: String
    var accessibilityLabel: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.isBordered = false
        button.alignment = .left
        button.target = context.coordinator
        button.action = #selector(Coordinator.changed(_:))
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.widthAnchor.constraint(equalToConstant: 190).isActive = true
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        context.coordinator.parent = self
        let current = button.itemArray.compactMap { $0.representedObject as? String }
        if current != ids || button.itemArray.map(\.title) != titles {
            button.removeAllItems()
            for (title, id) in zip(titles, ids) {
                button.addItem(withTitle: title)
                button.lastItem?.representedObject = id
            }
        }
        if let index = ids.firstIndex(of: selection) {
            button.selectItem(at: index)
        }
        button.setAccessibilityLabel(accessibilityLabel)
    }

    @MainActor final class Coordinator: NSObject {
        var parent: SoundClipPopUp
        init(_ parent: SoundClipPopUp) { self.parent = parent }
        @objc func changed(_ sender: NSPopUpButton) {
            guard let id = sender.selectedItem?.representedObject as? String else { return }
            parent.selection = id
        }
    }
}

/// AppKit slider for an event volume. A SwiftUI small Slider on macOS keeps a fixed short
/// width, so it could not share the clip pop-up's left and right edges.
private struct SoundVolumeSlider: NSViewRepresentable {
    @Binding var value: Double
    var accessibilityLabel: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSlider {
        let slider = NSSlider(value: value, minValue: 0, maxValue: 1, target: context.coordinator, action: #selector(Coordinator.changed(_:)))
        slider.controlSize = .small
        slider.isContinuous = true
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return slider
    }

    func updateNSView(_ slider: NSSlider, context: Context) {
        context.coordinator.parent = self
        if abs(slider.doubleValue - value) > 0.0001 { slider.doubleValue = value }
        slider.setAccessibilityLabel(accessibilityLabel)
    }

    @MainActor final class Coordinator: NSObject {
        var parent: SoundVolumeSlider
        init(_ parent: SoundVolumeSlider) { self.parent = parent }
        @objc func changed(_ sender: NSSlider) {
            parent.value = sender.doubleValue
        }
    }
}

/// Frisco Liquid Glass options: internal light color and optional Metal ray tracing.
/// Shown only while a Frisco deck is selected.
struct FriscoDeckOptions: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false
    @State private var hexDraft: String = ""
    @FocusState private var hexFocused: Bool

    private var isFrisco: Bool {
        (AppearanceID.isFriscoCardset(model.profile.cardsetID) && model.hasFriscoDeck)
            || AppearanceID.isCathedraleCardset(model.profile.cardsetID)
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: {
                let c = FriscoGlowColor.srgb(fromHex: model.profile.friscoCustomGlowHex)
                    ?? FriscoGlowColor.goldenGate.coreSRGB
                return Color(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z), opacity: 1)
            },
            set: { newColor in
                let ns = NSColor(newColor).usingColorSpace(.sRGB) ?? NSColor(newColor)
                let hex = FriscoGlowColor.hex(fromSRGB: SIMD3(
                    Float(ns.redComponent),
                    Float(ns.greenComponent),
                    Float(ns.blueComponent)
                ))
                MainActor.assumeIsolated {
                    model.setFriscoCustomGlowHex(hex)
                }
            }
        )
    }

    var body: some View {
        if isFrisco {
            Picker(model.text("settings.friscoGlow"), selection: Binding(
                get: { model.profile.friscoGlow },
                set: { glow in MainActor.assumeIsolated { model.setFriscoGlow(glow) } }
            )) {
                ForEach(FriscoGlowColor.allCases, id: \.self) { glow in
                    Text(model.text(glow.localizationKey)).tag(glow)
                }
            }
            .pickerStyle(.segmented)

            if inSidebar && model.profile.friscoGlow == .custom {
                Button(model.text("settings.chooseCustomColor")) {
                    model.openSettings()
                }
            }

            if !inSidebar && model.profile.friscoGlow == .custom {
                HStack(spacing: 10) {
                    Text(model.text("settings.friscoCustomGlow"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 12)
                    ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityLabel(model.text("settings.friscoCustomGlow"))
                    TextField("", text: $hexDraft, prompt: Text("#F5DF4D"))
                        .labelsHidden()
                        .font(.system(.body, design: .monospaced))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 112)
                        .fixedSize()
                        .focused($hexFocused)
                            .accessibilityLabel(model.text("settings.friscoCustomGlowHex"))
                            .onAppear {
                                hexDraft = model.profile.friscoCustomGlowHex
                            }
                            .onChange(of: hexDraft) { _, newValue in
                                if let normalized = FriscoGlowColor.normalizeHex(newValue) {
                                    MainActor.assumeIsolated {
                                        model.setFriscoCustomGlowHex(normalized)
                                    }
                                }
                            }
                            .onChange(of: model.profile.friscoCustomGlowHex) { _, stored in
                                if !hexFocused || FriscoGlowColor.normalizeHex(hexDraft) != stored {
                                    hexDraft = stored
                                }
                            }
                            .onChange(of: hexFocused) { _, focused in
                                if !focused {
                                    hexDraft = model.profile.friscoCustomGlowHex
                                }
                            }
                            .onSubmit {
                                if let normalized = FriscoGlowColor.normalizeHex(hexDraft) {
                                    MainActor.assumeIsolated {
                                        model.setFriscoCustomGlowHex(normalized)
                                    }
                                    hexDraft = normalized
                                } else {
                                    hexDraft = model.profile.friscoCustomGlowHex
                                }
                            }
                }
            }

            if model.supportsMetalRayTracing {
                VStack(alignment: inSidebar ? .leading : .trailing, spacing: 3) {
                    Toggle(model.text("settings.friscoRayTracing"), isOn: Binding(
                        get: { model.profile.friscoRayTracing },
                        set: { on in MainActor.assumeIsolated { model.setFriscoRayTracing(on) } }
                    ))
                    .toggleStyle(.switch)
                    Text(model.text("settings.friscoRayTracingHelp"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(inSidebar ? .leading : .trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
