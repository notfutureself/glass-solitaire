import Foundation

/// Which games may run the solver on their own while the player moves.
///
/// Automatic mode is offered for every catalog game. The short budget bounds
/// each check, so a game that often returns undetermined can still be included.
/// A later position is checked again, including after an earlier
/// "Could not determine". The manual check stays available either way, with
/// the longer budget. Automatic mode stays off until the player turns it on.
///
/// `measuredGameIDs` is the first set timed on the automatic budget. A later
/// overnight pass can time the rest of the catalog. A game that often hits
/// the short budget can later offer a longer optional search.
public enum AutomaticSolverPolicy {
    /// Short enough that a check between moves does not sit on the machine.
    public static let automaticBudget = SolverBudget(maxNodes: 40_000, maxSeconds: 0.35, maxTableEntries: 40_000)

    /// The button in the sidebar. Longer than automatic mode, and still bounded.
    public static let manualBudget = SolverBudget(maxNodes: 2_000_000, maxSeconds: 40, maxTableEntries: 500_000)

    /// Favorites named for this round, including each Spider deal in the catalog.
    public static let measuredGameIDs = [
        "russian-solitaire",
        "klondike",
        "freecell",
        "spider-1",
        "spider-2",
        "spider-4",
        "yukon",
        "tripeaks",
        "pyramid",
        "golf"
    ]

    /// Automatic mode is available for every catalog game. The budget bounds a slow game.
    public static let availableGameIDs: Set<String> = Set(GameCatalog.allMetadata.map(\.id))

    public static func isAvailable(gameID: String) -> Bool {
        availableGameIDs.contains(gameID)
    }
}
