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
        case .autoComplete, .statistics, .dealNumber, .favorites, .toggleFavorite:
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
