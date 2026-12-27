import AppIntents
import Foundation
import GlassSolitaireEngine

/// Holds the app model for `AppDependencyManager`. The manager stores a `@Sendable` provider,
/// so the main-actor model is handed over through this unchecked box and only used on the main actor.
final class AppModelBox: @unchecked Sendable {
    let model: AppModel
    @MainActor init(_ model: AppModel) { self.model = model }
}

enum IntentDependencies {
    @MainActor
    static func register(_ model: AppModel) {
        let box = AppModelBox(model)
        registered = box
        AppDependencyManager.shared.add(dependency: box)
    }

    @MainActor private static var registered: AppModelBox?

    /// The model intents act on: the one registered at launch, or the app-wide model before that.
    @MainActor
    static var currentModel: AppModel {
        if let registered { return registered.model }
        let box = AppModelBox(AppRuntime.model)
        registered = box
        return box.model
    }

}

/// Shared path from an intent to the running game: the dependency registered at launch,
/// with the app-wide model as the fallback when the system runs an intent very early.
@MainActor
enum IntentGameAccess {
    static func model(_ dependency: AppModel?) -> AppModel {
        dependency ?? AppRuntime.model
    }

    /// Brings the game window forward, recreating it when it was closed.
    static func showGameWindow() {
        GameWindows.reopen()
    }

    static func gameName(_ model: AppModel) -> String {
        StringCatalog.text("game.\(model.game.metadata.id).name", model.catalogLanguage)
    }
}

/// Opens a catalog game. Spotlight runs this when a person picks a game result.
struct OpenGameIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Game"
    static let description = IntentDescription("Opens a solitaire game by name, such as Klondike, Russian Solitaire or FreeCell.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(title: "Game", requestValueDialog: "Which game?")
    var target: SolitaireGameEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$target)")
    }

    init() {}

    init(game: SolitaireGameEntity) {
        target = game
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = IntentGameAccess.model(IntentDependencies.currentModel)
        guard GameCatalog.metadata(id: target.id) != nil else {
            throw $target.needsValueError("Which game?")
        }
        IntentGameAccess.showGameWindow()
        if model.game.metadata.id != target.id {
            model.selectGame(target.id)
        }
        let name = SolitaireGameEntity.name(for: model.game.metadata.id, language: model.catalogLanguage)
        return .result(dialog: "Opened \(name).")
    }
}

/// Brings the current deal back to the front, without changing it.
struct ContinueGameIntent: AppIntent {
    static let title: LocalizedStringResource = "Continue Game"
    static let description = IntentDescription("Brings back the solitaire deal you were playing.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = IntentGameAccess.model(IntentDependencies.currentModel)
        IntentGameAccess.showGameWindow()
        let name = IntentGameAccess.gameName(model)
        return .result(dialog: "Continuing \(name).")
    }
}

/// Starts a new deal of the current game, asking first when a deal is in progress.
struct NewDealIntent: AppIntent {
    static let title: LocalizedStringResource = "New Deal"
    static let description = IntentDescription("Starts a new deal of the current solitaire game.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = IntentGameAccess.model(IntentDependencies.currentModel)
        IntentGameAccess.showGameWindow()
        if model.isReplaying {
            return .result(dialog: "Auto-complete is running.")
        }
        if model.shouldConfirmDealReplacement {
            try await requestConfirmation(
                actionName: .`continue`,
                dialog: "Your current game is in progress. Start a new deal?"
            )
        }
        let before = model.game.state.dealNumber
        model.newDeal()
        let name = IntentGameAccess.gameName(model)
        if model.game.state.dealNumber == before, model.game.state.moveCount > 0 {
            return .result(dialog: "The deal was not changed.")
        }
        return .result(dialog: "New deal of \(name).")
    }
}

