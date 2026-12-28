import SwiftUI
import GlassSolitaireEngine

/// Games grouped the way the sidebar lists them, for the Game menu.
struct GameMenuSection: Identifiable {
    var category: String
    var games: [GameMetadata]
    var id: String { category }
}

enum GameMenuSections {
    static var all: [GameMenuSection] {
        var sections: [GameMenuSection] = []
        for meta in GameCatalog.allMetadata {
            if let index = sections.firstIndex(where: { $0.category == meta.category }) {
                sections[index].games.append(meta)
            } else {
                sections.append(GameMenuSection(category: meta.category, games: [meta]))
            }
        }
        return sections
    }
}

/// One sidebar or menu action. The shortcut lives here so the menu and the tests share it.
enum MenuAction: String, CaseIterable {
    case newDeal
    case newDealImmediate
    case newSolvableDeal
    case previousDeal
    case nextDeal
    case checkDeal
    case restartDeal
    case surprise
    case back
    case undo
    case redo
    case hint
    case autoComplete
    case dealStock
    case rules
    case statistics
    case dealNumber
    case favorites
    case toggleFavorite
    case find
    case showGame
    case toggleSidebar
    case gamesPage
    case currentPage
    case settings
    case stopSolver
    case toggleFPSHUD
}

struct MenuShortcut: Equatable {
    var key: KeyEquivalent
    var modifiers: EventModifiers

    /// A stable description, such as `cmd-shift-n` or `space`.
    var signature: String {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("ctrl") }
        if modifiers.contains(.option) { parts.append("opt") }
        if modifiers.contains(.shift) { parts.append("shift") }
        if modifiers.contains(.command) { parts.append("cmd") }
        parts.append(key == .space ? "space" : String(key.character))
        return parts.joined(separator: "-")
    }
}

enum MenuCatalog {
    static func shortcut(for action: MenuAction) -> MenuShortcut? {
        switch action {
        case .newDeal:
            return MenuShortcut(key: "n", modifiers: .command)
        case .newDealImmediate:
            return MenuShortcut(key: "n", modifiers: [.command, .control])
        case .newSolvableDeal:
            return MenuShortcut(key: "n", modifiers: [.command, .option])
        case .previousDeal:
            return MenuShortcut(key: "[", modifiers: [.command, .option])
        case .nextDeal:
            return MenuShortcut(key: "]", modifiers: [.command, .option])
        case .checkDeal:
            return MenuShortcut(key: "c", modifiers: [.command, .option])
        case .restartDeal:
            return MenuShortcut(key: "r", modifiers: .command)
        case .surprise:
            return MenuShortcut(key: "n", modifiers: [.command, .shift])
        case .back:
            return MenuShortcut(key: "[", modifiers: .command)
        case .undo:
            return MenuShortcut(key: "z", modifiers: .command)
        case .redo:
            return MenuShortcut(key: "z", modifiers: [.command, .shift])
        case .hint:
            return MenuShortcut(key: "h", modifiers: [])
        case .autoComplete:
            // Shift-Command-A is free: Command-A is Select All in text fields.
            return MenuShortcut(key: "a", modifiers: [.command, .shift])
        case .statistics, .dealNumber, .favorites, .toggleFavorite:
            return nil
        case .dealStock:
            return MenuShortcut(key: .space, modifiers: [])
        case .rules:
            // Command-? (Shift-Command-/) is the standard Help shortcut, so Rules uses Option-Command-R.
            return MenuShortcut(key: "r", modifiers: [.command, .option])
        case .find:
            return MenuShortcut(key: "f", modifiers: .command)
        case .showGame:
            return MenuShortcut(key: "0", modifiers: [.command, .shift])
        case .toggleSidebar:
            return MenuShortcut(key: "s", modifiers: [.command, .control])
        case .gamesPage:
            return MenuShortcut(key: "1", modifiers: .command)
        case .currentPage:
            return MenuShortcut(key: "2", modifiers: .command)
        case .settings:
            return MenuShortcut(key: ",", modifiers: .command)
        case .stopSolver:
            return MenuShortcut(key: ".", modifiers: .command)
        case .toggleFPSHUD:
            // Option-Command-F is free: Command-F is Find Game, Control-Command-F is full screen.
            return MenuShortcut(key: "f", modifiers: [.command, .option])
        }
    }
}

/// Attaches the catalog shortcut. Actions with no shortcut keep the button bare.
struct MenuKey: ViewModifier {
    var action: MenuAction

    @ViewBuilder
    func body(content: Content) -> some View {
        if let shortcut = MenuCatalog.shortcut(for: action) {
            content.keyboardShortcut(shortcut.key, modifiers: shortcut.modifiers)
        } else {
            content
        }
    }
}

/// Deck, table, spacing, Frisco light, and ray tracing as menu-bar items.
/// The Settings window keeps its form controls; a menu cannot host a segmented picker,
/// a switch, or a caption, which is what made Internal Light a blank checkmark and
/// Ray Tracing a gray row with a subtitle.
struct TableMenuPicker: View {
    @Bindable var model: AppModel

    private static let customTag = "custom.image"

    private var selection: Binding<String> {
        Binding(
            get: { model.hasCustomTableBackground ? Self.customTag : model.profile.tableID },
            set: { id in
                MainActor.assumeIsolated {
                    if id == Self.customTag { return }
                    if let theme = FeltTheme.allCases.first(where: { AppearanceID.felt($0.rawValue) == id }) {
                        model.selectFelt(theme)
                    } else if let tile = model.library.tiles.first(where: { AppearanceID.tile($0.id) == id }) {
                        model.selectTile(tile)
                    }
                }
            }
        )
    }

    var body: some View {
        Picker(model.text("toolbar.table"), selection: selection) {
            ForEach(FeltTheme.allCases) { theme in
                Text(model.feltTitle(theme)).tag(AppearanceID.felt(theme.rawValue))
            }
            if !model.library.tiles.isEmpty {
                Divider()
                ForEach(model.library.tiles) { tile in
                    Text(tile.name).tag(AppearanceID.tile(tile.id))
                }
            }
            if model.hasCustomTableBackground {
                Divider()
                Text(model.text("settings.customTableImage")).tag(Self.customTag)
            }
        }
        Button(model.text("settings.chooseTableImage")) {
            model.chooseCustomTableBackground()
        }
        if model.hasCustomTableBackground {
            Button(model.text("settings.removeTableImage")) {
                model.clearCustomTableBackground()
            }
        }
    }
}

/// Internal Light as a normal submenu, and Ray Tracing as a plain checkable item.
/// Shown only while a Frisco deck is selected, matching Settings.
struct FriscoMenuOptions: View {
    @Bindable var model: AppModel

    private var isFrisco: Bool {
        (AppearanceID.isFriscoCardset(model.profile.cardsetID) && model.hasFriscoDeck)
            || AppearanceID.isCathedraleCardset(model.profile.cardsetID)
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
            if model.profile.friscoGlow == .custom {
                SettingsLink {
                    Text(model.text("settings.chooseCustomColor"))
                }
            }
            if model.supportsMetalRayTracing {
                Toggle(
                    model.text("settings.friscoRayTracing"),
                    isOn: Binding(
                        get: { model.profile.friscoRayTracing },
                        set: { on in MainActor.assumeIsolated { model.setFriscoRayTracing(on) } }
                    )
                )
            }
        }
    }
}
