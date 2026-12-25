
import SwiftUI
import GlassSolitaireEngine

enum HelpWindow {
    static let sceneID = "glass-solitaire-help"
    @MainActor private static var opener: (() -> Void)?

    @MainActor static func register(open: @escaping () -> Void) {
        opener = open
    }

    @MainActor static func open() {
        NSApp?.activate()
        if let existing = NSApp?.windows.first(where: {
            $0.identifier?.rawValue.hasPrefix(sceneID) == true && $0.contentView != nil
        }) {
            existing.makeKeyAndOrderFront(nil)
            return
        }
        opener?()
    }
}

/// Native Help window: a sidebar of topics with search, and a scrolling detail page.
struct HelpView: View {
    @Bindable var model: AppModel
    @State private var selection: HelpTopic? = .gettingStarted
    @State private var query = ""

    private var language: CatalogLanguage { model.catalogLanguage }

    private func t(_ key: String) -> String { HelpContent.text(key, language) }

    private var visibleTopics: [HelpTopic] {
        HelpContent.topics(
            matching: query,
            language: language,
            rulesText: model.gameTitle(model.game.metadata) + " " + model.rulesText(model.game.metadata)
        )
    }

    var body: some View {
        NavigationSplitView {
            List(visibleTopics, selection: $selection) { topic in
                Label(t(topic.titleKey), systemImage: topic.symbol)
                    .tag(topic)
            }
            .navigationSplitViewColumnWidth(min: 370, ideal: 390, max: 460)
            .overlay {
                if visibleTopics.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, placement: .sidebar, prompt: t("help.search"))
        } detail: {
            if let topic = selection, visibleTopics.contains(topic) {
                HelpTopicPage(model: model, topic: topic)
            } else if let first = visibleTopics.first {
                HelpTopicPage(model: model, topic: first)
            } else {
                ContentUnavailableView.search(text: query)
            }
        }
        .navigationTitle(t("help.window"))
        .frame(minWidth: 820, minHeight: 520)
        .background(HelpSidebarWidthFix(minimum: 370, target: 390))
    }
}

private struct HelpTopicPage: View {
    @Bindable var model: AppModel
    var topic: HelpTopic

    private var language: CatalogLanguage { model.catalogLanguage }
    private func t(_ key: String) -> String { HelpContent.text(key, language) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Label(t(topic.titleKey), systemImage: topic.symbol)
                    .font(.largeTitle.weight(.semibold))
                    .labelStyle(.titleOnly)
                    .padding(.bottom, 4)
                ForEach(HelpContent.sections(for: topic)) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        if let title = section.titleKey {
                            Text(t(title))
                                .font(.title2.weight(.semibold))
                                .padding(.top, 6)
                        }
                        ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                            HelpBlockView(model: model, block: block)
                        }
                    }
                }
            }
            .frame(maxWidth: 660, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(topic)
    }
}

private struct HelpBlockView: View {
    @Bindable var model: AppModel
    var block: HelpBlock

    private var language: CatalogLanguage { model.catalogLanguage }
    private func t(_ key: String) -> String { HelpContent.text(key, language) }

    var body: some View {
        switch block {
        case .paragraph(let key):
            spokenIfShortcut(Text(t(key))
                .font(.body)
                .fixedSize(horizontal: false, vertical: true), t(key))
        case .bullets(let keys):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(keys, id: \.self) { key in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(.secondary)
                        spokenIfShortcut(Text(t(key)).fixedSize(horizontal: false, vertical: true), t(key))
                    }
                }
            }
        case .formula(let keys):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(keys, id: \.self) { key in
                    Text(t(key))
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        case .callout(let key, let symbol):
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
                Text(t(key))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        case .shortcuts(let shortcuts):
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                ForEach(shortcuts, id: \.self) { shortcut in
                    GridRow {
                        HStack(spacing: 4) {
                            ForEach(Array(shortcut.keys.enumerated()), id: \.offset) { _, key in
                                KeyCap(label: key)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(HelpContent.spokenShortcut(shortcut.keys.joined(), language))
                        .gridColumnAlignment(.leading)
                        Text(t(shortcut.labelKey))
                    }
                }
            }
            .padding(12)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        case .credits(let keys):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(keys, id: \.self) { key in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(.secondary)
                        Text(t(key))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .currentGameRules:
            CurrentGameRulesCard(model: model)
        }
    }
}

extension HelpBlockView {
    /// Keeps the symbols on screen but lets VoiceOver read them as words.
    @ViewBuilder
    fileprivate func spokenIfShortcut(_ view: some View, _ text: String) -> some View {
        if HelpContent.containsShortcutSymbol(text) {
            view.accessibilityLabel(HelpContent.spokenShortcut(text, language))
        } else {
            view
        }
    }
}

private struct KeyCap: View {
    var label: String

    var body: some View {
        Text(label)
            .font(.system(.body, design: .rounded).weight(.medium))
            .frame(minWidth: 24, minHeight: 24)
            .padding(.horizontal, 4)
            .background(.background, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(.separator)
            }
    }
}

/// The rules of the game on the table, read live from the model.
struct CurrentGameRulesCard: View {
    @Bindable var model: AppModel

    var body: some View {
        let meta = model.game.metadata
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.gameTitle(meta))
                    .font(.title3.weight(.semibold))
                Text(HelpContent.text("help.rules.category", model.catalogLanguage) + ": " + model.categoryTitle(meta.category))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Divider()
                Text(model.rulesText(meta))
                    .fixedSize(horizontal: false, vertical: true)
                Text(model.text("rules.sameDeal"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
    }
}

/// The Help menu item. It lives in its own view so it can read the window opener.
struct HelpMenuButton: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(HelpContent.text("help.menu", model.catalogLanguage)) {
            HelpWindow.register { openWindow(id: HelpWindow.sceneID) }
            HelpWindow.open()
        }
        // Apple HIG keyboards: Command-Question mark opens the app's Help.
        .keyboardShortcut("?", modifiers: .command)
    }
}

/// macOS restores the Help sidebar width saved by earlier versions (about 140 pt), which
/// ignores the column minimum. When the Help window appears with a narrower sidebar, widen
/// it to the target so long topic names fit.
private struct HelpSidebarWidthFix: NSViewRepresentable {
    var minimum: CGFloat
    var target: CGFloat

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window, let root = window.contentView else { return }
            guard let split = Self.findSplitView(in: root), split.arrangedSubviews.count >= 2 else { return }
            let sidebar = split.isVertical ? split.arrangedSubviews[0] : split.arrangedSubviews[0]
            if sidebar.frame.width < minimum {
                split.setPosition(target, ofDividerAt: 0)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private static func findSplitView(in view: NSView) -> NSSplitView? {
        if let split = view as? NSSplitView { return split }
        for sub in view.subviews {
            if let found = findSplitView(in: sub) { return found }
        }
        return nil
    }
}