/// Glass Solitaire voice play: plays one move described in English or Brazilian Portuguese.
struct PlayMoveByVoiceIntent: AppIntent {
    static let title: LocalizedStringResource = "Play a Move"
    static let description = IntentDescription("Plays a move you describe, such as “seven of hearts onto eight of spades” or “sete de copas sobre o oito de espadas”.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(
        title: "Move",
        requestValueDialog: "Which move? For example, seven of hearts onto eight of spades."
    )
    var command: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$command)")
    }

    init() {}

    init(command: String?) {
        self.command = command
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let command, !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw $command.needsValueError("Which move?")
        }
        switch await prepare(command) {
        case .dialog(let text):
            return .result(dialog: IntentDialog(stringLiteral: text))
        case .choices(let moves, let titles):
            let options = titles.map { IntentChoiceOption(title: LocalizedStringResource(stringLiteral: $0)) }
            let chosen = try await requestChoice(between: options, dialog: "Which move?")
            guard let index = options.firstIndex(of: chosen), moves.indices.contains(index) else {
                return .result(dialog: "No move was played.")
            }
            let text = await applyOnMain(moves[index])
            return .result(dialog: IntentDialog(stringLiteral: text))
        }
    }

    private enum Prepared: Sendable {
        case dialog(String)
        case choices([Move], [String])
    }

    @MainActor
    private func prepare(_ command: String) -> Prepared {
        let model = IntentGameAccess.model(IntentDependencies.currentModel)
        IntentGameAccess.showGameWindow()
        if model.isReplaying {
            return .dialog(localized("Auto-complete is running.", "A conclusão automática está em andamento.", model))
        }
        switch VoiceMoveResolver.resolve(command, in: model.game) {
        case .move(let move):
            return .dialog(apply(move, model: model))
        case .ambiguous(let moves):
            let shown = Array(moves.prefix(6))
            let titles = shown.map { MovePhrases.describe($0, state: model.game.state, language: model.catalogLanguage) }
            return .choices(shown, titles)
        case .showHint:
            model.showHint()
            if let hint = model.game.hint() {
                return .dialog(MovePhrases.describe(hint, state: model.game.state, language: model.catalogLanguage))
            }
            return .dialog(localized("There is no hint right now.", "Não há dica agora.", model))
        case .noLegalMove:
            return .dialog(localized("That move isn’t legal right now.", "Essa jogada não é permitida agora.", model))
        case .faceDown:
            return .dialog(localized("That card is face down right now.", "Essa carta está virada para baixo agora.", model))
        case .won:
            return .dialog(localized("You already won this deal.", "Você já venceu esta distribuição.", model))
        case .notUnderstood:
            return .dialog(localized("I couldn’t understand that move.", "Não entendi essa jogada.", model))
        }
    }

    @MainActor
    private func applyOnMain(_ move: Move) -> String {
        apply(move, model: IntentGameAccess.model(IntentDependencies.currentModel))
    }

    @MainActor
    private func localized(_ en: String, _ ptBR: String, _ model: AppModel) -> String {
        model.catalogLanguage == .ptBR ? ptBR : en
    }

    @MainActor
    private func apply(_ move: Move, model: AppModel) -> String {
        let phrase = MovePhrases.describe(move, state: model.game.state, language: model.catalogLanguage)
        guard model.accessibilityApply(move) else {
            return model.catalogLanguage == .ptBR ? "Essa jogada não é permitida agora." : "That move isn’t legal right now."
        }
        return phrase
    }
}

/// Draws from the stock, the same as clicking the stock.
struct DrawFromStockIntent: AppIntent {
    static let title: LocalizedStringResource = "Deal from Stock"
    static let description = IntentDescription("Draws from the stock, or turns the waste when the stock is empty.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = IntentGameAccess.model(IntentDependencies.currentModel)
        IntentGameAccess.showGameWindow()
        guard !model.isReplaying else { return .result(dialog: "Auto-complete is running.") }
        let stock = model.game.proposedMoves().first { $0.action == .stockDeal }
        guard let stock, model.accessibilityApply(stock) else {
            return .result(dialog: "The stock can’t be drawn right now.")
        }
        let phrase = MovePhrases.describe(stock, state: model.game.state, language: model.catalogLanguage)
        return .result(dialog: IntentDialog(stringLiteral: phrase))
    }
}

struct UndoMoveIntent: AppIntent {
    static let title: LocalizedStringResource = "Undo Move"
    static let description = IntentDescription("Undoes the last move.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = IntentGameAccess.model(IntentDependencies.currentModel)
        IntentGameAccess.showGameWindow()
        guard model.canUndo else { return .result(dialog: "There is nothing to undo.") }
        model.undo()
        return .result(dialog: "Undid the last move.")
    }
}

struct RedoMoveIntent: AppIntent {
    static let title: LocalizedStringResource = "Redo Move"
    static let description = IntentDescription("Redoes the last undone move.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = IntentGameAccess.model(IntentDependencies.currentModel)
        IntentGameAccess.showGameWindow()
        guard model.canRedo else { return .result(dialog: "There is nothing to redo.") }
        model.redo()
        return .result(dialog: "Redid the last move.")
    }
}

struct ShowHintIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Hint"
    static let description = IntentDescription("Shows a hint for the current position.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = IntentGameAccess.model(IntentDependencies.currentModel)
        IntentGameAccess.showGameWindow()
        guard !model.game.state.won else { return .result(dialog: "You already won this deal.") }
        model.showHint()
        if let hint = model.game.hint() {
            let phrase = MovePhrases.describe(hint, state: model.game.state, language: model.catalogLanguage)
            return .result(dialog: IntentDialog(stringLiteral: phrase))
        }
        return .result(dialog: "There is no hint right now.")
    }
}
