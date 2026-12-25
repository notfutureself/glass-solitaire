import Foundation

/// Popular names players use for catalog games that differ from the catalog titles.
///
/// They are indexed as alternate names, so they rank in the alternate-name tier and never
/// outrank a game whose displayed title matches the query. Only well-known solitaire names
/// for games that exist in `GameCatalog` are listed, in English and Brazilian Portuguese.
enum GameSearchAliases {
    /// Aliases by game identifier.
    static let byGameID: [String: [String]] = [
        // Klondike is the game most people simply call "Solitaire" or "Patience".
        "klondike": [
            "Patience", "Classic Solitaire", "Klondike Solitaire",
            "Paciência", "Paciência Clássica",
        ],
        // Spider solitaire is "Paciência Aranha" in Brazil.
        "spider-1": ["Aranha", "Paciência Aranha", "Spider Solitaire"],
        "spider-2": ["Aranha", "Paciência Aranha", "Spider Solitaire"],
        "spider-4": ["Aranha", "Paciência Aranha", "Spider Solitaire"],
        "freecell": ["Free Cell", "Célula Livre"],
        // Forty Thieves is also known as Napoleon at St. Helena.
        "forty-thieves": [
            "40 Thieves", "Napoleon at St. Helena", "Napoleon at St Helena",
            "40 Ladrões", "Napoleão em Santa Helena",
        ],
        "pyramid": ["Tut's Tomb", "Tuts Tomb", "Tumba de Tutancâmon"],
        "tripeaks": ["Tri Peaks", "Three Peaks", "Três Picos"],
        "eight-off": ["8 Off", "8 Fora"],
        "aces-up": ["Aces Up Solitaire", "Idiot's Delight"],
        "calculation": ["Broken Intervals"],
        "accordion": ["Idle Year", "Tower of Babel", "Methuselah"],
        "clock": ["Clock Patience", "Travellers", "Hidden Cards"],
        "golf": ["Golf Solitaire"],
        "la-belle-lucie": ["Midnight Oil", "Three Shuffles and a Draw"],
        "monte-carlo": ["Weddings"],
        "montana": ["Gaps"],
        "black-hole": ["Black Hole Solitaire"],
        "carpet": ["Carpet Solitaire"],
    ]

    static func aliases(for gameID: String) -> [String] {
        byGameID[gameID] ?? []
    }
}
