import AppIntents

/// App Shortcuts appear in Siri, Spotlight and the Shortcuts app right after installation.
/// Every phrase includes the app name, and there are fewer than the limit of 10.
struct GlassSolitaireShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .teal }

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenGameIntent(),
            phrases: [
                "Play \(\.$target) in \(.applicationName)",
                "Open \(\.$target) in \(.applicationName)",
                "Start \(\.$target) in \(.applicationName)",
            ],
            shortTitle: "Play Game",
            systemImageName: "suit.spade.fill"
        )
        AppShortcut(
            intent: ContinueGameIntent(),
            phrases: [
                "Continue my game in \(.applicationName)",
                "Continue playing \(.applicationName)",
                "Resume \(.applicationName)",
            ],
            shortTitle: "Continue Game",
            systemImageName: "play.fill"
        )
        AppShortcut(
            intent: NewDealIntent(),
            phrases: [
                "New deal in \(.applicationName)",
                "Deal again in \(.applicationName)",
            ],
            shortTitle: "New Deal",
            systemImageName: "rectangle.stack.fill"
        )
        AppShortcut(
            intent: PlayMoveByVoiceIntent(),
            phrases: [
                "Play a move in \(.applicationName)",
                "Move a card in \(.applicationName)",
            ],
            shortTitle: "Play a Move",
            systemImageName: "waveform"
        )
        AppShortcut(
            intent: DrawFromStockIntent(),
            phrases: [
                "Draw in \(.applicationName)",
                "Deal from the stock in \(.applicationName)",
            ],
            shortTitle: "Draw from Stock",
            systemImageName: "square.stack.fill"
        )
        AppShortcut(
            intent: ShowHintIntent(),
            phrases: [
                "Hint in \(.applicationName)",
                "Give me a hint in \(.applicationName)",
            ],
            shortTitle: "Hint",
            systemImageName: "lightbulb.fill"
        )
        AppShortcut(
            intent: UndoMoveIntent(),
            phrases: [
                "Undo in \(.applicationName)",
            ],
            shortTitle: "Undo",
            systemImageName: "arrow.uturn.backward"
        )
        AppShortcut(
            intent: RedoMoveIntent(),
            phrases: [
                "Redo in \(.applicationName)",
            ],
            shortTitle: "Redo",
            systemImageName: "arrow.uturn.forward"
        )
    }
}
