import Foundation

/// The language stored in `profile.json`. System follows the user's preferred languages
/// and picks the first of English or Brazilian Portuguese.
public enum AppLanguage: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case system
    case en
    case ptBR = "pt-BR"
}

/// A language this app can actually display. Every catalog key exists in both cases.
public enum CatalogLanguage: String, Sendable, Equatable, Hashable, CaseIterable {
    case en
    case ptBR = "pt-BR"

    public var locale: Locale {
        switch self {
        case .en: Locale(identifier: "en")
        case .ptBR: Locale(identifier: "pt-BR")
        }
    }
}

extension AppLanguage {
    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> CatalogLanguage {
        switch self {
        case .en: .en
        case .ptBR: .ptBR
        case .system: CatalogLanguage.matching(preferredLanguages)
        }
    }
}

extension CatalogLanguage {
    /// Picks from the bundle's preferred localizations, which reflect the per-app language
    /// chosen in System Settings. Falls back to the user's preferred languages.
    public static func forBundle(_ preferredLocalizations: [String], fallback: [String]) -> CatalogLanguage {
        if let first = preferredLocalizations.first {
            return matching([first])
        }
        return matching(fallback)
    }

    /// Walks the preference list. Portuguese of any region uses Brazilian Portuguese.
    /// Anything else this app does not ship falls through to English.
    public static func matching(_ preferred: [String]) -> CatalogLanguage {
        for tag in preferred {
            let lower = tag.lowercased().replacingOccurrences(of: "_", with: "-")
            if lower.hasPrefix("pt") { return .ptBR }
            if lower.hasPrefix("en") { return .en }
        }
        return .en
    }
}

extension Difficulty {
    public var localizationKey: String {
        switch self {
        case .easy: "difficulty.easy"
        case .medium: "difficulty.medium"
        case .hard: "difficulty.hard"
        case .veryHard: "difficulty.veryHard"
        }
    }
}
