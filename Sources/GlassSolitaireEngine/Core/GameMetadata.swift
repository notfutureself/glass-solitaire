import Foundation

public enum Difficulty: String, Codable, Sendable, Hashable, CaseIterable {
    case easy
    case medium
    case hard
    case veryHard

    public var label: String {
        switch self {
        case .easy: "Easy"
        case .medium: "Medium"
        case .hard: "Hard"
        case .veryHard: "Very hard"
        }
    }
}

/// Catalog entry for one playable game. Identifiers are stable and used as save keys.
public struct GameMetadata: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var category: String
    public var difficulty: Difficulty
    public var rulesSummary: String
    public var decks: Int

    public init(
        id: String,
        name: String,
        category: String,
        difficulty: Difficulty,
        rulesSummary: String,
        decks: Int
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.difficulty = difficulty
        self.rulesSummary = rulesSummary
        self.decks = decks
    }
}
