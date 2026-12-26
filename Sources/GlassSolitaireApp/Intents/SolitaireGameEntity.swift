import AppIntents
import CoreSpotlight
import Foundation
import GlassSolitaireEngine
import UniformTypeIdentifiers

/// One of the catalog games, as Shortcuts, Siri and Spotlight see it.
struct SolitaireGameEntity: AppEntity, IndexedEntity, Identifiable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Solitaire Game",
        numericFormat: "\(placeholder: .int) solitaire games"
    )
    static let defaultQuery = SolitaireGameQuery()

    /// Stable catalog identifier, such as "klondike" or "russian-solitaire".
    var id: String

    init(id: String) {
        self.id = id
    }

    static var interfaceLanguage: CatalogLanguage {
        CatalogLanguage.forBundle(Bundle.main.preferredLocalizations, fallback: Locale.preferredLanguages)
    }

    static func name(for id: String, language: CatalogLanguage) -> String {
        StringCatalog.text("game.\(id).name", language)
    }

    var metadata: GameMetadata? { GameCatalog.metadata(id: id) }

    var displayRepresentation: DisplayRepresentation {
        let language = Self.interfaceLanguage
        let title = Self.name(for: id, language: language)
        let other: CatalogLanguage = language == .en ? .ptBR : .en
        let alternate = Self.name(for: id, language: other)
        if alternate.isEmpty || alternate == title {
            return DisplayRepresentation(title: "\(title)")
        }
        return DisplayRepresentation(title: "\(title)", subtitle: "\(alternate)")
    }

    /// Spotlight entry: the title in the interface language, and every English and pt-BR name,
    /// alias and category as keywords, so "Paciência Russa", "russian solitaire" and "aranha" all find it.
    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = defaultAttributeSet
        let language = Self.interfaceLanguage
        let title = Self.name(for: id, language: language)
        attributes.title = title
        attributes.displayName = title
        var keywords = SolitaireGameLookup.searchableNames(for: id)
        if let metadata {
            for lang in CatalogLanguage.allCases {
                let category = StringCatalog.text(StringCatalog.categoryKey(for: metadata.category), lang)
                if !category.isEmpty, !keywords.contains(category) { keywords.append(category) }
            }
        }
        attributes.keywords = keywords
        attributes.alternateNames = keywords.filter { $0 != title }
        let other: CatalogLanguage = language == .en ? .ptBR : .en
        let alternate = Self.name(for: id, language: other)
        if !alternate.isEmpty, alternate != title {
            attributes.contentDescription = alternate
        }
        attributes.contentType = UTType.item.identifier
        return attributes
    }

    static var all: [SolitaireGameEntity] {
        GameCatalog.allMetadata.map { SolitaireGameEntity(id: $0.id) }
    }
}

/// Looks games up by identifier, by spoken or typed name, and lists them all for pickers.
struct SolitaireGameQuery: EntityStringQuery, EnumerableEntityQuery, IndexedEntityQuery {
    func entities(for identifiers: [SolitaireGameEntity.ID]) async throws -> [SolitaireGameEntity] {
        identifiers.filter { GameCatalog.metadata(id: $0) != nil }.map { SolitaireGameEntity(id: $0) }
    }

    func entities(matching string: String) async throws -> [SolitaireGameEntity] {
        Self.matches(string)
    }

    func allEntities() async throws -> [SolitaireGameEntity] {
        SolitaireGameEntity.all
    }

    func suggestedEntities() async throws -> [SolitaireGameEntity] {
        SolitaireGameEntity.all
    }

    func reindexEntities(for identifiers: [SolitaireGameEntity.ID], indexDescription: CSSearchableIndexDescription) async throws {
        let entities = identifiers.filter { GameCatalog.metadata(id: $0) != nil }.map { SolitaireGameEntity(id: $0) }
        try await CSSearchableIndex.default().indexAppEntities(entities)
    }

    func reindexAllEntities(indexDescription: CSSearchableIndexDescription) async throws {
        try await CSSearchableIndex.default().indexAppEntities(SolitaireGameEntity.all)
    }

    static func matches(_ string: String, language: CatalogLanguage = SolitaireGameEntity.interfaceLanguage) -> [SolitaireGameEntity] {
        SolitaireGameLookup.rankedIDs(matching: string, language: language).map { SolitaireGameEntity(id: $0) }
    }
}

/// Donates every catalog game to Spotlight once per launch, and again when the interface language changes.
@MainActor
enum SolitaireSpotlightIndexer {
    private(set) static var lastIndexedLanguage: CatalogLanguage?
    private(set) static var indexedCount = 0

    static func indexAllGames(language: CatalogLanguage) async {
        let games = SolitaireGameEntity.all
        do {
            try await CSSearchableIndex.default().indexAppEntities(games)
            lastIndexedLanguage = language
            indexedCount = games.count
        } catch {
            // Spotlight indexing is best effort; the game itself keeps working without it.
            indexedCount = 0
        }
    }
}
